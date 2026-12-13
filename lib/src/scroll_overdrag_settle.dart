import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

/// Hands a sheet that its scrolling content pulled past the top detent back to
/// the sheet's own physics, the spring a header drag settles with.
///
/// Above its top detent smooth_sheets settles such a sheet with the content's
/// own scroll physics, restarted from rest on nearly every frame, and each step
/// goes back through the rubber band: it creeps home over seconds. There is no
/// public way to start a settle, but an animation ends in `goBallistic(0)` on the
/// sheet's physics, so once no finger is down and the content is still
/// scrolling this holds the sheet where it is with a one-microsecond
/// [SheetController.animateTo], which replaces the content's activity, and lets
/// that end hand over to the snap spring. The content's own scroll animation is
/// stopped at the same time so that it is hit-testable again. The release speed
/// is not carried over: above the top detent the physics zero an upward one
/// anyway.
@internal
class BubblesScrollOverdragSettle extends StatefulWidget {
  const BubblesScrollOverdragSettle({required this.controller, required this.child, super.key});

  final SheetController controller;
  final Widget child;

  @override
  State<BubblesScrollOverdragSettle> createState() => _BubblesScrollOverdragSettleState();
}

class _BubblesScrollOverdragSettleState extends State<BubblesScrollOverdragSettle> {
  final Set<int> _pointers = {};
  SheetScrollController? _scrollController;
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_schedule);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Only the sheet's own controller: an app-level primary controller is not ours to touch.
    final primary = PrimaryScrollController.maybeOf(context);
    _scrollController = primary is SheetScrollController ? primary : null;
  }

  @override
  void didUpdateWidget(BubblesScrollOverdragSettle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller.removeListener(_schedule);
      widget.controller.addListener(_schedule);
    }
  }

  @override
  void dispose() {
    // The route owns the controller and outlives this subtree.
    widget.controller.removeListener(_schedule);
    super.dispose();
  }

  void _onDown(PointerDownEvent event) => _pointers.add(event.pointer);

  void _onEnd(PointerEvent event) {
    _pointers.remove(event.pointer);
    _schedule();
  }

  // Deferred to a microtask: the controller notifies synchronously from inside
  // the scroll-driven activity's tick, and replacing that activity there trips
  // the assertions on the rest of the tick.
  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    scheduleMicrotask(_maybeSettle);
  }

  void _maybeSettle() {
    _scheduled = false;
    if (!mounted || _pointers.isNotEmpty) return;

    final controller = widget.controller;
    final metrics = controller.metrics;
    if (!controller.hasClient || metrics == null) return;
    if (metrics.offset <= metrics.maxOffset + 0.5 / metrics.devicePixelRatio) return;

    // A header release is already on our spring with an idle scroll position;
    // only the content's own ballistic leaves the scroll position scrolling.
    final scrolling = [
      for (final position in _scrollController?.positions ?? const <ScrollPosition>[])
        if (position.isScrollingNotifier.value) position,
    ];
    if (scrolling.isEmpty) return;

    // A thousandth of a point towards the detent: animating to where the sheet
    // already is does nothing at all, and would start no activity.
    unawaited(
      controller.animateTo(
        SheetOffset.absolute(metrics.offset - 0.001),
        duration: const Duration(microseconds: 1),
        curve: Curves.linear,
      ),
    );
    // After animateTo, which disposes the scroll-driven activity: the scroll
    // position then idles on its own, leaving its pointer-ignoring state.
    for (final position in scrolling) {
      position.jumpTo(position.pixels);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onDown,
      onPointerUp: _onEnd,
      onPointerCancel: _onEnd,
      child: widget.child,
    );
  }
}
