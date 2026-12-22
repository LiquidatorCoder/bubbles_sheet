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
/// Such a loop is a chain of our own steps: the flush changes the width, and in
/// that layout the content gets taller as it narrows or shorter as it widens.
/// The viewport reports each flush it lays out ([didApply]), and the chain is
/// kept only while every step is like that and the sheet is still moving. A
/// layout coming round again is the loop, and the flush is pinned at the widest
/// width in it until a height turns up that the width does not explain.
///
/// Internal: shared by the modal and paged sheets, not exported from the
/// package barrel.
@internal
class BubblesFlush extends ValueNotifier<double> {
  BubblesFlush(this._controller) : super(0) {
    _controller.addListener(_update);
    _update();
  }

  static const int _historyLimit = 32;

  /// The shortest distance below a pin over which the flush may fall to zero.
  static const double _minimumFall = 32;

  final SheetController _controller;

  /// The Android navigation bar's height, as the viewport last read it.
  double navigationBar = 0;
  double _laidOutFlush = 0;

  /// The chain of layouts our own flush steps have led through.
  final List<_FlushLayout> _history = [];
  _FlushPin? _pin;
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

  /// Told by the viewport that this frame lays out [flush]. The offset may not
  /// move with it, so the controller alone would never report the new width.
  void didApply(double flush) {
    if (flush == _laidOutFlush) return;
    _laidOutFlush = flush;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed) return;
      // Look only: as before, the flush itself follows the offset.
      final next = _update(follow: false);
      // At rest: whatever changes next is not a step of ours.
      if (next == _laidOutFlush && _history.length > 1) _history.removeRange(0, _history.length - 1);
    });
  }

  void _clearPin() {
    _pin = null;
    _history.clear();
  }

  /// Takes in the current layout and returns the flush it calls for. Without
  /// [follow] that is only applied if this layout closes a loop.
  double? _update({bool follow = true}) {
    if (_disposed) return null;
    final metrics = _controller.metrics;
    if (metrics == null) return null;
    final viewportHeight = metrics.viewportSize.height;
    final viewportWidth = metrics.viewportSize.width;
    if (viewportHeight <= 0 || viewportWidth <= 0) return null;

    final bottomPadding = metrics.viewportPadding.bottom;
    final contentHeight = metrics.contentSize.height;
    final surfaceHeight = metrics.offset - bottomPadding;
    final tracking = (surfaceHeight - contentHeight).abs() <= _FlushLayout.tolerance;
    final layout = _FlushLayout(
      width: viewportWidth,
      height: contentHeight,
      bare: contentHeight - math.max(0, navigationBar - bottomPadding),
      clamped: contentHeight + metrics.viewportPadding.vertical >= viewportHeight - _FlushLayout.tolerance,
      flush: _laidOutFlush,
    );
    final raw = _progress(
      surfaceHeight,
      viewportHeight * kBubblesFlushBegin,
      viewportHeight * kBubblesFlushEnd,
    );

    var pin = _pin;
    final loop = pin?.loop;
    if (loop != null && !layout.isExplainedFrom(loop)) {
      _clearPin();
      // Under a finger the inset carries on from where it is.
      pin = _pin = tracking || (value - raw).abs() <= 1e-3 ? null : _FlushPin(value, surfaceHeight);
    } else if (pin != null && loop == null && tracking) {
      pin = _pin = null;
    }

    // Looked for even while pinned: a keyboard can leave a pin looping itself.
    var formed = false;
    if (tracking) {
      formed = _remember(layout);
    } else {
      _history.clear();
    }
    pin = _pin;

    _seenHeight = layout.bare;
    if (_pin?.loop != null) _watchContent();
    final next = pin == null
        ? raw
        // Resting on the pinned flush. Content squeezed shorter than the pin by
        // a keyboard is not resting: the room drives the offset then.
        : formed || (tracking && _restsOn(pin, layout, surfaceHeight))
        ? pin.flush
        : _away(pin, surfaceHeight, viewportHeight);
    if (follow || formed) value = next;
    return next;
  }

  /// Whether [layout] is the pinned loop's own content at rest. Content squeezed
  /// shorter than the pin by a keyboard is not: the room drives the offset then.
  static bool _restsOn(_FlushPin pin, _FlushLayout layout, double surfaceHeight) =>
      pin.loop != null && layout.sameHeight(pin.loop!) && !(layout.clamped && surfaceHeight < pin.from);

  /// Extends the chain with [layout]; true if that closed a loop and pinned it.
  bool _remember(_FlushLayout layout) {
    final seen = _history.indexWhere(layout.matches);
    if (seen >= 0) {
      // Staying on the latest layout is rest; returning to an older one is a loop.
      if (seen == _history.length - 1) return false;
      final widest = _history.sublist(seen).reduce((a, b) => b.width > a.width ? b : a);
      _pin = _FlushPin(widest.flush, widest.height, widest);
      _history.clear();
      return true;
    }
    // A height our last step does not explain: the content itself changed.
    if (_history.isNotEmpty && !layout.isExplainedFrom(_history.last)) _history.clear();
    _history.add(layout);
    if (_history.length > _historyLimit) _history.removeAt(0);
    return false;
  }

  /// The flush while the sheet is off the height it was pinned at: carried on
  /// from the pinned one, so it neither jumps nor depends on how the content
  /// rewraps on the way.
  double _away(_FlushPin pin, double surfaceHeight, double viewportHeight) {
    final begin = viewportHeight * kBubblesFlushBegin;
    final end = viewportHeight * kBubblesFlushEnd;
    final from = pin.flush >= 1 ? math.min(pin.from, end) : pin.from;
    if (surfaceHeight > from) return lerpDouble(pin.flush, 1, _progress(surfaceHeight, from, end))!;
    // Downwards it falls at the usual rate, but is floating again by the medium
    // detent, or a short way down for a sheet pinned near or below that.
    final fall = math.min(
      pin.flush * (end - begin),
      math.max(from - viewportHeight * kBubblesMediumFraction, _minimumFall),
    );
    return pin.flush * _progress(surfaceHeight, from - fall, from);
  }

  void _watchContent() {
    if (_watching) return;
    _watching = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _watching = false;
      if (_disposed || _pin?.loop == null) return;
      final metrics = _controller.metrics;
      if (metrics == null) return;
      // The offset is reported before layout while a finger holds it, so
      // content that changes in that frame goes unannounced.
      final bare = metrics.contentSize.height - math.max(0, navigationBar - metrics.viewportPadding.bottom);
      if ((bare - _seenHeight).abs() <= _FlushLayout.tolerance) {
        _watchContent();
      } else {
        _update();
      }
    });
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

/// What [BubblesFlush] holds on to away from the plain height-driven flush.
class _FlushPin {
  const _FlushPin(this.flush, this.from, [this.loop]);

  final double flush;

  /// The surface height at which the sheet rests on [flush].
  final double from;

  /// The widest layout of a wrap loop. Null once that loop's content is gone
  /// while the sheet is still away from rest.
  final _FlushLayout? loop;
}

/// One layout of the sheet's content, as [BubblesFlush] observed it.
class _FlushLayout {
  const _FlushLayout({
    required this.width,
    required this.height,
    required this.bare,
    required this.clamped,
    required this.flush,
  });

  /// Logical pixels within which two measured heights are the same.
  static const double tolerance = 0.5;

  /// The same for widths, all but exact: a wrap point can lie between any two.
  static const double _widthTolerance = 1e-6;

  final double width;
  final double height;

  /// [height] without the part of the navigation bar the lift no longer clears,
  /// which content may pad itself by. Not all content does, so either height
  /// matching counts.
  final double bare;

  /// As tall as the viewport allows, so the height says little about it.
  final bool clamped;

  final double flush;

  bool matches(_FlushLayout other) => (width - other.width).abs() <= _widthTolerance && sameHeight(other);

  bool sameHeight(_FlushLayout other) =>
      (clamped && other.clamped) ||
      (height - other.height).abs() <= tolerance ||
      (bare - other.bare).abs() <= tolerance;

  /// Whether rewrapping can account for this height, given [other]'s: the same
  /// at the same width, no shorter when narrower, no taller when wider.
  bool isExplainedFrom(_FlushLayout other) {
    final wider = width - other.width;
    final squeezed = (clamped && height < other.height) || (other.clamped && other.height < height);
    final notShorter = height >= other.height - tolerance || bare >= other.bare - tolerance || clamped;
    final notTaller = height <= other.height + tolerance || bare <= other.bare + tolerance || other.clamped;
    if (wider > _widthTolerance) return notTaller;
    if (wider < -_widthTolerance) return notShorter;
    return matches(other) || squeezed;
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
