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
const double kBubblesMediumFraction = 0.55;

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
/// Such a loop is only possible while the sheet tracks its content's height;
/// anywhere else the finger or an animation drives the offset. While tracking,
/// each layout is remembered as a (viewport width, content height) pair. A pair
/// coming round again is a loop, and the flush is pinned at the widest width in
/// it. The pin holds only while the content still reports the heights seen in
/// that loop; any other height means the content itself changed.
///
/// Internal: shared by the modal and paged sheets, not exported from the
/// package barrel.
@internal
class BubblesFlush extends ValueNotifier<double> {
  BubblesFlush(this._controller) : super(0) {
    _controller.addListener(_update);
    _update();
  }

  /// Logical pixels within which two measured heights are the same.
  static const double _tolerance = 0.5;

  /// The same for widths, much tighter: a wrap point may lie between two that
  /// are a fraction of a pixel apart.
  static const double _widthTolerance = 0.01;
  static const int _historyLimit = 32;

  final SheetController _controller;
  double? _lastWidth;
  double _laidOutFlush = 0;

  /// The layouts seen since the content last changed. While [_pin] is set, this
  /// is exactly the loop it was found in.
  final List<_FlushLayout> _history = [];
  _FlushLayout? _pin;
  double _seenHeight = 0;
  bool _watching = false;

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
    _pin = null;
    _history.clear();
  }

  void _update() {
    if (_disposed) return;
    final metrics = _controller.metrics;
    if (metrics == null) return;
    final viewportHeight = metrics.viewportSize.height;
    final viewportWidth = metrics.viewportSize.width;
    if (viewportHeight <= 0 || viewportWidth <= 0) return;

    if (viewportWidth != _lastWidth) _laidOutFlush = value;
    _lastWidth = viewportWidth;

    final bottomPadding = metrics.viewportPadding.bottom;
    final contentHeight = metrics.contentSize.height;
    final surfaceHeight = metrics.offset - bottomPadding;
    final tracking = (surfaceHeight - contentHeight).abs() <= _tolerance;
    final layout = _FlushLayout(
      width: viewportWidth,
      // Adding the lift back cancels the navigation-bar clearance the content
      // gains as the lift gives way, which is our own doing and not a change.
      height: contentHeight + bottomPadding,
      // Content as tall as the viewport allows follows the inset too.
      clamped: contentHeight + metrics.viewportPadding.vertical >= viewportHeight - _tolerance,
      surfaceHeight: contentHeight,
      flush: _laidOutFlush,
    );

    final pin = _pin;
    if (pin != null) {
      final unchanged = _sameWidth(layout.width, pin.width) ? layout.sameHeight(pin) : _history.any(layout.sameHeight);
      if (!unchanged) _clearPin();
    }
    if (_pin == null) {
      if (tracking) {
        _remember(layout);
      } else {
        _history.clear();
      }
    }

    value = _resolve(surfaceHeight, viewportHeight, tracking);
    // The offset is reported before layout while a finger holds it, so content
    // that changes in that frame goes unannounced: look again afterwards.
    _seenHeight = layout.height;
    if (_pin != null) _watchContent();
  }

  void _watchContent() {
    if (_watching) return;
    _watching = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _watching = false;
      if (_disposed || _pin == null) return;
      final metrics = _controller.metrics;
      if (metrics == null) return;
      if (_sameHeight(metrics.contentSize.height + metrics.viewportPadding.bottom, _seenHeight)) {
        _watchContent();
      } else {
        _update();
      }
    });
  }

  void _remember(_FlushLayout layout) {
    final seen = _history.indexWhere((other) => _sameWidth(other.width, layout.width));
    if (seen >= 0 && _history[seen].sameHeight(layout)) {
      // Staying on the latest layout is rest; returning to an older one is a loop.
      if (seen == _history.length - 1) return;
      _history.removeRange(0, seen);
      _pin = _history.reduce((a, b) => b.flush > a.flush ? b : a);
      return;
    }
    // A new height at a width already seen means the content itself changed.
    if (seen >= 0) _history.clear();
    _history.add(layout);
    if (_history.length > _historyLimit) _history.removeAt(0);
  }

  double _resolve(double surfaceHeight, double viewportHeight, bool tracking) {
    final begin = viewportHeight * kBubblesFlushBegin;
    final end = viewportHeight * kBubblesFlushEnd;
    final pin = _pin;
    if (pin == null) return _progress(surfaceHeight, begin, end);
    if (tracking) return pin.flush;
    // Dragged off the pinned height: carry on from the pinned flush, so it
    // neither jumps nor depends on how the content rewraps on the way.
    final from = pin.flush >= 1 ? math.min(pin.surfaceHeight, end) : pin.surfaceHeight;
    if (surfaceHeight > from) return lerpDouble(pin.flush, 1, _progress(surfaceHeight, from, end))!;
    // Downwards it falls at the usual rate, but is floating again no lower than
    // the medium detent.
    final floating = math.max(from - pin.flush * (end - begin), viewportHeight * kBubblesMediumFraction);
    return pin.flush * _progress(surfaceHeight, floating, from);
  }

  static bool _sameWidth(double a, double b) => (a - b).abs() <= _widthTolerance;

  static bool _sameHeight(double a, double b) => (a - b).abs() <= _tolerance;

  static double _progress(double height, double from, double to) =>
      to > from ? ((height - from) / (to - from)).clamp(0.0, 1.0) : 1;

  @override
  void dispose() {
    _disposed = true;
    _controller.removeListener(_update);
    super.dispose();
  }
}

/// One layout of the sheet's content, as [BubblesFlush] observed it.
class _FlushLayout {
  const _FlushLayout({
    required this.width,
    required this.height,
    required this.clamped,
    required this.surfaceHeight,
    required this.flush,
  });

  final double width;
  final double height;
  final bool clamped;
  final double surfaceHeight;
  final double flush;

  bool sameHeight(_FlushLayout other) => (clamped && other.clamped) || BubblesFlush._sameHeight(height, other.height);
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
