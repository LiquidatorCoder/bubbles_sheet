import 'dart:ui';

import 'package:bubbles_sheet/src/bubbles_sheet_actions.dart';
import 'package:bubbles_sheet/src/bubbles_sheet_theme.dart';
import 'package:bubbles_sheet/src/device_corner_radius.dart';
import 'package:bubbles_sheet/src/flush_offset.dart';
import 'package:bubbles_sheet/src/scroll_overdrag_settle.dart';
import 'package:bubbles_sheet/src/sheet_physics.dart';
import 'package:bubbles_sheet/src/sheet_route.dart';
import 'package:bubbles_sheet/src/sheet_surface.dart';
import 'package:flutter/foundation.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

/// iOS-26-style modal sheet detent.
///
/// - [fit]: content-sized snap. The sheet sizes to its content. Visually inset
///   from the screen edges so it floats above the dimmed background — unless
///   the content is so tall that the sheet effectively fills the screen, in
///   which case the chrome flushes to the device edges automatically.
/// - [medium]: fixed half-height snap (~55% of viewport). Useful for picker
///   sheets with long content where the user is expected to browse.
/// - [large]: full-screen snap (~95%). The sheet anchors flush to the device
///   edges; bottom corners adopt the device's screen corner radius so the
///   curve continues smoothly into the bezel.
sealed class BubblesSheetDetent {
  const BubblesSheetDetent();

  static const BubblesSheetDetent fit = _FitDetent();
  static const BubblesSheetDetent medium = _MediumDetent();
  static const BubblesSheetDetent large = _LargeDetent();
}

class _FitDetent extends BubblesSheetDetent {
  const _FitDetent();
}

class _MediumDetent extends BubblesSheetDetent {
  const _MediumDetent();
}

class _LargeDetent extends BubblesSheetDetent {
  const _LargeDetent();
}

const SheetOffset _kMediumOffset = SheetOffset.proportionalToViewport(kBubblesMediumFraction);

/// The fit detent, resolved from the sheet's live content height on every
/// layout — `contentSize.height + contentBaseline`.
///
/// It must stay live rather than being measured once at present time: a sheet
/// body can grow while the sheet is open. A one-shot measurement pins the sheet
/// at its old height and the new content spills past the bottom of the screen,
/// unreachable.
///
/// Reading `contentSize` is safe at any detent: `SheetSize.stretch` stretches
/// the sheet's own render box, not its content, so `contentSize` stays the
/// natural content height even while the sheet is parked at large.
const SheetOffset _kFitOffset = SheetOffset(1);

class _TopInsetAwareViewportOffset implements SheetOffset {
  const _TopInsetAwareViewportOffset();

  @override
  double resolve(ViewportLayout metrics) {
    final viewportHeight = metrics.viewportSize.height;
    if (viewportHeight <= 0) return 0;
    final factor = (viewportHeight - metrics.viewportPadding.top) / viewportHeight;
    return viewportHeight * factor.clamp(0.0, 1.0);
  }
}

const List<BubblesSheetDetent> _kDefaultDetents = [BubblesSheetDetent.fit, BubblesSheetDetent.large];
const Color _kDefaultBarrierColor = Color(0x33000000);

/// The options shared by [showBubblesSheet] and [BubblesSheetPage], and the one
/// place their checks live.
@immutable
class _SheetOptions {
  const _SheetOptions({
    required this.builder,
    required this.detents,
    required this.initialDetent,
    required this.title,
    required this.trailingAction,
    required this.showCloseButton,
    required this.showDragHandle,
    required this.barrierDismissible,
    required this.swipeDismissible,
    required this.dismissKeyboardOnDrag,
    required this.barrierColor,
    required this.primaryCta,
    required this.primaryCtaBuilder,
    required this.primaryCtaListenable,
    required this.footer,
    required this.dark,
  });

  final WidgetBuilder builder;
  final List<BubblesSheetDetent> detents;
  final BubblesSheetDetent? initialDetent;
  final String? title;
  final BubblesSheetAction? trailingAction;
  final bool showCloseButton;
  final bool showDragHandle;
  final bool barrierDismissible;
  final bool swipeDismissible;
  final bool dismissKeyboardOnDrag;
  final Color barrierColor;
  final BubblesSheetCta? primaryCta;
  final BubblesSheetCtaBuilder? primaryCtaBuilder;
  final Listenable? primaryCtaListenable;
  final Widget? footer;
  final bool dark;

  void debugAssertValid() {
    assert(detents.isNotEmpty, 'detents must contain at least one entry');
    assert(
      (primaryCta == null && primaryCtaBuilder == null) || footer == null,
      'Use either a primary CTA or footer, not both.',
    );
    assert(
      primaryCta == null || primaryCtaBuilder == null,
      'Use either primaryCta or primaryCtaBuilder, not both.',
    );
    assert(
      primaryCtaListenable == null || primaryCtaBuilder != null,
      'primaryCtaListenable requires primaryCtaBuilder.',
    );
  }
}

/// Push a modal sheet with the Bubbles chrome.
///
/// Built on `ModalSheetRoute` with iOS-style rubber-banding, velocity-seeded
/// settling and the iOS-style
/// scroll-to-drag handoff (`SheetScrollHandlingBehavior.onlyFromTop`). The
/// parent route stays put — this doesn't recede the underlying screen.
///
/// All sheets default to two detents — [BubblesSheetDetent.fit] (initial,
/// content-sized) and [BubblesSheetDetent.large] (drag up to ~95% of screen).
/// Pass [BubblesSheetDetent.medium] in [detents] to add a half-screen stop.
///
/// - [trailingAction] renders a text action, or an icon button when it has an
///   icon, in the header's trailing slot, opposite the close button.
/// - [showCloseButton] toggles the top-leading close glyph (default on). Pass
///   `false` on sheets that rely on drag-to-dismiss only.
/// - [showDragHandle] toggles the centered grab handle.
/// - [primaryCtaBuilder] configures a sticky primary action at the bottom.
///   Pair it with [primaryCtaListenable] when the CTA depends on state the body
///   owns, so the CTA rebuilds without rebuilding the route.
/// - [footer] renders below the body, sticky to the bottom of the sheet.
/// - [dismissKeyboardOnDrag] dismisses focus before the sheet starts moving
///   when the user drags down — matches iOS keyboard behavior.
/// - [dark] swaps the sheet chrome (surface, title, drag handle, close button)
///   to `BubblesSheetThemeData.dark`. It is an explicit choice, not a read of
///   the ambient brightness. Body content is responsible for its own colours.
Future<T?> showBubblesSheet<T extends Object?>(
  BuildContext context, {
  required WidgetBuilder builder,
  List<BubblesSheetDetent> detents = _kDefaultDetents,
  BubblesSheetDetent? initialDetent,
  String? title,
  BubblesSheetAction? trailingAction,
  bool showCloseButton = true,
  bool showDragHandle = true,
  bool barrierDismissible = true,
  bool swipeDismissible = true,
  bool dismissKeyboardOnDrag = false,
  Color barrierColor = _kDefaultBarrierColor,
  BubblesSheetCta? primaryCta,
  BubblesSheetCtaBuilder? primaryCtaBuilder,
  Listenable? primaryCtaListenable,
  Widget? footer,
  bool useRootNavigator = true,
  bool dark = false,
}) {
  final options = _SheetOptions(
    builder: builder,
    detents: detents,
    initialDetent: initialDetent,
    title: title,
    trailingAction: trailingAction,
    showCloseButton: showCloseButton,
    showDragHandle: showDragHandle,
    barrierDismissible: barrierDismissible,
    swipeDismissible: swipeDismissible,
    dismissKeyboardOnDrag: dismissKeyboardOnDrag,
    barrierColor: barrierColor,
    primaryCta: primaryCta,
    primaryCtaBuilder: primaryCtaBuilder,
    primaryCtaListenable: primaryCtaListenable,
    footer: footer,
    dark: dark,
  )..debugAssertValid();
  BubblesSheetThemeData.of(context).haptics.onPresent?.call();
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  return navigator.push<T>(_buildSheetRoute<T>(options));
}

/// A [Page] that shows the same sheet as [showBubblesSheet], for a
/// `Navigator(pages: ...)` or a `go_router` `pageBuilder`.
///
/// It takes the options [showBubblesSheet] takes, minus `useRootNavigator`
/// (the navigator that owns the page decides), and builds the route through the
/// same builder, with the same defaults and option checks. A page that matches
/// the open one (same key, or both unkeyed) updates the sheet in place: the
/// title, CTA, trailing action, footer, `dark`, barrier and swipe flags and the
/// [builder] all follow the latest page without the route being replaced.
/// [detents], [initialDetent] and [dismissKeyboardOnDrag] are fixed for the
/// route's life; give the page a new key to change them.
///
/// [canPop] and [onPopInvoked] behave as on any [Page]. The close button
/// dismisses through `maybePop`, so `canPop: false` blocks it along with the
/// swipe and the barrier.
///
/// The present haptic fires when the route is pushed, not for a page that is
/// in the initial, restored or buried part of the stack.
///
/// Dismissing the sheet (close button, barrier, swipe) pops the route, and the
/// navigator reports it through `onDidRemovePage`; remove the page there.
class BubblesSheetPage<T> extends Page<T> {
  const BubblesSheetPage({
    required this.builder,
    this.detents = _kDefaultDetents,
    this.initialDetent,
    this.title,
    this.trailingAction,
    this.showCloseButton = true,
    this.showDragHandle = true,
    this.barrierDismissible = true,
    this.swipeDismissible = true,
    this.dismissKeyboardOnDrag = false,
    this.barrierColor = _kDefaultBarrierColor,
    this.primaryCta,
    this.primaryCtaBuilder,
    this.primaryCtaListenable,
    this.footer,
    this.dark = false,
    super.key,
    super.name,
    super.arguments,
    super.restorationId,
    super.canPop,
    super.onPopInvoked,
  });

  final WidgetBuilder builder;
  final List<BubblesSheetDetent> detents;
  final BubblesSheetDetent? initialDetent;
  final String? title;
  final BubblesSheetAction? trailingAction;
  final bool showCloseButton;
  final bool showDragHandle;
  final bool barrierDismissible;
  final bool swipeDismissible;
  final bool dismissKeyboardOnDrag;
  final Color barrierColor;
  final BubblesSheetCta? primaryCta;
  final BubblesSheetCtaBuilder? primaryCtaBuilder;
  final Listenable? primaryCtaListenable;
  final Widget? footer;
  final bool dark;

  _SheetOptions get _options => _SheetOptions(
    builder: builder,
    detents: detents,
    initialDetent: initialDetent,
    title: title,
    trailingAction: trailingAction,
    showCloseButton: showCloseButton,
    showDragHandle: showDragHandle,
    barrierDismissible: barrierDismissible,
    swipeDismissible: swipeDismissible,
    dismissKeyboardOnDrag: dismissKeyboardOnDrag,
    barrierColor: barrierColor,
    primaryCta: primaryCta,
    primaryCtaBuilder: primaryCtaBuilder,
    primaryCtaListenable: primaryCtaListenable,
    footer: footer,
    dark: dark,
  );

  @override
  Route<T> createRoute(BuildContext context) {
    // No theme read and no haptic here: createRoute also runs for initial and
    // restored pages, and the haptic belongs to didPush.
    final options = _options..debugAssertValid();
    return _buildSheetRoute<T>(options, page: this);
  }
}

/// The page-backed route: reads the barrier and swipe flags from the latest
/// page, as smooth_sheets' own page route does, so a matching page update
/// reaches an open sheet.
class _BubblesSheetPageRoute<T> extends BubblesSheetRoute<T> {
  _BubblesSheetPageRoute({
    required BubblesSheetPage<T> page,
    required super.controller,
    required super.builder,
    required super.viewportBuilder,
  }) : super(
         settings: page,
         barrierColor: page.barrierColor,
         barrierDismissible: page.barrierDismissible,
         swipeDismissible: page.swipeDismissible,
       );

  BubblesSheetPage<T> get _page => settings as BubblesSheetPage<T>;

  _SheetOptions get _options => _page._options;

  @override
  Color get barrierColor => _page.barrierColor;

  @override
  bool get barrierDismissible => _page.barrierDismissible;

  @override
  bool get swipeDismissible => _page.swipeDismissible;

  // Navigator._updateSettings calls this when a matching page arrives.
  @override
  void changedInternalState() {
    _options.debugAssertValid();
    super.changedInternalState();
  }

  // didPush, not didAdd: only a page the navigator actually pushes is a
  // presentation; initial, restored and buried pages arrive through didAdd.
  @override
  TickerFuture didPush() {
    _firePresentHaptic(navigator!.context);
    return super.didPush();
  }
}

void _firePresentHaptic(BuildContext navigatorContext) {
  // Not BubblesSheetThemeData.of / Theme.of: those register a dependency, which
  // would make the Navigator rebuild its pages on every theme change for good.
  // Theme's inherited widget is private, so look up the Theme widget itself.
  final theme =
      navigatorContext.findAncestorWidgetOfExactType<Theme>()?.data.extension<BubblesSheetThemeData>() ??
      const BubblesSheetThemeData();
  theme.haptics.onPresent?.call();
}

BubblesSheetRoute<T> _buildSheetRoute<T extends Object?>(_SheetOptions options, {BubblesSheetPage<T>? page}) {
  // Fixed for the route's life: see BubblesSheetPage's docs for why.
  final detents = options.detents;
  final initial = options.initialDetent ?? detents.first;
  final hasLarge = detents.contains(BubblesSheetDetent.large);
  final hasFit = detents.contains(BubblesSheetDetent.fit);
  final fitOnly = hasFit && detents.length == 1;
  final dismissKeyboardOnDrag = options.dismissKeyboardOnDrag;
  final controller = SheetController();
  late final BubblesSheetRoute<T> route;

  Widget builder(BuildContext ctx) {
    // A page route reads the latest page on every build; the modal route has
    // only its creation options.
    final live = page == null ? options : (route as _BubblesSheetPageRoute<T>)._options;
    final sheet = _BubblesSheet(
      controller: controller,
      detents: detents,
      initialDetent: initial,
      hasLarge: hasLarge,
      hasFit: hasFit,
      fitOnly: fitOnly,
      title: live.title,
      trailingAction: live.trailingAction,
      showCloseButton: live.showCloseButton,
      showDragHandle: live.showDragHandle,
      swipeDismissible: live.swipeDismissible,
      primaryCta: live.primaryCta,
      primaryCtaBuilder: live.primaryCtaBuilder,
      primaryCtaListenable: live.primaryCtaListenable,
      footer: live.footer,
      dark: live.dark,
      body: Builder(builder: live.builder),
    );
    // Wrapped on the snapshot flag, never the live one: a tree-shape change
    // would remount the sheet.
    if (!dismissKeyboardOnDrag) return sheet;
    return SheetKeyboardDismissible(
      dismissBehavior: const SheetKeyboardDismissBehavior.onDragDown(isContentScrollAware: true),
      child: sheet,
    );
  }

  Widget viewportBuilder(BuildContext ctx, Widget child) =>
      _BubblesSheetViewport(controller: controller, hasFit: hasFit, child: child);

  if (page == null) {
    return route = BubblesSheetRoute<T>(
      // The route owns the controller and disposes it in `Route.dispose`; see
      // [BubblesSheetRoute] for why that, and not the route's future, is the
      // moment it is safe to.
      controller: controller,
      // Stronger barrier than the Cupertino route default since there's no
      // parent-recede effect to do the visual layering.
      barrierColor: options.barrierColor,
      barrierDismissible: options.barrierDismissible,
      swipeDismissible: options.swipeDismissible,
      viewportBuilder: viewportBuilder,
      builder: builder,
    );
  }
  return route = _BubblesSheetPageRoute<T>(
    page: page,
    controller: controller,
    viewportBuilder: viewportBuilder,
    builder: builder,
  );
}

/// The modal route's viewport chrome: floats the sheet on its inset, lerps to
/// flush as it nears the large detent, and lifts the whole sheet above the
/// software keyboard and, on Android, the navigation bar (that part of the lift
/// gives way as the sheet goes flush).
///
/// A sheet with a `fit` detent ([hasFit]) takes its height from its content, so
/// its content keeps one width: the viewport spans the screen, the surface cuts
/// the side inset from what it paints, and the content is laid out at the
/// floating width throughout. If the width followed the inset, every frame of a
/// height animation in the content would lay it out at a new width, and
/// `AnimatedSize` restarts whenever its child's size changes.
///
/// The [BubblesFlush] is created ONCE in `initState` — never
/// inside the build closure. The viewport rebuilds whenever the keyboard inset
/// changes, and the flush has to remember past layouts across rebuilds.
class _BubblesSheetViewport extends StatefulWidget {
  const _BubblesSheetViewport({required this.controller, required this.hasFit, required this.child});

  final SheetController controller;
  final bool hasFit;
  final Widget child;

  @override
  State<_BubblesSheetViewport> createState() => _BubblesSheetViewportState();
}

class _BubblesSheetViewportState extends State<_BubblesSheetViewport> {
  late final BubblesFlush _flush;
  Object? _geometry;
  Object? _insets;

  @override
  void initState() {
    super.initState();
    _flush = BubblesFlush(widget.controller);
  }

  @override
  void dispose() {
    _flush.dispose();
    super.dispose();
  }

  /// The flush is otherwise only re-evaluated when the sheet's offset changes.
  /// A new [geometry] also drops the pin; [insets] move on their own, as when
  /// the keyboard slides.
  void _syncEnvironment(Object geometry, Object insets) {
    final resized = _geometry != null && _geometry != geometry;
    final moved = _insets != null && _insets != insets;
    if (moved) _flush.insetsChanged();
    if (resized || moved) _flush.scheduleSync(resetPin: resized);
    _geometry = geometry;
    _insets = insets;
  }

  @override
  Widget build(BuildContext context) {
    final metrics = BubblesSheetThemeData.of(context).metrics;
    final view = MediaQuery.viewPaddingOf(context);
    // Lift the whole floating sheet above the software keyboard (and, on Android,
    // the navigation bar) so its content (fields, CTA) stays reachable. The bar's
    // share of the lift fades out as the sheet goes flush, so a large sheet
    // reaches the screen's bottom edge; the chrome pads its content by what the
    // lift gives up. BubblesFlush absorbs the lift, so it never triggers
    // the edge-flush.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final navigationBar = bubblesNavigationBarInset(context);
    _flush.navigationBar = navigationBar;
    // Float at the configured inset everywhere; lerp to flush as the sheet
    // approaches the large detent so it kisses the device edges.
    return BubblesFlushScope(
      controller: widget.controller,
      flush: _flush,
      child: Listener(
        onPointerDown: (_) => _flush.pointerDown(),
        onPointerUp: (_) => _flush.pointerUp(),
        onPointerCancel: (_) => _flush.pointerUp(),
        child: LayoutBuilder(
          builder: (_, constraints) {
            _syncEnvironment(
              (constraints.biggest, metrics.inset, metrics.topInset),
              (view.top, keyboard, navigationBar),
            );
            return ValueListenableBuilder<double>(
              valueListenable: _flush,
              builder: (_, flush, _) {
                _flush.didApply(flush);
                final inset = lerpDouble(metrics.inset, 0, flush)!;
                final side = widget.hasFit ? 0.0 : inset;
                return Padding(
                  padding: EdgeInsets.fromLTRB(side, 0, side, inset),
                  child: SheetViewport(
                    padding: EdgeInsets.only(
                      top: view.top + metrics.topInset,
                      bottom: bubblesSheetBottomLift(keyboard: keyboard, navigationBar: navigationBar, flush: flush),
                    ),
                    child: widget.child,
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _BubblesSheet extends StatefulWidget {
  const _BubblesSheet({
    required this.controller,
    required this.detents,
    required this.initialDetent,
    required this.hasLarge,
    required this.hasFit,
    required this.fitOnly,
    required this.title,
    required this.trailingAction,
    required this.showCloseButton,
    required this.showDragHandle,
    required this.swipeDismissible,
    required this.primaryCta,
    required this.primaryCtaBuilder,
    required this.primaryCtaListenable,
    required this.footer,
    required this.dark,
    required this.body,
  });

  final SheetController controller;
  final List<BubblesSheetDetent> detents;
  final BubblesSheetDetent initialDetent;
  final bool hasLarge;
  final bool hasFit;
  final bool fitOnly;
  final String? title;
  final BubblesSheetAction? trailingAction;
  final bool showCloseButton;
  final bool showDragHandle;
  final bool swipeDismissible;
  final BubblesSheetCta? primaryCta;
  final BubblesSheetCtaBuilder? primaryCtaBuilder;
  final Listenable? primaryCtaListenable;
  final Widget? footer;
  final bool dark;
  final Widget body;

  @override
  State<_BubblesSheet> createState() => _BubblesSheetState();
}

class _BubblesSheetState extends State<_BubblesSheet> {
  @override
  void initState() {
    super.initState();
    _configure();
  }

  SheetOffset _toOffset(BubblesSheetDetent detent) {
    return switch (detent) {
      _FitDetent() => _kFitOffset,
      _MediumDetent() => _kMediumOffset,
      _LargeDetent() => const _TopInsetAwareViewportOffset(),
    };
  }

  // Everything below depends only on widget fields, so it is built once (and
  // again only if those fields change). Handing smooth_sheets a fresh snap
  // grid on every rebuild - the keyboard animation rebuilds each frame - makes
  // it recompute the sheet's boundaries for nothing.
  late SheetSnapGrid _snapGrid;
  late SheetPhysics _physics;
  late SheetScrollConfiguration _scrollConfig;
  late List<SheetOffset> _detentOffsets;

  void _configure() {
    final snaps = widget.detents.map(_toOffset).toList();
    _detentOffsets = snaps;
    _snapGrid = BubblesMomentumSnapGrid(snaps: snaps);

    // Every sheet rubber-bands at its edges and settles with the release
    // velocity. A fit-only sheet used to be clamped so it could not lift off its
    // content and expose the barrier above it; its surface is `SheetSize.stretch`,
    // so an upward drag now stretches the sheet from a fixed bottom edge instead
    // of lifting it, and there is nothing to expose.
    _physics = const BubblesSheetPhysics();

    // onlyFromTop: the iOS handoff. Inner scrollables consume drag until they
    // hit the top, then the sheet starts moving. Removes the "I scrolled up but
    // the sheet jumped down" bug.
    _scrollConfig = widget.fitOnly
        ? SheetScrollConfiguration.disabled
        : const SheetScrollConfiguration(
            scrollSyncMode: SheetScrollHandlingBehavior.onlyFromTop,
            delegateUnhandledOverscrollToChild: true,
          );
  }

  @override
  void didUpdateWidget(_BubblesSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.fitOnly != oldWidget.fitOnly || !listEquals(widget.detents, oldWidget.detents)) {
      _configure();
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = BubblesSheetThemeData.of(context).metrics.inset;
    final chrome = _BubblesSheetChrome(
      controller: widget.controller,
      detentOffsets: _detentOffsets,
      swipeDismissible: widget.swipeDismissible,
      title: widget.title,
      trailingAction: widget.trailingAction,
      showCloseButton: widget.showCloseButton,
      showDragHandle: widget.showDragHandle,
      primaryCta: widget.primaryCta,
      primaryCtaBuilder: widget.primaryCtaBuilder,
      primaryCtaListenable: widget.primaryCtaListenable,
      footer: widget.footer,
      dark: widget.dark,
      body: widget.body,
    );
    // Inside the sheet's drag area, unlike `Sheet.padding`, so a flush sheet can
    // be dragged from the very edge of the screen.
    final content = widget.hasFit
        ? Padding(
            padding: EdgeInsets.symmetric(horizontal: inset),
            child: chrome,
          )
        : chrome;
    return Sheet(
      controller: widget.controller,
      initialOffset: _toOffset(widget.initialDetent),
      snapGrid: _snapGrid,
      physics: _physics,
      scrollConfiguration: _scrollConfig,
      dragConfiguration: const SheetDragConfiguration(),
      decoration: SheetDecorationBuilder(
        size: SheetSize.stretch,
        builder: (ctx, child) => _BubblesSheetSurface(
          controller: widget.controller,
          hasLarge: widget.hasLarge,
          hasFit: widget.hasFit,
          dark: widget.dark,
          child: child,
        ),
      ),
      child: widget.fitOnly
          ? content
          : BubblesScrollOverdragSettle(
              controller: widget.controller,
              child: content,
            ),
    );
  }
}

/// Renders the sheet background, shadow, and concentric corners. Bottom radius
/// lerps from `max(deviceCornerRadius - inset, topRadius)` (floating; on a
/// square or unknown display the bottom mirrors the top) to
/// `deviceCornerRadius` (flush) as the sheet approaches the large detent — then
/// snaps to 0 once the sheet is parked at the large (flush) detent, since the
/// device's own screen corner curve takes over the clipping at that point.
/// The snap is gated on [hasLarge]: a fit-only (or medium-only) sheet is parked
/// at its max detent from the moment it opens yet still floats above the device
/// edge, so it must keep its rounded floating corners rather than squaring off.
class _BubblesSheetSurface extends StatefulWidget {
  const _BubblesSheetSurface({
    required this.controller,
    required this.hasLarge,
    required this.hasFit,
    required this.dark,
    required this.child,
  });

  final SheetController controller;
  final bool hasLarge;
  final bool hasFit;
  final bool dark;
  final Widget child;

  @override
  State<_BubblesSheetSurface> createState() => _BubblesSheetSurfaceState();
}

class _BubblesSheetSurfaceState extends State<_BubblesSheetSurface> {
  late final Animation<double> _flushAnim;
  // Built once, never per build: SheetDecorationBuilder
  // rebuilds this surface on every layout tick, and every new painter re-subscribes
  // to its repaint listenable (see BubblesSurfaceRepaint).
  BubblesSurfaceRepaint? _repaint;

  @override
  void initState() {
    super.initState();
    // BubblesDeviceCornerRadius resolves over a platform channel, so a sheet
    // opened before that lands would paint square corners and never revisit
    // them. The radius is an input to the geometry, not something read at paint
    // time, so its arrival rebuilds this surface once.
    BubblesDeviceCornerRadius.listenable.addListener(_onDeviceRadius);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_repaint != null) return;
    _flushAnim = Animation.fromValueListenable(BubblesFlushScope.maybeOf(context, widget.controller)!);
    _repaint = BubblesSurfaceRepaint([_flushAnim, widget.controller]);
  }

  @override
  void dispose() {
    BubblesDeviceCornerRadius.listenable.removeListener(_onDeviceRadius);
    _repaint?.dispose();
    super.dispose();
  }

  void _onDeviceRadius() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final theme = BubblesSheetThemeData.of(context);
    final palette = theme.paletteFor(dark: widget.dark);
    return BubblesSheetSurfaceBox(
      geometry: BubblesSurfaceGeometry(
        controller: widget.controller,
        flushAnim: _flushAnim,
        topRadius: theme.metrics.topRadius,
        deviceRadius: theme.metrics.resolveDeviceCornerRadius(context),
        inset: theme.metrics.inset,
        // Only square the bottom corners once the sheet is flush against the
        // device edge — i.e. parked at the large detent. A fit-only sheet is
        // "at max" while still floating, so it keeps its rounded corners.
        squareWhenParkedAtMax: widget.hasLarge,
        spansViewport: widget.hasFit,
      ),
      repaint: _repaint!,
      color: palette.surface,
      shadows: palette.surfaceShadow,
      child: widget.child,
    );
  }
}

class _BubblesSheetChrome extends StatelessWidget {
  const _BubblesSheetChrome({
    required this.controller,
    required this.detentOffsets,
    required this.swipeDismissible,
    required this.title,
    required this.trailingAction,
    required this.showCloseButton,
    required this.showDragHandle,
    required this.primaryCta,
    required this.primaryCtaBuilder,
    required this.primaryCtaListenable,
    required this.footer,
    required this.dark,
    required this.body,
  });

  final SheetController controller;
  final List<SheetOffset> detentOffsets;
  final bool swipeDismissible;
  final String? title;
  final BubblesSheetAction? trailingAction;
  final bool showCloseButton;
  final bool showDragHandle;
  final BubblesSheetCta? primaryCta;
  final BubblesSheetCtaBuilder? primaryCtaBuilder;
  final Listenable? primaryCtaListenable;
  final Widget? footer;
  final bool dark;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final ctaListenable = primaryCtaListenable;
    final cta = primaryCtaBuilder?.call(context) ?? primaryCta;
    final hasCta = cta != null || ctaListenable != null;

    final bottomBar = (hasCta || footer != null)
        ? _BottomChrome(
            cta: cta,
            ctaListenable: ctaListenable,
            ctaBuilder: primaryCtaBuilder,
            footer: footer,
            dark: dark,
          )
        : null;

    return _NavigationBarClearance(
      child: SheetContentScaffold(
        backgroundColor: Colors.transparent,
        // The whole sheet is already lifted above the keyboard by the viewport's
        // bottom padding, so the bar rides up with the body. Left to react to
        // viewInsets itself it would be hidden twice over, behind the keyboard.
        bottomBarVisibility: const BottomBarVisibility.always(ignoreBottomInset: true),
        topBar: _Header(
          controller: controller,
          detentOffsets: detentOffsets,
          swipeDismissible: swipeDismissible,
          title: title,
          trailingAction: trailingAction,
          showDragHandle: showDragHandle,
          showCloseButton: showCloseButton,
          dark: dark,
          theme: BubblesSheetThemeData.of(context),
        ),
        bottomBar: bottomBar,
        body: Material(type: MaterialType.transparency, child: body),
      ),
    );
  }
}

/// Pads the sheet's content by the part of the Android navigation bar the sheet
/// now covers. The viewport lift gives way to the edge-flush, and read from
/// inside the sheet `viewPadding.bottom` is exactly what the lift no longer
/// clears, so body, CTA and footer stay above the bar at every flush value.
///
/// Always in the tree (a zero padding on iOS) so the scaffold's element, and the
/// field state under it, is never remounted; a separate widget so only this
/// `Padding` rebuilds while the lift changes.
class _NavigationBarClearance extends StatelessWidget {
  const _NavigationBarClearance({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: bubblesNavigationBarInset(context)),
    child: child,
  );
}

class _BottomChrome extends StatelessWidget {
  const _BottomChrome({
    required this.cta,
    required this.ctaListenable,
    required this.ctaBuilder,
    required this.footer,
    required this.dark,
  });

  final BubblesSheetCta? cta;
  final Listenable? ctaListenable;
  final BubblesSheetCtaBuilder? ctaBuilder;
  final Widget? footer;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final theme = BubblesSheetThemeData.of(context);
    final metrics = theme.metrics;
    final appTheme = Theme.of(context);
    // The sheet is painted from the sheet palette, not the app's ColorScheme,
    // so a bar reading `onSurface` (the default CTA's disabled pill and label,
    // a custom ctaBuilder or footer) would contrast with the app rather than
    // the sheet: black-on-charcoal for `dark: true` in a light app, near-white
    // on cream for a light sheet in a dark app. Re-anchor `onSurface` and the
    // brightness to the sheet's palette; `primary`/`onPrimary` stay the app's.
    final barTheme = appTheme.copyWith(
      colorScheme: appTheme.colorScheme.copyWith(
        brightness: dark ? Brightness.dark : Brightness.light,
        onSurface: theme.paletteFor(dark: dark).title,
      ),
    );
    return Theme(
      data: barTheme,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (cta != null || ctaListenable != null)
              _PrimaryCtaSlot(
                cta: cta ?? const BubblesSheetCta(title: '', onTap: null),
                listenable: ctaListenable,
                builder: ctaBuilder,
              ),
            if (footer != null) Padding(padding: metrics.footerPadding, child: footer),
          ],
        ),
      ),
    );
  }
}

class _PrimaryCtaSlot extends StatelessWidget {
  const _PrimaryCtaSlot({required this.cta, required this.listenable, required this.builder});

  final BubblesSheetCta cta;
  final Listenable? listenable;
  final BubblesSheetCtaBuilder? builder;

  @override
  Widget build(BuildContext context) {
    final theme = BubblesSheetThemeData.of(context);
    return Padding(
      padding: theme.metrics.ctaPadding,
      child: listenable == null
          ? theme.ctaBuilder(context, cta)
          : AnimatedBuilder(
              animation: listenable!,
              builder: (context, _) {
                final current = builder?.call(context);
                return current == null ? const SizedBox.shrink() : theme.ctaBuilder(context, current);
              },
            ),
    );
  }
}

class _Header extends StatelessWidget implements PreferredSizeWidget {
  const _Header({
    required this.controller,
    required this.detentOffsets,
    required this.swipeDismissible,
    required this.title,
    required this.trailingAction,
    required this.showDragHandle,
    required this.showCloseButton,
    required this.dark,
    required this.theme,
  });

  final SheetController controller;
  final List<SheetOffset> detentOffsets;
  final bool swipeDismissible;
  final String? title;
  final BubblesSheetAction? trailingAction;
  final bool showDragHandle;
  final bool showCloseButton;
  final bool dark;
  final BubblesSheetThemeData theme;

  @override
  Size get preferredSize {
    final metrics = theme.metrics;
    final hasHeaderRow = title != null || showCloseButton || trailingAction != null;
    if (!showDragHandle && !hasHeaderRow) return const Size.fromHeight(16);
    // The handle strip is drawn (or reserved) whenever any chrome shows, so the
    // full formula applies unless the row itself is absent.
    return Size.fromHeight(hasHeaderRow ? metrics.headerHeight : metrics.dragHandleSize.height + 10);
  }

  @override
  Widget build(BuildContext context) {
    final metrics = theme.metrics;
    final palette = theme.paletteFor(dark: dark);
    final hasTitle = title != null;
    final action = trailingAction;
    final hasHeaderRow = hasTitle || showCloseButton || action != null;
    final showAnything = showDragHandle || hasHeaderRow;
    if (!showAnything) return const SizedBox(height: 16);
    final slotWidth = metrics.headerSlotWidth;

    return Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: showDragHandle
                ? _DragHandle(
                    size: metrics.dragHandleSize,
                    color: palette.dragHandle,
                    controller: controller,
                    detentOffsets: detentOffsets,
                    onDismiss: swipeDismissible ? () => _onClose(context) : null,
                  )
                : SizedBox.fromSize(size: metrics.dragHandleSize),
          ),
          if (hasHeaderRow)
            Padding(
              padding: metrics.headerPadding,
              child: SizedBox(
                height: metrics.headerRowHeight,
                // NavigationToolbar rather than a three-slot Row: it keeps the
                // title centered on the row itself, so a wide trailing label
                // never drags the title off-center against the close slot.
                child: NavigationToolbar(
                  middleSpacing: 8,
                  leading: SizedBox(
                    width: slotWidth,
                    child: showCloseButton
                        ? theme.closeBuilder(
                            context,
                            BubblesSheetClose(
                              icon: theme.closeIcon,
                              onPressed: () => _onClose(context),
                              palette: palette,
                              size: metrics.closeButtonSize,
                            ),
                          )
                        : null,
                  ),
                  middle: hasTitle
                      ? Text(
                          title!,
                          textAlign: TextAlign.center,
                          style: theme.titleStyle.copyWith(color: palette.title),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        )
                      : null,
                  trailing: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: slotWidth),
                    child: action == null
                        ? const SizedBox.shrink()
                        : action.icon != null
                        ? SizedBox(
                            width: slotWidth,
                            height: metrics.headerRowHeight,
                            child: theme.actionIconBuilder(
                              context,
                              BubblesSheetActionIcon(
                                icon: action.icon!,
                                label: action.label,
                                onPressed: action.enabled ? action.onTap : null,
                                palette: palette,
                                size: metrics.closeButtonSize,
                              ),
                            ),
                          )
                        : _TrailingAction(
                            action: action,
                            palette: palette,
                            style: theme.actionStyle,
                            height: metrics.headerRowHeight,
                          ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _onClose(BuildContext context) {
    theme.haptics.onDismiss?.call();
    Navigator.of(context).maybePop();
  }
}

/// The sheet's grabber, as assistive tech sees it.
///
/// A sighted user drags the pill between detents; a screen-reader user gets the
/// same through the adjustable actions (iOS's own grabber behaves this way):
/// increase animates to the next larger detent, decrease to the next smaller.
/// An action is only offered when there is somewhere to go, so a sheet at its
/// largest detent never announces "increase". Dismiss is offered only when a
/// swipe would actually dismiss the sheet - a locked sheet must not claim it.
class _DragHandle extends StatelessWidget {
  const _DragHandle({
    required this.size,
    required this.color,
    required this.controller,
    required this.detentOffsets,
    required this.onDismiss,
  });

  final Size size;
  final Color color;
  final SheetController controller;
  final List<SheetOffset> detentOffsets;
  final VoidCallback? onDismiss;

  // Same feel as the sheet's own snap: a short ease-out, no overshoot.
  static const Duration _stepDuration = Duration(milliseconds: 300);
  static const Curve _stepCurve = Curves.easeOutCubic;

  /// The detent offsets strictly above and below the sheet's current position,
  /// resolved against the live metrics (fit tracks the content height), as
  /// (nearest larger, nearest smaller). Either is null at the ends.
  (SheetOffset?, SheetOffset?) _neighbours() {
    final metrics = controller.metrics;
    if (metrics == null) return (null, null);
    final stops = [for (final o in detentOffsets) (o, o.resolve(metrics))]..sort((a, b) => a.$2.compareTo(b.$2));
    SheetOffset? larger;
    SheetOffset? smaller;
    for (final (offset, px) in stops) {
      if (px > metrics.offset + 0.5) {
        larger ??= offset;
      } else if (px < metrics.offset - 0.5) {
        smaller = offset;
      }
    }
    return (larger, smaller);
  }

  void _step(SheetOffset? to) {
    if (to == null) return;
    controller.animateTo(to, duration: _stepDuration, curve: _stepCurve);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final (larger, smaller) = _neighbours();
        final canResize = larger != null || smaller != null;
        return Semantics(
          label: 'Sheet grabber',
          hint: canResize ? 'Swipe up or down to change the sheet height' : null,
          button: true,
          container: true,
          onIncrease: larger == null ? null : () => _step(larger),
          onDecrease: smaller == null ? null : () => _step(smaller),
          onDismiss: onDismiss,
          child: Container(
            width: size.width,
            height: size.height,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size.height / 2)),
          ),
        );
      },
    );
  }
}

class _TrailingAction extends StatelessWidget {
  const _TrailingAction({
    required this.action,
    required this.palette,
    required this.style,
    required this.height,
  });

  final BubblesSheetAction action;
  final BubblesSheetPalette palette;
  final TextStyle style;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = action.enabled && action.onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: action.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? action.onTap : null,
        // Align with a widthFactor, not a Container with an alignment: under
        // NavigationToolbar's loose constraints an aligned Container expands to
        // the full toolbar width, which pushes the centered title off the row.
        child: SizedBox(
          height: height,
          child: Align(
            alignment: Alignment.centerRight,
            widthFactor: 1,
            child: Padding(
              padding: const EdgeInsets.only(left: 8, right: 4),
              child: Text(
                action.label,
                style: style.copyWith(color: enabled ? palette.action : palette.disabledAction),
                maxLines: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
