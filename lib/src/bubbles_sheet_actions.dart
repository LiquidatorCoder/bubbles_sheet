// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The sticky primary action pinned to the bottom of a sheet.
///
/// It stays put while the body scrolls, so the committing tap is always where
/// the thumb already is.
@immutable
class BubblesSheetCta {
  const BubblesSheetCta({required this.title, required this.onTap, this.icon, this.enabled = true});

  final String title;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool enabled;
}

/// Builds the sticky primary action for a sheet, letting a host app render its
/// own button rather than the package's default pill.
typedef BubblesSheetCtaBuilder = BubblesSheetCta? Function(BuildContext context);

/// Renders a [BubblesSheetCta] as a widget. Set on
/// `BubblesSheetThemeData.ctaBuilder`.
typedef BubblesSheetCtaWidgetBuilder = Widget Function(BuildContext context, BubblesSheetCta cta);

/// An action in the header's trailing slot — the counterpart to the leading
/// close button.
///
/// With no [icon] it renders [label] as text. With an [icon] it renders a
/// circular icon button the same size as the close button, and [label] becomes
/// the button's screen-reader label.
///
/// Use it for a secondary action that doesn't commit the sheet ("Clear",
/// "Edit", "Skip"); the committing action belongs in the [BubblesSheetCta].
@immutable
class BubblesSheetAction {
  const BubblesSheetAction({required this.label, required this.onTap, this.enabled = true, this.icon});

  final String label;
  final VoidCallback? onTap;
  final bool enabled;

  /// When set, the header draws an icon button instead of the text [label].
  final IconData? icon;
}
