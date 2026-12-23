import 'package:bubbles_sheet/src/bubbles_sheet_theme.dart';
import 'package:bubbles_sheet/src/pressable.dart';
import 'package:bubbles_sheet/src/sheet_accessibility.dart';
import 'package:bubbles_sheet/src/sheet_physics.dart';
import 'package:bubbles_sheet/src/sheet_route.dart';
import 'package:bubbles_sheet/src/sheet_viewport.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

/// Push a paged modal sheet: a multi-page flow inside one Bubbles sheet.
///
/// [builder] builds the first page. Push further pages from inside it with the
/// inner navigator, using smooth_sheets' `PagedSheetRoute` (re-exported by this
/// package):
///
/// ```dart
/// showBubblesPagedSheet<void>(
///   context,
///   builder: (_) => const ChoosePage(),
/// );
///
/// // Inside ChoosePage:
/// Navigator.of(context).push(
///   PagedSheetRoute<void>(builder: (_) => const DetailsPage()),
/// );
/// ```
///
/// Give each page a [BubblesPagedSheetHeader]; its close button dismisses the
/// whole sheet and its back button pops the inner navigator. To dismiss the
/// sheet from your own widgets, pop the navigator that hosts it:
/// `Navigator.of(context, rootNavigator: true).pop(result)` when the sheet was
/// pushed on the root navigator (the default), or the navigator the sheet was
/// pushed on when [useRootNavigator] is false. The inner `Navigator.of(context)`
/// pops a page, not the sheet.
///
/// Unlike a hand-assembled `ModalSheetRoute`, the route owns its
/// `SheetController` and disposes it only once the sheet has left the screen,
/// and it shares the modal sheets' snap spring, swipe-dismiss sensitivity,
/// transition, barrier and present haptic.
///
/// Pages are fit-to-content: the sheet grows and shrinks to the current page.
///
/// A system back steps back a page, and closes the sheet from the first one.
/// The barrier, a swipe and the header's close button close it from any page.
///
/// - [dark] draws this package's paged chrome from
///   `BubblesSheetThemeData.dark`. Body content is responsible for its own
///   colours.
/// - [routeSettings] names the sheet's route for observers and analytics.
///
/// Page transitions last 400ms unless the app supplies its own
/// `PagedSheetRouteTheme` duration or a route sets one.
Future<T?> showBubblesPagedSheet<T extends Object?>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool swipeDismissible = true,
  Color barrierColor = const Color(0x33000000),
  bool useRootNavigator = true,
  bool dark = false,
  RouteSettings? routeSettings,
}) {
  BubblesSheetThemeData.of(context).haptics.onPresent?.call();
  final controller = SheetController();
  final pages = GlobalKey<NavigatorState>();
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  return navigator.push<T>(
    BubblesSheetRoute<T>(
      // Disposed by the route once the sheet is gone; see [BubblesSheetRoute].
      controller: controller,
      settings: routeSettings,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      pageNavigatorKey: pages,
      barrierColor: barrierColor,
      barrierDismissible: barrierDismissible,
      swipeDismissible: swipeDismissible,
      viewportBuilder: (ctx, child) => BubblesPagedSheetViewport(controller: controller, child: child),
      builder: (ctx) {
        final routes = PagedSheetRouteTheme.of(ctx);
        return _BubblesPagedScope(
          dark: dark,
          child: PagedSheetRouteTheme(
            data: PagedSheetRouteThemeData(
              scrollConfiguration: routes?.scrollConfiguration,
              dragConfiguration: routes?.dragConfiguration,
              initialOffset: routes?.initialOffset,
              snapGrid: routes?.snapGrid,
              transitionsBuilder: routes?.transitionsBuilder,
              transitionDuration: routes?.transitionDuration ?? const Duration(milliseconds: 400),
            ),
            child: PagedSheet(
              controller: controller,
              // The height moves with the page slide.
              transitionCurve: Curves.fastEaseInToSlowEaseOut,
              physics: ClampingSheetPhysics(spring: kBubblesPagedSnapSpring),
              decoration: SheetDecorationBuilder(
                size: SheetSize.stretch,
                builder: (ctx, child) => BubblesPagedSheetSurface(controller: controller, child: child),
              ),
              navigator: Navigator(
                key: pages,
                onGenerateInitialRoutes: (navigator, initialRoute) => [
                  // The first page sets the sheet's width, so it must fill it.
                  PagedSheetRoute<void>(
                    builder: (_) => SizedBox(
                      width: double.infinity,
                      child: Builder(builder: builder),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Carries `showBubblesPagedSheet`'s `dark` to the paged chrome. Outside it the
/// chrome is light.
class _BubblesPagedScope extends InheritedWidget {
  const _BubblesPagedScope({required this.dark, required super.child});

  final bool dark;

  static bool darkOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_BubblesPagedScope>()?.dark ?? false;

  @override
  bool updateShouldNotify(_BubblesPagedScope oldWidget) => dark != oldWidget.dark;
}

/// The navigator the paged sheet's route lives on.
///
/// A page's nearest navigator is the sheet's inner page navigator; the sheet
/// itself sits on whichever navigator it was pushed to, which is the root one
/// only by default. That is the navigator above the inner one.
///
/// `Navigator.of` returns the navigator itself when handed its own context, so
/// the lookup has to start from the inner navigator's parent.
NavigatorState _hostNavigator(BuildContext context) {
  final inner = Navigator.of(context);
  return inner.context.findAncestorStateOfType<NavigatorState>() ?? Navigator.of(context, rootNavigator: true);
}

/// The Bubbles route hosting this page; null in a hand-assembled sheet.
BubblesSheetRoute<Object?>? _hostRoute(BuildContext context) {
  final route = BubblesSheetRouteScope.maybeOf(context);
  if (route == null || Navigator.maybeOf(context) == null) return null;
  return identical(route.navigator, _hostNavigator(context)) ? route : null;
}

/// Closes the whole sheet from one of its pages.
void _closeSheet(BuildContext context) {
  BubblesSheetThemeData.of(context).haptics.onDismiss?.call();
  final route = _hostRoute(context);
  if (route != null) {
    route.dismissSheet();
  } else {
    _hostNavigator(context).maybePop();
  }
}

/// Top chrome for a page inside a `PagedSheet`. Drag handle + circular leading
/// button + centered title.
///
/// - [showClose] uses the theme's close icon and pops the route that hosts the
///   paged sheet (dismisses the whole sheet), honouring its `PopScope`.
/// - [showBack] uses the theme's back icon and pops the inner navigator
///   (returns to the previous page in the paged sheet).
class BubblesPagedSheetHeader extends StatelessWidget implements PreferredSizeWidget {
  const BubblesPagedSheetHeader({
    required this.title,
    this.showClose = false,
    this.showBack = false,
    this.metrics = const BubblesSheetMetrics(),
    super.key,
  });

  final String title;
  final bool showClose;
  final bool showBack;

  /// This header's geometry.
  ///
  /// It comes from the widget rather than the ambient theme because
  /// [preferredSize] is read before there is a [BuildContext] to look a theme
  /// up from, and the size the header reserves has to be the size it paints.
  /// Reading geometry from the theme in `build` while reserving the default
  /// here would let the two drift apart silently — the same wart [AppBar] has
  /// with `AppBarTheme.toolbarHeight`. Colours, icons, type and haptics still
  /// come from the theme; only measurements live here.
  ///
  /// Pass the metrics registered on [BubblesSheetThemeData] if they aren't the
  /// defaults.
  final BubblesSheetMetrics metrics;

  @override
  Size get preferredSize => Size.fromHeight(metrics.headerHeight);

  @override
  Widget build(BuildContext context) {
    final theme = BubblesSheetThemeData.of(context);
    final palette = theme.paletteFor(dark: _BubblesPagedScope.darkOf(context));
    return Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            // Sized from this header's metrics, not the theme's: the handle's
            // height is part of what preferredSize reserved above.
            child: BubblesPagedSheetDragHandle(size: metrics.dragHandleSize),
          ),
          Padding(
            padding: metrics.headerPadding,
            child: SizedBox(
              height: metrics.headerRowHeight,
              child: Row(
                children: [
                  SizedBox(
                    width: metrics.headerSlotWidth,
                    height: metrics.headerRowHeight,
                    child: showClose
                        ? theme.closeBuilder(
                            context,
                            BubblesSheetClose(
                              icon: theme.closeIcon,
                              onPressed: () => _closeSheet(context),
                              palette: palette,
                              size: theme.metrics.closeButtonSize,
                            ),
                          )
                        : showBack
                        ? BubblesPagedSheetCircleButton(
                            icon: theme.backIcon,
                            semanticLabel:
                                theme.labels.back ?? bubblesLocalizations(context)?.backButtonTooltip ?? 'Back',
                            onTap: () {
                              theme.haptics.onBack?.call();
                              Navigator.of(context).pop();
                            },
                          )
                        : null,
                  ),
                  Expanded(
                    child: Center(
                      child: Semantics(
                        header: true,
                        namesRoute: true,
                        child: Text(
                          title,
                          style: theme.titleStyle.copyWith(color: palette.title),
                          textScaler: MediaQuery.textScalerOf(
                            context,
                          ).clamp(maxScaleFactor: kBubblesMaxHeaderTextScale),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: metrics.headerSlotWidth),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class BubblesPagedSheetDragHandle extends StatelessWidget {
  const BubblesPagedSheetDragHandle({this.size, super.key});

  /// Overrides the themed handle size. [BubblesPagedSheetHeader] passes its own
  /// so the handle matches the height the header reserved.
  final Size? size;

  @override
  Widget build(BuildContext context) {
    final theme = BubblesSheetThemeData.of(context);
    final size = this.size ?? theme.metrics.dragHandleSize;
    final swipeDismissible = _hostRoute(context)?.swipeDismissible ?? false;
    return Semantics(
      label: theme.labels.grabber ?? 'Sheet grabber',
      container: true,
      onDismiss: swipeDismissible ? () => _closeSheet(context) : null,
      child: Container(
        width: size.width,
        height: size.height,
        decoration: BoxDecoration(
          color: theme.paletteFor(dark: _BubblesPagedScope.darkOf(context)).dragHandle,
          borderRadius: BorderRadius.circular(size.height / 2),
        ),
      ),
    );
  }
}

class BubblesPagedSheetCircleButton extends StatelessWidget {
  const BubblesPagedSheetCircleButton({required this.icon, required this.onTap, this.semanticLabel, super.key});

  final IconData icon;
  final VoidCallback onTap;

  /// What a screen reader calls the button.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = BubblesSheetThemeData.of(context);
    final palette = theme.paletteFor(dark: _BubblesPagedScope.darkOf(context));
    return Semantics(
      container: true,
      button: true,
      label: semanticLabel,
      child: BubblesPressable(
        onTap: onTap,
        focusColor: palette.closeButtonIcon,
        pressedScale: 0.92,
        // Center for the same reason as the modal header's close button: the
        // enclosing slot's constraints must not decide the circle's size.
        layout: (visual) => Center(child: visual),
        builder: (context, _) => Container(
          width: theme.metrics.closeButtonSize,
          height: theme.metrics.closeButtonSize,
          decoration: BoxDecoration(color: palette.closeButtonBackground, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: Icon(icon, size: 16, color: palette.closeButtonIcon),
        ),
      ),
    );
  }
}

/// Viewport chrome for a paged modal sheet: floats the sheet on its inset,
/// lerps to flush as it nears the large detent, and lifts the whole sheet above
/// the software keyboard and, on Android, the navigation bar (that part of the
/// lift gives way as the sheet goes flush). Drop into `ModalSheetRoute.viewportBuilder`.
///
/// The [SheetController] you pass must outlive this viewport's subtree: dispose
/// it from your route's `dispose` (after the sheet has unmounted), not when the
/// route's future completes at pop, while the sheet is still on screen exiting.
class BubblesPagedSheetViewport extends StatelessWidget {
  const BubblesPagedSheetViewport({required this.controller, required this.child, super.key});

  final SheetController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => BubblesViewport(controller: controller, child: child);
}

/// Sheet decoration for paged sheets. Top corners hold the theme's top radius;
/// bottom corners lerp from `max(deviceCornerRadius - inset, topRadius)`
/// (floating; on a square or unknown display the bottom mirrors the top) to
/// `deviceCornerRadius` (flush) as the sheet approaches the large detent — and
/// snap to 0 once fully flush, since the device's own screen corner curve takes
/// over the clipping at that point.
class BubblesPagedSheetSurface extends StatelessWidget {
  const BubblesPagedSheetSurface({required this.controller, required this.child, super.key});

  final SheetController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => BubblesSurface(
    controller: controller,
    dark: _BubblesPagedScope.darkOf(context),
    // Only zero the radius once the sheet is actually flush with the viewport
    // top — not when a content-fit sheet sits at its single snap (where offset
    // == maxOffset trivially), and not when the keyboard merely lifts it
    // (BubblesFlush absorbs that inset, so the flush value stays at 0).
    squareWhenFlush: true,
    child: child,
  );
}
