import 'package:bubbles_sheet/src/bubbles_sheet_actions.dart';
import 'package:bubbles_sheet/src/device_corner_radius.dart';
import 'package:bubbles_sheet/src/pressable.dart';
import 'package:bubbles_sheet/src/sheet_accessibility.dart';
import 'package:flutter/foundation.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The chrome colours for one brightness.
///
/// A sheet picks between [BubblesSheetThemeData.light] and
/// [BubblesSheetThemeData.dark] from its own `dark` flag, not from the ambient
/// [Theme] brightness — a sheet is often deliberately inverted against the
/// screen behind it.
@immutable
class BubblesSheetPalette {
  const BubblesSheetPalette({
    required this.surface,
    required this.title,
    required this.dragHandle,
    required this.closeButtonBackground,
    required this.closeButtonIcon,
    required this.action,
    required this.disabledAction,
    this.surfaceShadow = const <BoxShadow>[],
  });

  /// Fill behind the sheet, under the rounded corners.
  final Color surface;

  /// Colour applied to [BubblesSheetThemeData.titleStyle].
  final Color title;

  /// The 36×4 grab handle.
  final Color dragHandle;

  /// Fill of the circular leading close button.
  final Color closeButtonBackground;

  /// Glyph inside the leading close button.
  final Color closeButtonIcon;

  /// Label colour for an enabled header [BubblesSheetAction].
  final Color action;

  /// Label colour for a disabled header [BubblesSheetAction].
  final Color disabledAction;

  /// Cast under the floating sheet.
  final List<BoxShadow> surfaceShadow;

  /// Warm, cream-on-black defaults — the palette the package ships with.
  static const BubblesSheetPalette cream = BubblesSheetPalette(
    surface: Color(0xFFFAF9F5),
    title: Color(0xFF111111),
    dragHandle: Color(0xFFCFC7BD),
    closeButtonBackground: Color(0xFFEFE9DE),
    closeButtonIcon: Color(0xFF111111),
    action: Color(0xFFD97757),
    disabledAction: Color(0xFF7A7770),
    surfaceShadow: [
      BoxShadow(color: Color(0x14141413), offset: Offset(0, 4), blurRadius: 12, spreadRadius: -2),
      BoxShadow(color: Color(0x0A141413), offset: Offset(0, 1), blurRadius: 3),
    ],
  );

  /// The dark counterpart to [cream].
  static const BubblesSheetPalette charcoal = BubblesSheetPalette(
    surface: Color(0xFF181715),
    title: Color(0xFFFAF9F5),
    dragHandle: Color(0x4DFFFFFF),
    closeButtonBackground: Color(0xFF252320),
    closeButtonIcon: Color(0xFFFAF9F5),
    action: Color(0xFFD97757),
    disabledAction: Color(0xFFA09D96),
    surfaceShadow: [
      BoxShadow(color: Color(0x14141413), offset: Offset(0, 4), blurRadius: 12, spreadRadius: -2),
      BoxShadow(color: Color(0x0A141413), offset: Offset(0, 1), blurRadius: 3),
      // A hairline edge: the soft shadows are invisible on a dark app.
      BoxShadow(color: Color(0x1FFFFFFF), spreadRadius: 0.5),
    ],
  );

  BubblesSheetPalette copyWith({
    Color? surface,
    Color? title,
    Color? dragHandle,
    Color? closeButtonBackground,
    Color? closeButtonIcon,
    Color? action,
    Color? disabledAction,
    List<BoxShadow>? surfaceShadow,
  }) {
    return BubblesSheetPalette(
      surface: surface ?? this.surface,
      title: title ?? this.title,
      dragHandle: dragHandle ?? this.dragHandle,
      closeButtonBackground: closeButtonBackground ?? this.closeButtonBackground,
      closeButtonIcon: closeButtonIcon ?? this.closeButtonIcon,
      action: action ?? this.action,
      disabledAction: disabledAction ?? this.disabledAction,
      surfaceShadow: surfaceShadow ?? this.surfaceShadow,
    );
  }

  static BubblesSheetPalette lerp(BubblesSheetPalette a, BubblesSheetPalette b, double t) {
    return BubblesSheetPalette(
      surface: Color.lerp(a.surface, b.surface, t)!,
      title: Color.lerp(a.title, b.title, t)!,
      dragHandle: Color.lerp(a.dragHandle, b.dragHandle, t)!,
      closeButtonBackground: Color.lerp(a.closeButtonBackground, b.closeButtonBackground, t)!,
      closeButtonIcon: Color.lerp(a.closeButtonIcon, b.closeButtonIcon, t)!,
      action: Color.lerp(a.action, b.action, t)!,
      disabledAction: Color.lerp(a.disabledAction, b.disabledAction, t)!,
      surfaceShadow: BoxShadow.lerpList(a.surfaceShadow, b.surfaceShadow, t) ?? b.surfaceShadow,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BubblesSheetPalette &&
        other.surface == surface &&
        other.title == title &&
        other.dragHandle == dragHandle &&
        other.closeButtonBackground == closeButtonBackground &&
        other.closeButtonIcon == closeButtonIcon &&
        other.action == action &&
        other.disabledAction == disabledAction &&
        listEquals(other.surfaceShadow, surfaceShadow);
  }

  @override
  int get hashCode => Object.hash(
    surface,
    title,
    dragHandle,
    closeButtonBackground,
    closeButtonIcon,
    action,
    disabledAction,
    Object.hashAll(surfaceShadow),
  );
}

/// The sheet's geometry — insets, radii, and the padding around each chrome
/// slot.
@immutable
class BubblesSheetMetrics {
  const BubblesSheetMetrics({
    this.inset = 16,
    this.topInset = 6,
    this.topRadius = 32,
    this.headerPadding = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    this.ctaPadding = const EdgeInsets.fromLTRB(20, 12, 20, 16),
    this.footerPadding = const EdgeInsets.fromLTRB(20, 12, 20, 12),
    this.headerRowHeight = 44,
    this.headerSlotWidth = 44,
    this.closeButtonSize = 36,
    this.dragHandleSize = const Size(36, 4),
    this.deviceCornerRadius,
    this.maxWidth,
  });

  /// How far the floating sheet sits in from the screen edges. Lerps to zero as
  /// the sheet approaches its largest detent.
  final double inset;

  /// Gap between the status bar and the top of the sheet at its largest detent.
  final double topInset;

  /// Radius of the sheet's top corners.
  final double topRadius;

  /// Padding around the header row (close button, title, trailing action).
  final EdgeInsets headerPadding;

  /// Padding around the sticky primary CTA.
  final EdgeInsets ctaPadding;

  /// Padding around the sticky footer.
  final EdgeInsets footerPadding;

  /// Height of the header row.
  final double headerRowHeight;

  /// Width reserved for the header's leading and trailing slots.
  ///
  /// Separate from [closeButtonSize] so the tap target and the space the title
  /// centres between can be tuned independently, and separate from
  /// [headerRowHeight] because a taller header is not a wider one.
  final double headerSlotWidth;

  /// Diameter of the circular close button.
  final double closeButtonSize;

  /// Size of the grab handle.
  final Size dragHandleSize;

  /// Overrides the device's bottom screen-corner radius, in logical pixels.
  ///
  /// The sheet's bottom corners lerp up to this as it goes flush, so the curve
  /// continues into the bezel instead of cutting across it. While the sheet
  /// floats its bottom corners are concentric with the bezel
  /// (`deviceCornerRadius - inset`) but never tighter than [topRadius], so on a
  /// square display (zero) they mirror the top corners.
  ///
  /// Leave it null — the default — and the radius is resolved from the display
  /// for you, on both iOS and Android. See [BubblesDeviceCornerRadius]. Set it
  /// to force a value: a design that wants a specific curve, or a test that
  /// needs a fixed one. Zero squares the bottom edge off once the sheet is flush.
  final double? deviceCornerRadius;

  /// The widest the sheet grows, in logical pixels; null fills the screen.
  ///
  /// On a screen with room to spare between the insets, the sheet is centred at
  /// this width and stays a floating card at every detent.
  final double? maxWidth;

  /// The bottom corner radius to draw with, in logical pixels.
  ///
  /// [deviceCornerRadius] when set, otherwise whatever
  /// [BubblesDeviceCornerRadius] can resolve from the display.
  double resolveDeviceCornerRadius(BuildContext context) {
    return deviceCornerRadius ?? BubblesDeviceCornerRadius.resolve(context);
  }

  /// Total height of the header chrome: grab handle, its padding, and the
  /// header row.
  ///
  /// One formula, so a `PreferredSizeWidget` header reserves exactly what it
  /// goes on to paint.
  double get headerHeight => dragHandleSize.height + 10 + headerRowHeight + headerPadding.vertical;

  BubblesSheetMetrics copyWith({
    double? inset,
    double? topInset,
    double? topRadius,
    EdgeInsets? headerPadding,
    EdgeInsets? ctaPadding,
    EdgeInsets? footerPadding,
    double? headerRowHeight,
    double? headerSlotWidth,
    double? closeButtonSize,
    Size? dragHandleSize,
    double? deviceCornerRadius,
    bool resetDeviceCornerRadius = false,
    double? maxWidth,
    bool resetMaxWidth = false,
  }) {
    return BubblesSheetMetrics(
      inset: inset ?? this.inset,
      topInset: topInset ?? this.topInset,
      topRadius: topRadius ?? this.topRadius,
      headerPadding: headerPadding ?? this.headerPadding,
      ctaPadding: ctaPadding ?? this.ctaPadding,
      footerPadding: footerPadding ?? this.footerPadding,
      headerRowHeight: headerRowHeight ?? this.headerRowHeight,
      headerSlotWidth: headerSlotWidth ?? this.headerSlotWidth,
      closeButtonSize: closeButtonSize ?? this.closeButtonSize,
      dragHandleSize: dragHandleSize ?? this.dragHandleSize,
      deviceCornerRadius: resetDeviceCornerRadius ? null : (deviceCornerRadius ?? this.deviceCornerRadius),
      maxWidth: resetMaxWidth ? null : (maxWidth ?? this.maxWidth),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BubblesSheetMetrics &&
        other.inset == inset &&
        other.topInset == topInset &&
        other.topRadius == topRadius &&
        other.headerPadding == headerPadding &&
        other.ctaPadding == ctaPadding &&
        other.footerPadding == footerPadding &&
        other.headerRowHeight == headerRowHeight &&
        other.headerSlotWidth == headerSlotWidth &&
        other.closeButtonSize == closeButtonSize &&
        other.dragHandleSize == dragHandleSize &&
        other.deviceCornerRadius == deviceCornerRadius &&
        other.maxWidth == maxWidth;
  }

  @override
  int get hashCode => Object.hash(
    inset,
    topInset,
    topRadius,
    headerPadding,
    ctaPadding,
    footerPadding,
    headerRowHeight,
    headerSlotWidth,
    closeButtonSize,
    dragHandleSize,
    deviceCornerRadius,
    maxWidth,
  );
}

/// Hooks fired at the moments a sheet wants to feel physical.
///
/// All null by default — the package deliberately doesn't call
/// `HapticFeedback` itself, so an app can route these through whatever haptics
/// façade and user setting it already has.
@immutable
class BubblesSheetHaptics {
  const BubblesSheetHaptics({this.onPresent, this.onDismiss, this.onBack});

  /// A sheet is being pushed.
  final VoidCallback? onPresent;

  /// The close button or a back button was tapped.
  final VoidCallback? onDismiss;

  /// A paged sheet stepped back a page.
  final VoidCallback? onBack;

  BubblesSheetHaptics copyWith({VoidCallback? onPresent, VoidCallback? onDismiss, VoidCallback? onBack}) {
    return BubblesSheetHaptics(
      onPresent: onPresent ?? this.onPresent,
      onDismiss: onDismiss ?? this.onDismiss,
      onBack: onBack ?? this.onBack,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BubblesSheetHaptics &&
        other.onPresent == onPresent &&
        other.onDismiss == onDismiss &&
        other.onBack == onBack;
  }

  @override
  int get hashCode => Object.hash(onPresent, onDismiss, onBack);
}

/// The chrome's screen-reader strings.
///
/// A null [close] or [back] takes Material's localized tooltip; a null
/// [grabber] or [grabberHint] takes the English default, which Material has no
/// translation for.
@immutable
class BubblesSheetLabels {
  const BubblesSheetLabels({this.grabber, this.grabberHint, this.close, this.back});

  /// The grab handle. English default: "Sheet grabber".
  final String? grabber;

  /// What the grabber can do, on a sheet with more than one height.
  final String? grabberHint;

  /// The default close button.
  final String? close;

  /// A paged sheet's back button.
  final String? back;

  BubblesSheetLabels copyWith({String? grabber, String? grabberHint, String? close, String? back}) {
    return BubblesSheetLabels(
      grabber: grabber ?? this.grabber,
      grabberHint: grabberHint ?? this.grabberHint,
      close: close ?? this.close,
      back: back ?? this.back,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BubblesSheetLabels &&
        other.grabber == grabber &&
        other.grabberHint == grabberHint &&
        other.close == close &&
        other.back == back;
  }

  @override
  int get hashCode => Object.hash(grabber, grabberHint, close, back);
}

/// Everything a `showBubblesSheet` sheet needs that isn't the sheet itself:
/// colours, geometry, type, icons, haptics, and how the primary CTA renders.
///
/// Register it on the app's theme so every sheet picks it up:
///
/// ```dart
/// MaterialApp(
///   theme: ThemeData.light().copyWith(
///     extensions: const [BubblesSheetThemeData(/* … */)],
///   ),
/// )
/// ```
///
/// Every field has a working default, so the package renders correctly with no
/// registration at all.
@immutable
class BubblesSheetThemeData extends ThemeExtension<BubblesSheetThemeData> {
  const BubblesSheetThemeData({
    this.light = BubblesSheetPalette.cream,
    this.dark = BubblesSheetPalette.charcoal,
    this.metrics = const BubblesSheetMetrics(),
    this.titleStyle = _defaultTitleStyle,
    this.actionStyle = _defaultActionStyle,
    this.closeIcon = Icons.close_rounded,
    this.backIcon = Icons.arrow_back_ios_new_rounded,
    this.ctaBuilder = buildDefaultCta,
    this.closeBuilder = buildDefaultClose,
    this.actionIconBuilder = buildDefaultActionIcon,
    this.haptics = const BubblesSheetHaptics(),
    this.labels = const BubblesSheetLabels(),
  });

  /// Chrome colours for a sheet opened with `dark: false` (the default).
  final BubblesSheetPalette light;

  /// Chrome colours for a sheet opened with `dark: true`.
  final BubblesSheetPalette dark;

  final BubblesSheetMetrics metrics;

  /// Header title. Any colour on it is replaced by the palette's `title`.
  final TextStyle titleStyle;

  /// Trailing header action label. Any colour on it is replaced by the
  /// palette's `action` / `disabledAction`.
  final TextStyle actionStyle;

  /// Glyph in the leading close button.
  final IconData closeIcon;

  /// Glyph in a paged sheet's back button.
  final IconData backIcon;

  /// How the sticky primary CTA renders. Defaults to [buildDefaultCta], a pill
  /// button drawn from the ambient [ColorScheme].
  final BubblesSheetCtaWidgetBuilder ctaBuilder;

  /// How the header's close control renders. Defaults to
  /// [buildDefaultClose], the package's own circle.
  final BubblesSheetCloseWidgetBuilder closeBuilder;

  /// How a header [BubblesSheetAction] with an icon renders. Defaults to
  /// [buildDefaultActionIcon], drawn like the close circle.
  final BubblesSheetActionIconWidgetBuilder actionIconBuilder;

  final BubblesSheetHaptics haptics;

  final BubblesSheetLabels labels;

  /// The registered theme, or the package defaults when none is registered.
  static BubblesSheetThemeData of(BuildContext context) {
    return Theme.of(context).extension<BubblesSheetThemeData>() ?? const BubblesSheetThemeData();
  }

  /// The palette a sheet opened with [dark] should use.
  BubblesSheetPalette paletteFor({required bool dark}) => dark ? this.dark : light;

  @override
  BubblesSheetThemeData copyWith({
    BubblesSheetPalette? light,
    BubblesSheetPalette? dark,
    BubblesSheetMetrics? metrics,
    TextStyle? titleStyle,
    TextStyle? actionStyle,
    IconData? closeIcon,
    IconData? backIcon,
    BubblesSheetCtaWidgetBuilder? ctaBuilder,
    BubblesSheetCloseWidgetBuilder? closeBuilder,
    BubblesSheetActionIconWidgetBuilder? actionIconBuilder,
    BubblesSheetHaptics? haptics,
    BubblesSheetLabels? labels,
  }) {
    return BubblesSheetThemeData(
      light: light ?? this.light,
      dark: dark ?? this.dark,
      metrics: metrics ?? this.metrics,
      titleStyle: titleStyle ?? this.titleStyle,
      actionStyle: actionStyle ?? this.actionStyle,
      closeIcon: closeIcon ?? this.closeIcon,
      backIcon: backIcon ?? this.backIcon,
      ctaBuilder: ctaBuilder ?? this.ctaBuilder,
      closeBuilder: closeBuilder ?? this.closeBuilder,
      actionIconBuilder: actionIconBuilder ?? this.actionIconBuilder,
      haptics: haptics ?? this.haptics,
      labels: labels ?? this.labels,
    );
  }

  @override
  BubblesSheetThemeData lerp(ThemeExtension<BubblesSheetThemeData>? other, double t) {
    if (other is! BubblesSheetThemeData) return this;
    // Icons, builders and callbacks can't be interpolated — they snap at the
    // midpoint, the same thing IconThemeData does.
    final snapped = t < 0.5 ? this : other;
    return BubblesSheetThemeData(
      light: BubblesSheetPalette.lerp(light, other.light, t),
      dark: BubblesSheetPalette.lerp(dark, other.dark, t),
      metrics: t < 0.5 ? metrics : other.metrics,
      titleStyle: TextStyle.lerp(titleStyle, other.titleStyle, t)!,
      actionStyle: TextStyle.lerp(actionStyle, other.actionStyle, t)!,
      closeIcon: snapped.closeIcon,
      backIcon: snapped.backIcon,
      ctaBuilder: snapped.ctaBuilder,
      closeBuilder: snapped.closeBuilder,
      actionIconBuilder: snapped.actionIconBuilder,
      haptics: snapped.haptics,
      labels: snapped.labels,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BubblesSheetThemeData &&
        other.light == light &&
        other.dark == dark &&
        other.metrics == metrics &&
        other.titleStyle == titleStyle &&
        other.actionStyle == actionStyle &&
        other.closeIcon == closeIcon &&
        other.backIcon == backIcon &&
        other.ctaBuilder == ctaBuilder &&
        other.closeBuilder == closeBuilder &&
        other.actionIconBuilder == actionIconBuilder &&
        other.haptics == haptics &&
        other.labels == labels;
  }

  @override
  int get hashCode => Object.hash(
    light,
    dark,
    metrics,
    titleStyle,
    actionStyle,
    closeIcon,
    backIcon,
    ctaBuilder,
    closeBuilder,
    actionIconBuilder,
    haptics,
    labels,
  );
}

const TextStyle _defaultTitleStyle = TextStyle(
  fontSize: 20,
  fontWeight: FontWeight.w800,
  letterSpacing: -0.2,
  height: 1.15,
);

const TextStyle _defaultActionStyle = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, height: 1.2);

/// The header's close control: the glyph, what pressing it does, and the
/// chrome it is being drawn against.
///
/// Handed to a [BubblesSheetCloseWidgetBuilder] so a host can draw the control
/// with its own button component. Dismissal stays the package's — a host that
/// had to close the sheet itself is a host that can forget to.
@immutable
class BubblesSheetClose {
  const BubblesSheetClose({
    required this.icon,
    required this.onPressed,
    required this.palette,
    required this.size,
  });

  /// [BubblesSheetThemeData.closeIcon], passed through so a builder that only
  /// wants a different button need not restate the glyph.
  final IconData icon;

  /// Dismisses the sheet, haptics and all.
  final VoidCallback onPressed;

  /// The chrome for *this* sheet's brightness. A sheet picks its palette from
  /// its own `dark` flag rather than the ambient theme, so a builder cannot
  /// work this out from context.
  final BubblesSheetPalette palette;

  /// [BubblesSheetMetrics.closeButtonSize]. A builder is free to ignore it,
  /// but the header reserved a slot on the assumption it would not.
  final double size;
}

/// Renders the header's close control. Set on
/// [BubblesSheetThemeData.closeBuilder].
///
/// The counterpart to [BubblesSheetCtaWidgetBuilder]: the package's circle is
/// a reasonable default, but an app with a button component of its own should
/// not be stuck with one control in the sheet that no design system drew.
typedef BubblesSheetCloseWidgetBuilder = Widget Function(BuildContext context, BubblesSheetClose close);

/// The package's stock close control: a filled circle carrying the close
/// glyph, sized and coloured from the sheet's own chrome.
///
/// Replace it via [BubblesSheetThemeData.closeBuilder] to use your own button.
Widget buildDefaultClose(BuildContext context, BubblesSheetClose close) {
  return Semantics(
    container: true,
    button: true,
    label:
        BubblesSheetThemeData.of(context).labels.close ?? bubblesLocalizations(context)?.closeButtonTooltip ?? 'Close',
    child: BubblesPressable(
      onTap: close.onPressed,
      focusColor: close.palette.closeButtonIcon,
      pressedScale: 0.92,
      // Center, so the slot's constraints stop here. A tight parent — which is
      // what NavigationToolbar hands its leading slot — otherwise wins over
      // Container's own width/height and inflates the circle.
      layout: (visual) => Center(child: visual),
      builder: (context, _) => Container(
        width: close.size,
        height: close.size,
        decoration: BoxDecoration(color: close.palette.closeButtonBackground, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Icon(close.icon, size: 18, color: close.palette.closeButtonIcon),
      ),
    ),
  );
}

/// The header's trailing icon action: the glyph, what pressing it does, and the
/// chrome it is being drawn against.
///
/// Handed to a [BubblesSheetActionIconWidgetBuilder] so a host can draw the
/// control with its own button component.
@immutable
class BubblesSheetActionIcon {
  const BubblesSheetActionIcon({
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.palette,
    required this.size,
  });

  /// [BubblesSheetAction.icon].
  final IconData icon;

  /// [BubblesSheetAction.label], the button's screen-reader label.
  final String label;

  /// Runs the action; null when the action is disabled.
  final VoidCallback? onPressed;

  /// The chrome for *this* sheet's brightness.
  final BubblesSheetPalette palette;

  /// [BubblesSheetMetrics.closeButtonSize], so the button matches the close
  /// button opposite it.
  final double size;
}

/// Renders a header [BubblesSheetAction] that has an icon. Set on
/// [BubblesSheetThemeData.actionIconBuilder].
typedef BubblesSheetActionIconWidgetBuilder = Widget Function(BuildContext context, BubblesSheetActionIcon action);

/// The package's stock trailing icon button: a filled circle drawn like
/// [buildDefaultClose], with the glyph in the palette's disabled colour when
/// disabled and a tooltip carrying the label.
///
/// Replace it via [BubblesSheetThemeData.actionIconBuilder] to use your own button.
Widget buildDefaultActionIcon(BuildContext context, BubblesSheetActionIcon action) {
  final enabled = action.onPressed != null;
  return Semantics(
    container: true,
    button: true,
    enabled: enabled,
    label: action.label,
    // The Tooltip is for sighted users (hover, long-press); the Semantics
    // above already names the button, so it must not announce the label again.
    child: Tooltip(
      message: action.label,
      excludeFromSemantics: true,
      child: BubblesPressable(
        onTap: action.onPressed,
        focusColor: action.palette.closeButtonIcon,
        pressedScale: 0.92,
        // Center, so the slot's tight constraints stop here instead of
        // overriding the Container's own width/height (see buildDefaultClose).
        layout: (visual) => Center(child: visual),
        builder: (context, _) => Container(
          width: action.size,
          height: action.size,
          decoration: BoxDecoration(color: action.palette.closeButtonBackground, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: Icon(
            action.icon,
            size: 18,
            color: enabled ? action.palette.closeButtonIcon : action.palette.disabledAction,
          ),
        ),
      ),
    ),
  );
}

/// The package's stock primary CTA: a full-width pill drawn from the ambient
/// [ColorScheme], so it inherits an app's brand colour without any wiring.
///
/// Replace it via `BubblesSheetThemeData.ctaBuilder` to use your own button.
Widget buildDefaultCta(BuildContext context, BubblesSheetCta cta) {
  final scheme = Theme.of(context).colorScheme;
  final enabled = cta.enabled && cta.onTap != null;
  // 0.48, not Material's 0.38: the least that reads at 3:1 on the cream pill.
  final foreground = enabled ? scheme.onPrimary : scheme.onSurface.withValues(alpha: 0.48);
  return Semantics(
    container: true,
    button: true,
    enabled: enabled,
    label: cta.title,
    child: BubblesPressable(
      onTap: enabled ? cta.onTap : null,
      focusColor: scheme.onSurface,
      shape: const StadiumBorder(),
      pressedScale: 0.96,
      builder: (context, down) => AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        // A minimum, so large text grows the pill rather than overflowing it.
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        decoration: BoxDecoration(
          color: enabled
              ? (down ? Color.lerp(scheme.primary, Colors.black, 0.12)! : scheme.primary)
              : scheme.onSurface.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Align(
          heightFactor: 1,
          // The Semantics above already names the button.
          child: ExcludeSemantics(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (cta.icon != null) ...[
                  Icon(cta.icon, size: 17, color: foreground),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    cta.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      color: foreground,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
