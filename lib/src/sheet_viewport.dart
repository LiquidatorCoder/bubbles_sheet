import 'dart:ui';

import 'package:bubbles_sheet/src/bubbles_sheet_theme.dart';
import 'package:bubbles_sheet/src/device_corner_radius.dart';
import 'package:bubbles_sheet/src/flush_offset.dart';
import 'package:bubbles_sheet/src/sheet_surface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

/// The viewport chrome of a modal or paged sheet: floats the sheet on its inset,
/// lerps to flush as it nears the large detent, and lifts the whole sheet above
/// the software keyboard and, on Android, the navigation bar (that part of the
/// lift gives way as the sheet goes flush).
///
/// A sheet with a `fit` detent takes its height from its content, so its content
/// keeps one width: with [cutsInset] the viewport reaches past the floating
/// surface, the surface cuts the side inset from what it paints, and the content
/// is laid out at the floating width throughout. If the width followed the inset,
/// every frame of a height animation in the content would lay it out at a new
/// width, and `AnimatedSize` restarts whenever its child's size changes.
///
/// The [BubblesFlush] is created ONCE in `initState` — never inside the build
/// closure. The viewport rebuilds whenever the keyboard inset changes, and the
/// flush has to remember past layouts across rebuilds.
///
/// Internal: not exported from the package barrel.
@internal
class BubblesViewport extends StatefulWidget {
  const BubblesViewport({required this.controller, required this.child, this.cutsInset = false, super.key});

  final SheetController controller;

  /// See [BubblesSurfaceGeometry.cutsInset].
  final bool cutsInset;
  final Widget child;

  @override
  State<BubblesViewport> createState() => _BubblesViewportState();
}

class _BubblesViewportState extends State<BubblesViewport> {
  late BubblesFlush _flush;
  Object? _geometry;
  Object? _insets;

  @override
  void initState() {
    super.initState();
    _flush = BubblesFlush(widget.controller);
  }

  @override
  void didUpdateWidget(BubblesViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _flush.dispose();
      _flush = BubblesFlush(widget.controller)..scheduleSync();
    }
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
            final maxWidth = metrics.maxWidth;
            // A capped sheet narrower than the screen never touches its sides,
            // so it has nothing to flush into: it stays a floating card.
            final capped = maxWidth != null && maxWidth < constraints.maxWidth - 2 * metrics.inset;
            _flush.floating = capped;
            _syncEnvironment(
              (constraints.biggest, metrics.inset, metrics.topInset, maxWidth),
              (view.top, keyboard, navigationBar),
            );
            return ValueListenableBuilder<double>(
              valueListenable: _flush,
              builder: (_, value, _) {
                final flush = capped ? 0.0 : value;
                _flush.didApply(flush);
                final inset = lerpDouble(metrics.inset, 0, flush)!;
                final surfaceSide = capped ? (constraints.maxWidth - maxWidth) / 2 : inset;
                final side = widget.cutsInset ? surfaceSide - inset : surfaceSide;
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

/// The sheet decoration of a modal or paged sheet: fill, shadow and concentric
/// corners.
///
/// The bottom radius lerps from `max(deviceCornerRadius - inset, topRadius)`
/// (floating; on a square or unknown display the bottom mirrors the top) to
/// `deviceCornerRadius` (flush), then snaps to 0 once flush, since the device's
/// own screen corner curve takes over the clipping at that point.
///
/// Internal: not exported from the package barrel.
@internal
class BubblesSurface extends StatefulWidget {
  const BubblesSurface({
    required this.controller,
    required this.dark,
    required this.child,
    this.squareWhenParkedAtMax = false,
    this.squareWhenFlush = false,
    this.cutsInset = false,
    super.key,
  });

  final SheetController controller;
  final bool dark;

  /// See [BubblesSurfaceGeometry.squareWhenParkedAtMax].
  final bool squareWhenParkedAtMax;

  /// See [BubblesSurfaceGeometry.squareWhenFlush].
  final bool squareWhenFlush;

  /// See [BubblesSurfaceGeometry.cutsInset].
  final bool cutsInset;
  final Widget child;

  @override
  State<BubblesSurface> createState() => _BubblesSurfaceState();
}

class _BubblesSurfaceState extends State<BubblesSurface> {
  // Built once per controller/flush source. SheetDecorationBuilder rebuilds
  // this surface on every layout tick; a fresh listenable per build would make
  // the painter resubscribe to the SheetController on every one of them.
  ValueListenable<double>? _sharedFlush;
  late Animation<double> _flushAnim;
  BubblesSurfaceRepaint? _repaint;

  @override
  void initState() {
    super.initState();
    // BubblesDeviceCornerRadius resolves over a platform channel, so a sheet
    // opened before that lands would paint square corners and never revisit
    // them. The radius is an input to the geometry, so its arrival rebuilds
    // this surface once.
    BubblesDeviceCornerRadius.listenable.addListener(_onDeviceRadius);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncFlush();
  }

  @override
  void didUpdateWidget(BubblesSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) _syncFlush(force: true);
  }

  void _syncFlush({bool force = false}) {
    final shared = BubblesFlushScope.maybeOf(context, widget.controller);
    if (!force && _repaint != null && identical(shared, _sharedFlush)) return;
    _sharedFlush = shared;
    _repaint?.dispose();
    _flushAnim = shared != null
        ? Animation.fromValueListenable(shared)
        : SheetOffsetDrivenAnimation(
            controller: widget.controller,
            initialValue: 0,
            startOffset: const BubblesFlushOffset(kBubblesFlushBegin),
            endOffset: const BubblesFlushOffset(kBubblesFlushEnd),
          );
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
        squareWhenParkedAtMax: widget.squareWhenParkedAtMax,
        squareWhenFlush: widget.squareWhenFlush,
        cutsInset: widget.cutsInset,
      ),
      repaint: _repaint!,
      color: palette.surface,
      shadows: palette.surfaceShadow,
      child: widget.child,
    );
  }
}
