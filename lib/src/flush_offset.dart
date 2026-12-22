import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

// The sheet floats on its inset everywhere except right at the top of the large
// detent — there it lerps the inset to 0 and the bottom corners up to the
// device's screen radius so the curve continues smoothly into the bezel.
const double kBubblesFlushBegin = 0.6;
const double kBubblesFlushEnd = 0.9;

/// Flush threshold proportional to the viewport, shifted up by the viewport's
/// bottom padding: the keyboard and, on Android, the navigation-bar lift. The
/// flush is therefore measured on the surface height (offset minus that
/// padding), so a lift never engages the edge-flush by itself. The sheet holds
/// its floating inset and rounded corners while a field is focused or the bar
/// is lifted, and only kisses the device edges when the user actually drags it
/// toward large.
///
/// Internal: shared by the modal and paged sheets, not exported from the
/// package barrel.
@internal
class BubblesFlushOffset implements SheetOffset {
  const BubblesFlushOffset(this.fraction);

  final double fraction;

  @override
  double resolve(ViewportLayout metrics) => metrics.viewportSize.height * fraction + metrics.viewportPadding.bottom;
}

/// How flush the sheet's viewport is: 0 while it floats on its inset, 1 once it
/// kisses the device edges.
///
/// It follows the sheet's height from [kBubblesFlushBegin] to
/// [kBubblesFlushEnd], but the inset it drives sets the content's width, and
/// the width can rewrap text and change the height again. Following the height
/// blindly therefore never settles when a line wraps at one width and not at
/// the other: the sheet jumps between the two on every frame.
///
/// To avoid both oscillation and stale pins, a drop in content height after a
/// widening step is not assumed to be text reflow upfront: the viewport lets
/// the flush narrow once, and only pins the flush at the taller (wrapped)
/// height if narrowing actually makes the content grow back. Any genuine
/// content shrink (same-frame update, `AnimatedSize`, paged transition,
/// keyboard or navigation-bar clearance) therefore narrows cleanly without
/// pinning, and any rotation or viewport resize resets the pin.
///
/// Internal: shared by the modal and paged sheets, not exported from the
/// package barrel.
@internal
class BubblesFlush extends ValueNotifier<double> {
  BubblesFlush(this._controller) : super(0) {
    _controller.addListener(_update);
    _update();
  }

  static const double _eps = 1e-4;

  final SheetController _controller;
  double? _lastWidth;
  late double _lastViewportHeight;
  late double _lastBottomPadding;
  late double _lastContentHeight;
  double _laidOutFlush = 0;

  double? _pinnedFlush;
  double? _pinnedHeight;
  double? _probeNarrowWidth;

  bool _syncScheduled = false;
  bool _pendingReset = false;
  bool _disposed = false;

  /// Re-evaluates flush after the current frame's layout. Needed when viewport
  /// dimensions or bottom insets change without changing `metrics.offset`
  /// (rotation of a fixed-height sheet, or the keyboard opening over a
  /// full-height list), because `SheetController` only notifies on offset
  /// changes.
  void scheduleSync({bool resetPin = false}) {
    if (_disposed) return;
    if (resetPin) _pendingReset = true;
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      final reset = _pendingReset;
      _pendingReset = false;
      if (_disposed) return;
      if (reset) _clearPin();
      _update();
    });
  }

  void _clearPin() {
    _pinnedFlush = null;
    _pinnedHeight = null;
    _probeNarrowWidth = null;
  }

  void _update() {
    if (_disposed) return;
    final metrics = _controller.metrics;
    if (metrics == null) return;
    final viewportHeight = metrics.viewportSize.height;
    final viewportWidth = metrics.viewportSize.width;
    if (viewportHeight <= 0 || viewportWidth <= 0) return;

    final bottomPadding = metrics.viewportPadding.bottom;
    final contentHeight = metrics.contentSize.height;
    final begin = viewportHeight * kBubblesFlushBegin;
    final end = viewportHeight * kBubblesFlushEnd;
    final rawAtContent = _progress(contentHeight, begin, end);

    final prevWidth = _lastWidth;
    if (prevWidth == null) {
      _laidOutFlush = value;
      _clearPin();
    } else {
      final dw = viewportWidth - prevWidth;
      final dhViewport = viewportHeight - _lastViewportHeight;
      final db = bottomPadding - _lastBottomPadding;
      final dh = contentHeight - _lastContentHeight;
      final viewportMoved = dw.abs() > _eps || dhViewport.abs() > _eps;

      // Our own uniform inset changes viewport width by 2 * deltaInset and
      // height by 1 * deltaInset in the same sign as `value - _laidOutFlush`.
      // Any other viewport size change is a rotation or window resize.
      final outerResized =
          viewportMoved &&
          ((dw - 2 * dhViewport).abs() > 0.5 ||
              (value - _laidOutFlush).abs() <= 1e-9 ||
              (value > _laidOutFlush && dw < -_eps) ||
              (value < _laidOutFlush && dw > _eps));
      if (viewportMoved) _laidOutFlush = value;

      if (outerResized) {
        _clearPin();
      } else if (dh.abs() > _eps) {
        if (dw > _eps && dh < -_eps && db <= _eps) {
          // Possible text unwrap: hold an already-proven pin at its unwrapped
          // height, otherwise let flush narrow once to verify it rewraps.
          if (_pinnedFlush != null && (_pinnedHeight == null || (contentHeight - _pinnedHeight!).abs() <= _eps)) {
            _pinnedHeight = contentHeight;
          } else {
            _pinnedFlush = null;
            _pinnedHeight = null;
            _probeNarrowWidth = prevWidth;
          }
        } else if (dw < -_eps && dh > _eps && db >= -_eps) {
          // Narrowing made content grow back: confirmed wrap loop.
          if (_probeNarrowWidth != null) {
            _pinnedFlush = rawAtContent;
            _pinnedHeight = null;
            _probeNarrowWidth = null;
          } else if (_pinnedFlush != null) {
            _pinnedFlush = math.max(_pinnedFlush!, rawAtContent);
            _pinnedHeight = null;
          }
        } else if (dw > _eps && dh > _eps && _pinnedFlush != null) {
          // Android navigation-bar clearance grows as flush rises; raise the
          // active pin monotonically instead of dropping it.
          _pinnedFlush = math.max(_pinnedFlush!, rawAtContent);
          _pinnedHeight = contentHeight;
          _probeNarrowWidth = null;
        } else {
          _clearPin();
        }
      } else if (dw < -_eps && _probeNarrowWidth != null && viewportWidth <= _probeNarrowWidth! + _eps) {
        _probeNarrowWidth = null;
      }
    }

    _lastWidth = viewportWidth;
    _lastViewportHeight = viewportHeight;
    _lastBottomPadding = bottomPadding;
    _lastContentHeight = contentHeight;

    final surfaceHeight = metrics.offset - bottomPadding;
    final pinned = _pinnedFlush != null ? math.max(_pinnedFlush!, rawAtContent) : rawAtContent;
    final double next;
    if (_pinnedFlush == null || pinned <= rawAtContent) {
      next = _progress(surfaceHeight, begin, end);
    } else {
      final pin = pinned >= 1 ? math.min(contentHeight, end) : contentHeight;
      next = surfaceHeight > pin
          ? lerpDouble(pinned, 1, _progress(surfaceHeight, pin, end))!
          : (pinned + (surfaceHeight - pin) / (end - begin)).clamp(0.0, 1.0);
    }

    if (next == value) {
      _probeNarrowWidth = null;
      return;
    }
    value = next;
  }

  static double _progress(double height, double from, double to) =>
      to > from ? ((height - from) / (to - from)).clamp(0.0, 1.0) : 1;

  @override
  void dispose() {
    _disposed = true;
    _controller.removeListener(_update);
    super.dispose();
  }
}

/// Shares a viewport's [BubblesFlush] with the sheet surface inside it so the
/// bottom corners and the floating inset stay in lockstep when content reflows.
///
/// Internal: shared by the modal and paged sheets, not exported from the
/// package barrel.
@internal
class BubblesFlushScope extends InheritedWidget {
  const BubblesFlushScope({
    required this.controller,
    required this.flush,
    required super.child,
    super.key,
  });

  final SheetController controller;
  final ValueListenable<double> flush;

  static ValueListenable<double>? maybeOf(BuildContext context, SheetController controller) {
    final scope = context.dependOnInheritedWidgetOfExactType<BubblesFlushScope>();
    return scope != null && identical(scope.controller, controller) ? scope.flush : null;
  }

  @override
  bool updateShouldNotify(BubblesFlushScope oldWidget) =>
      !identical(controller, oldWidget.controller) || !identical(flush, oldWidget.flush);
}

/// The Android navigation bar's height (0 elsewhere, where the sheet floats
/// over the home indicator).
///
/// Read from the viewport's context this is the whole bar. Read from inside
/// the sheet it is only the part the viewport lift no longer clears, because
/// `SheetMediaQuery` subtracts the viewport padding from the view padding.
///
/// Internal: shared by the modal and paged sheets, not exported from the
/// package barrel.
@internal
double bubblesNavigationBarInset(BuildContext context) =>
    defaultTargetPlatform == TargetPlatform.android ? MediaQuery.viewPaddingOf(context).bottom : 0;

/// How far the sheet's viewport lifts its bottom edge: the keyboard, or the
/// navigation bar, whichever is larger. Android's keyboard inset already
/// includes the bar, so the two never add. The bar's share fades out as the
/// sheet goes edge-flush ([flush] 0..1), so a large sheet reaches the screen's
/// bottom edge while a floating one stays clear of the bar.
///
/// Internal: shared by the modal and paged sheets, not exported from the
/// package barrel.
@internal
double bubblesSheetBottomLift({required double keyboard, required double navigationBar, required double flush}) =>
    math.max(keyboard, navigationBar * (1 - flush));
