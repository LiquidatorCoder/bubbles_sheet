import 'dart:math' as math;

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
