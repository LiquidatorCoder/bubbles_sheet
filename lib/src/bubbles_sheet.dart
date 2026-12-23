import 'dart:math' as math;

import 'package:bubbles_sheet/src/bubbles_sheet_actions.dart';
import 'package:bubbles_sheet/src/bubbles_sheet_theme.dart';
import 'package:bubbles_sheet/src/flush_offset.dart';
import 'package:bubbles_sheet/src/pinned_bottom_bar.dart';
import 'package:bubbles_sheet/src/pressable.dart';
import 'package:bubbles_sheet/src/scroll_overdrag_settle.dart';
import 'package:bubbles_sheet/src/sheet_accessibility.dart';
import 'package:bubbles_sheet/src/sheet_physics.dart';
import 'package:bubbles_sheet/src/sheet_route.dart';
import 'package:bubbles_sheet/src/sheet_viewport.dart';
import 'package:flutter/foundation.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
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
/// - [routeSettings] names the sheet's route for observers and analytics.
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
  RouteSettings? routeSettings,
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
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  return navigator.push<T>(_buildSheetRoute<T>(options, themes: themes, settings: routeSettings));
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

BubblesSheetRoute<T> _buildSheetRoute<T extends Object?>(
  _SheetOptions options, {
  BubblesSheetPage<T>? page,
  CapturedThemes? themes,
  RouteSettings? settings,
}) {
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
      BubblesViewport(controller: controller, cutsInset: hasFit, child: child);

  if (page == null) {
    return route = BubblesSheetRoute<T>(
      // The route owns the controller and disposes it in `Route.dispose`; see
      // [BubblesSheetRoute] for why that, and not the route's future, is the
      // moment it is safe to.
      controller: controller,
      settings: settings,
      themes: themes,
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
          titled: widget.title != null,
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

class _BubblesSheetSurface extends StatelessWidget {
  const _BubblesSheetSurface({
    required this.controller,
    required this.hasLarge,
    required this.hasFit,
    required this.dark,
    required this.titled,
    required this.child,
  });

  final SheetController controller;
  final bool hasLarge;
  final bool hasFit;
  final bool dark;
  final bool titled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BubblesSurface(
      controller: controller,
      dark: dark,
      // Only square the bottom corners once the sheet is flush against the
      // device edge — i.e. parked at the large detent. A fit-only sheet is
      // "at max" while still floating, so it keeps its rounded corners.
      squareWhenParkedAtMax: hasLarge,
      cutsInset: hasFit,
      // With a title the header names the route; without one this does, the way
      // Material's BottomSheet does. Here rather than around the content: a
      // screen reader only finds the pinned bar inside nodes that span it. And
      // inside the surface, whose clip keeps the node off the side margins.
      child: Semantics(
        namesRoute: !titled,
        label: titled ? null : _routeLabel(context),
        explicitChildNodes: !titled,
        child: child,
      ),
    );
  }

  String _routeLabel(BuildContext context) => switch (Theme.of(context).platform) {
    TargetPlatform.iOS || TargetPlatform.macOS => '',
    _ => bubblesLocalizations(context)?.dialogLabel ?? 'Dialog',
  };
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
    // With a listenable, the CTA slot is the one that calls the builder.
    final cta = ctaListenable != null ? null : primaryCtaBuilder?.call(context) ?? primaryCta;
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

    final theme = BubblesSheetThemeData.of(context);
    final header = _Header(
      controller: controller,
      detentOffsets: detentOffsets,
      title: title,
      trailingAction: trailingAction,
      showDragHandle: showDragHandle,
      showCloseButton: showCloseButton,
      dark: dark,
      theme: theme,
    );
    // Without a header row the grabber's node reaches over the body.
    final bodyBelowGrabber = showDragHandle && !header.hasRow;

    return _NavigationBarClearance(
      child: Stack(
        fit: StackFit.passthrough,
        alignment: Alignment.topCenter,
        // At large a very short content is shorter than the grabber's node.
        clipBehavior: Clip.none,
        children: [
          // Behind the scaffold: a screen reader's touch goes to the topmost
          // node, so the buttons and the body keep theirs. The title has no node
          // to keep: it names the sheet's own, which is found all around.
          if (showDragHandle)
            Positioned(
              top: 0,
              child: _DragHandle.semantics(
                size: theme.metrics.dragHandleSize,
                labels: theme.labels,
                controller: controller,
                detentOffsets: detentOffsets,
                onDismiss: swipeDismissible ? () => _closeSheet(context, theme) : null,
              ),
            ),
          SheetContentScaffold(
            backgroundColor: Colors.transparent,
            // The whole sheet is already lifted above the keyboard by the viewport's
            // bottom padding, so the bar rides up with the body. Left to react to
            // viewInsets itself it would be hidden twice over, behind the keyboard.
            bottomBarVisibility: const BottomBarVisibility.always(ignoreBottomInset: true),
            topBar: header,
            bottomBar: bottomBar == null ? null : BubblesPinnedBar(controller: controller, child: bottomBar),
            // The scaffold repaints as its bars track the offset; the body need not.
            body: RepaintBoundary(
              // Always in the tree, so the body's state survives a header change.
              child: Semantics(
                container: bodyBelowGrabber,
                explicitChildNodes: bodyBelowGrabber,
                sortKey: bodyBelowGrabber ? _kAfterGrabber : null,
                child: Material(type: MaterialType.transparency, child: body),
              ),
            ),
          ),
        ],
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
                cta: cta,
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

  /// The fixed CTA; null when [listenable] drives it.
  final BubblesSheetCta? cta;
  final Listenable? listenable;
  final BubblesSheetCtaBuilder? builder;

  @override
  Widget build(BuildContext context) {
    final theme = BubblesSheetThemeData.of(context);
    Widget padded(BuildContext context, BubblesSheetCta cta) =>
        Padding(padding: theme.metrics.ctaPadding, child: theme.ctaBuilder(context, cta));
    final listenable = this.listenable;
    if (listenable == null) return padded(context, cta!);
    return AnimatedBuilder(
      animation: listenable,
      builder: (context, _) {
        final current = builder?.call(context);
        return current == null ? const SizedBox.shrink() : padded(context, current);
      },
    );
  }
}

/// The grabber's node overlaps what is below it, where a screen reader would
/// otherwise read from the leading edge, so the order is set.
const _kGrabberFirst = OrdinalSortKey(0);
const _kAfterGrabber = OrdinalSortKey(1);

void _closeSheet(BuildContext context, BubblesSheetThemeData theme) {
  theme.haptics.onDismiss?.call();
  Navigator.of(context).maybePop();
}

class _Header extends StatelessWidget implements PreferredSizeWidget {
  const _Header({
    required this.controller,
    required this.detentOffsets,
    required this.title,
    required this.trailingAction,
    required this.showDragHandle,
    required this.showCloseButton,
    required this.dark,
    required this.theme,
  });

  final SheetController controller;
  final List<SheetOffset> detentOffsets;
  final String? title;
  final BubblesSheetAction? trailingAction;
  final bool showDragHandle;
  final bool showCloseButton;
  final bool dark;
  final BubblesSheetThemeData theme;

  bool get hasRow => title != null || showCloseButton || trailingAction != null;

  @override
  Size get preferredSize {
    final metrics = theme.metrics;
    if (!showDragHandle && !hasRow) return const Size.fromHeight(16);
    // The handle strip is drawn (or reserved) whenever any chrome shows, so the
    // full formula applies unless the row itself is absent.
    return Size.fromHeight(hasRow ? metrics.headerHeight : metrics.dragHandleSize.height + 10);
  }

  @override
  Widget build(BuildContext context) {
    final metrics = theme.metrics;
    final palette = theme.paletteFor(dark: dark);
    final hasTitle = title != null;
    final action = trailingAction;
    final showAnything = showDragHandle || hasRow;
    if (!showAnything) return const SizedBox(height: 16);
    final slotWidth = metrics.headerSlotWidth;

    final textScaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: kBubblesMaxHeaderTextScale);

    return Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDragHandle)
            _DragHandle(
              size: metrics.dragHandleSize,
              color: palette.dragHandle,
              controller: controller,
              detentOffsets: detentOffsets,
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: SizedBox.fromSize(size: metrics.dragHandleSize),
            ),
          if (hasRow)
            Padding(
              padding: metrics.headerPadding,
              child: SizedBox(
                height: metrics.headerRowHeight,
                // NavigationToolbar rather than a three-slot Row: it keeps the
                // title centered on the row itself, so a wide trailing label
                // never drags the title off-center against the close slot.
                child: LayoutBuilder(
                  builder: (context, row) => NavigationToolbar(
                    middleSpacing: 8,
                    leading: SizedBox(
                      width: slotWidth,
                      child: showCloseButton
                          ? Semantics(
                              container: true,
                              sortKey: _kAfterGrabber,
                              child: theme.closeBuilder(
                                context,
                                BubblesSheetClose(
                                  icon: theme.closeIcon,
                                  onPressed: () => _closeSheet(context, theme),
                                  palette: palette,
                                  size: metrics.closeButtonSize,
                                ),
                              ),
                            )
                          : null,
                    ),
                    middle: hasTitle
                        ? Semantics(
                            header: true,
                            namesRoute: true,
                            child: Text(
                              title!,
                              textAlign: TextAlign.center,
                              style: theme.titleStyle.copyWith(color: palette.title),
                              textScaler: textScaler,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          )
                        : null,
                    trailing: ConstrainedBox(
                      // A third of the row at most, so the title keeps room.
                      constraints: BoxConstraints(minWidth: slotWidth, maxWidth: math.max(slotWidth, row.maxWidth / 3)),
                      child: action == null
                          ? const SizedBox.shrink()
                          : Semantics(
                              container: true,
                              sortKey: _kAfterGrabber,
                              child: action.icon != null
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
                                      textScaler: textScaler,
                                      height: metrics.headerRowHeight,
                                    ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The sheet's grabber.
///
/// A sighted user drags the pill between detents, or taps the strip around it to
/// step to the next larger one, and from the largest back to the smallest, as on
/// iOS. A screen-reader user gets the same through the tap and adjustable
/// actions: increase animates to the next larger detent, decrease to the next
/// smaller. An action is only offered when there is somewhere to go, so a sheet
/// at its largest detent never announces "increase". Dismiss is offered only
/// when a swipe would actually dismiss the sheet - a locked sheet must not
/// claim it.
///
/// The two are separate widgets, as the strip belongs to the header and the
/// screen reader's node behind it.
class _DragHandle extends StatefulWidget {
  /// The pill and the strip that takes taps.
  const _DragHandle({
    required this.size,
    required Color this.color,
    required this.controller,
    required this.detentOffsets,
  }) : labels = null,
       onDismiss = null;

  /// The screen reader's node, which draws nothing.
  const _DragHandle.semantics({
    required this.size,
    required BubblesSheetLabels this.labels,
    required this.controller,
    required this.detentOffsets,
    required this.onDismiss,
  }) : color = null;

  /// Of the pill.
  final Size size;
  final Color? color;
  final BubblesSheetLabels? labels;
  final SheetController controller;
  final List<SheetOffset> detentOffsets;
  final VoidCallback? onDismiss;

  @override
  State<_DragHandle> createState() => _DragHandleState();
}

/// The detents around the sheet's position: the nearest larger and smaller, and
/// the smallest of all. Null where there is none.
typedef _Neighbours = ({SheetOffset? larger, SheetOffset? smaller, SheetOffset? smallest});

class _DragHandleState extends State<_DragHandle> {
  // Same feel as the sheet's own snap: a short ease-out, no overshoot.
  static const Duration _stepDuration = Duration(milliseconds: 300);
  static const Curve _stepCurve = Curves.easeOutCubic;

  /// The least a touch target may be: 48 on Android, 44 on iOS.
  static const double _minTarget = 48;

  late _Neighbours _neighbours = _resolve();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onOffset);
  }

  @override
  void didUpdateWidget(_DragHandle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller.removeListener(_onOffset);
      widget.controller.addListener(_onOffset);
    }
    _neighbours = _resolve();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onOffset);
    super.dispose();
  }

  // The offset moves every frame of a drag; what the grabber offers rarely does.
  void _onOffset() {
    final next = _resolve();
    if (next != _neighbours) setState(() => _neighbours = next);
  }

  /// Resolved against the live metrics, as fit tracks the content height.
  _Neighbours _resolve() {
    final metrics = widget.controller.metrics;
    if (metrics == null) return (larger: null, smaller: null, smallest: null);
    final stops = [for (final o in widget.detentOffsets) (o, o.resolve(metrics))]..sort((a, b) => a.$2.compareTo(b.$2));
    SheetOffset? larger;
    SheetOffset? smaller;
    for (final (offset, px) in stops) {
      if (px > metrics.offset + 0.5) {
        larger ??= offset;
      } else if (px < metrics.offset - 0.5) {
        smaller = offset;
      }
    }
    return (larger: larger, smaller: smaller, smallest: smaller == null ? null : stops.first.$1);
  }

  void _step(SheetOffset to) {
    widget.controller.animateTo(to, duration: _stepDuration, curve: _stepCurve);
  }

  @override
  Widget build(BuildContext context) {
    final (:larger, :smaller, :smallest) = _neighbours;
    final next = larger ?? smallest;
    final onTap = next == null ? null : () => _step(next);
    final size = widget.size;
    if (widget.labels case final labels?) {
      return Semantics(
        label: labels.grabber ?? 'Sheet grabber',
        hint: larger != null || smaller != null
            ? labels.grabberHint ?? 'Swipe up or down to change the sheet height'
            : null,
        button: true,
        container: true,
        sortKey: _kGrabberFirst,
        onTap: onTap,
        onIncrease: larger == null ? null : () => _step(larger),
        onDecrease: smaller == null ? null : () => _step(smaller),
        onDismiss: widget.onDismiss,
        // Hangs from the top of the sheet rather than being centred on the pill:
        // the surface would clip off what reaches above it.
        child: SizedBox(
          width: math.max(_minTarget, size.width),
          height: math.max(_minTarget, size.height + 10),
        ),
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 4),
        child: Center(
          heightFactor: 1,
          child: Container(
            width: size.width,
            height: size.height,
            decoration: BoxDecoration(
              color: widget.color,
              borderRadius: BorderRadius.circular(size.height / 2),
            ),
          ),
        ),
      ),
    );
  }
}

class _TrailingAction extends StatelessWidget {
  const _TrailingAction({
    required this.action,
    required this.palette,
    required this.style,
    required this.textScaler,
    required this.height,
  });

  final BubblesSheetAction action;
  final BubblesSheetPalette palette;
  final TextStyle style;
  final TextScaler textScaler;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = action.enabled && action.onTap != null;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: action.label,
      child: BubblesPressable(
        onTap: enabled ? action.onTap : null,
        focusColor: palette.action,
        shape: const StadiumBorder(),
        pressedOpacity: 0.6,
        // Align with a widthFactor, not a Container with an alignment: under
        // NavigationToolbar's loose constraints an aligned Container expands to
        // the full toolbar width, which pushes the centered title off the row.
        layout: (visual) => SizedBox(
          height: height,
          child: Align(alignment: AlignmentDirectional.centerEnd, widthFactor: 1, child: visual),
        ),
        builder: (context, _) => Padding(
          padding: const EdgeInsetsDirectional.only(start: 8, end: 4),
          // The Semantics above already names the button.
          child: ExcludeSemantics(
            child: Text(
              action.label,
              style: style.copyWith(color: enabled ? palette.action : palette.disabledAction),
              textScaler: textScaler,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}
