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
/// So the flush at the content's own height is pinned. It moves when the
/// content changes. When the content merely reflows to a width this value
/// chose, the pin can rise (content that fills the screen grows as the
/// navigation-bar lift gives way) but never fall back. Above and below that height the flush still runs to 1 and 0,
/// always rising with the sheet's height and falling with the content's, so a
/// reflow during a drag or a settle can only confirm the width that caused it.
///
/// Internal: shared by the modal and paged sheets, not exported from the
/// package barrel.
@internal
class BubblesFlush extends ValueNotifier<double> {
  BubblesFlush(this._controller) : super(0) {
    _controller.addListener(_update);
    _update();
  }

  final SheetController _controller;
  double? _contentHeight;
  double _atContentHeight = 0;

  void _update() {
    final metrics = _controller.metrics;
    if (metrics == null) return;
    final viewportHeight = metrics.viewportSize.height;
    if (viewportHeight <= 0) return;
    final begin = viewportHeight * kBubblesFlushBegin;
    final end = viewportHeight * kBubblesFlushEnd;
    final contentHeight = metrics.contentSize.height;
    if (contentHeight != _contentHeight) {
      _contentHeight = contentHeight;
      _atContentHeight = _progress(contentHeight, begin, end);
    }

    final surfaceHeight = metrics.offset - metrics.viewportPadding.bottom;
    final pinned = _atContentHeight;
    final pin = switch (pinned) {
      <= 0 => math.max(contentHeight, begin),
      >= 1 => math.min(contentHeight, end),
      _ => contentHeight,
    };
    final next = surfaceHeight > pin
        ? lerpDouble(pinned, 1, _progress(surfaceHeight, pin, end))!
        : pinned * _progress(surfaceHeight, begin, pin);
    if (next == value) return;
    value = next;
    // Registered before the layout that applies the new width, so it runs ahead
    // of the controller's own deferred notification about that layout.
    WidgetsBinding.instance.addPostFrameCallback((_) => _absorbReflow());
  }

  void _absorbReflow() {
    final metrics = _controller.metrics;
    if (metrics == null) return;
    final viewportHeight = metrics.viewportSize.height;
    final contentHeight = _contentHeight = metrics.contentSize.height;
    _atContentHeight = math.max(
      _atContentHeight,
      _progress(contentHeight, viewportHeight * kBubblesFlushBegin, viewportHeight * kBubblesFlushEnd),
    );
  }

  static double _progress(double height, double from, double to) =>
      to > from ? ((height - from) / (to - from)).clamp(0.0, 1.0) : 1;

  @override
  void dispose() {
    _controller.removeListener(_update);
    super.dispose();
  }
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
