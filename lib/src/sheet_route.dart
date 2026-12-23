import 'dart:async';
import 'dart:math' as math;

import 'package:bubbles_sheet/src/sheet_accessibility.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

// How every Bubbles sheet, modal or paged, comes and goes when a button, the
// barrier or the back gesture drives it (a drag takes over, see
// [BubblesSheetRoute]).
//
// Both directions are springs on the route's animation controller, measured
// from UIKit's `sheetPresentationController` (iOS 26.5, 60 fps recordings of
// the sheet's top edge; fit residual about 1pt rms):
//
//  * present: critically damped (ratio 1.00), omega 18.4 s^-1, so
//    stiffness 338.6 and damping 36.8 at mass 1. 99% at 361 ms, 99.9% at 502 ms;
//  * dismiss: slightly overdamped (ratio 1.04), omega 19.2 s^-1, so
//    stiffness 368.6 and damping 39.9 at mass 1. 99% at 376 ms.
//
// Neither overshoots: a bounce belongs to a released drag only. The controller
// value is the fraction of the sheet's travel still to go (see
// [_SheetTravelTransition]), so the transition itself is linear.
@internal
final SpringDescription kBubblesOpenSpring = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 338.6,
  ratio: 1,
);
@internal
final SpringDescription kBubblesCloseSpring = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 368.6,
  ratio: 1.04,
);

/// A nominal duration, long enough for the open spring to be within a pixel
/// (99.9% at 502 ms). The springs ignore it: the route's simulations decide how
/// long a transition runs. It only has to exist because `ModalSheetRoute` takes
/// one, it sizes the animation controller's own fallback `animateTo` (never
/// reached for a rebound, which is a spring too), and smooth_sheets sizes its
/// released-page fallback animation from it.
@internal
const Duration kBubblesSheetTransitionDuration = Duration(milliseconds: 500);

/// When a drag released below the lowest detent dismisses the sheet.
///
/// smooth_sheets' `_SheetDismissible` decides on release, and only for a drag
/// that pulled the sheet below its lowest detent (above it the sheet's own
/// physics consume the drag and the gesture handler reports "not handled", so a
/// flick that merely settles at a lower detent is never a dismissal):
///
///  * keyboard open: never dismiss;
///  * release velocity reported as 0: dismiss if the visible fraction is under
///    `dismissalOffset` (30% by default);
///  * moving down: dismiss only if `|v| / viewportHeight` exceeds
///    `minFlingVelocityRatio`, however far the sheet was dragged;
///  * moving up: never dismiss.
///
/// `SwipeDismissSensitivity` cannot combine distance with velocity, so the
/// ratio `r` has to sit between two releases that must behave differently:
///
///  * a slow, small peek (a 40pt pull let go at ~80pt/s) must snap back, as on
///    iOS. Flutter reports any release above `kMinFlingVelocity` (50pt/s) as a
///    real fling, so a ratio near that floor (about 32pt/s at 0.04 on an 800pt
///    viewport) dismisses this peek whatever its distance;
///  * a deliberate drag (about 0.5 screen-heights/s, roughly 580pt/s on 874pt)
///    must dismiss. The stock 2.0 (about 1750pt/s on an 874pt iPhone) made such
///    a drag, taken nearly off-screen, snap back.
///
/// 0.2 splits them: about 175pt/s on an 874pt phone and 160pt/s on an 800pt
/// viewport. A release reported as exactly 0 (slower than 50pt/s, or stopped
/// before lifting) still uses the distance rule.
@internal
const SwipeDismissSensitivity kBubblesSwipeDismissSensitivity = SwipeDismissSensitivity(minFlingVelocityRatio: 0.2);

/// A [ModalSheetRoute] that owns the [SheetController] its sheet is driven by,
/// and disposes it only once the sheet is gone.
///
/// The controller has to outlive the sheet subtree, and the route's future is
/// the wrong place to end its life: that future completes at *pop*, the start
/// of the exit transition, while the sheet is still mounted, still attached to
/// the controller and still relaying out (the keyboard collapsing as the route
/// leaves is enough). Disposed there, the controller sits under a live sheet,
/// and smooth_sheets' `SheetController.notifyListeners` — which defers a
/// notification raised during layout to a post-frame callback — then fires on a
/// dead controller ("A SheetController was used after being disposed."). The
/// sheet also loses its `controller.metrics` mid-exit, so a sheet parked at the
/// large detent would see its flush bottom corners jump back to the device
/// radius.
///
/// `Navigator` only calls [dispose] once the route's overlay entries have
/// unmounted: `_RouteEntry.dispose` waits for them, since an overlay entry is
/// the root of the route's subtree and unmounts last. So by then the sheet's
/// model has detached from the controller. A notification deferred earlier in that same
/// frame can still be pending, so the controller is disposed in a post-frame
/// callback registered from here: callbacks run in registration order, which
/// puts it behind any deferred notify.
///
/// The route also carries a swipe-to-dismiss release on at the finger's speed.
/// smooth_sheets drives the route's own animation controller directly while the
/// sheet is dragged below its lowest detent, then on release either pops (a
/// fixed-duration `reverse()`) or animates back with a fixed-duration curve, and
/// the speed the finger had is lost in both. Here the controller remembers how
/// fast it was last dragged (see [_DragTrackingController]) and the exit and the
/// rebound pick up from that speed.
@internal
class BubblesSheetRoute<T> extends ModalSheetRoute<T> {
  BubblesSheetRoute({
    required SheetController controller,
    required super.builder,
    required super.viewportBuilder,
    required super.barrierColor,
    required super.barrierDismissible,
    required super.swipeDismissible,
    super.settings,
    CapturedThemes? themes,
    GlobalKey<NavigatorState>? pageNavigatorKey,
  }) : _sheetController = controller,
       _themes = themes,
       _pageNavigatorKey = pageNavigatorKey,
       super(
         swipeDismissSensitivity: kBubblesSwipeDismissSensitivity,
         transitionDuration: kBubblesSheetTransitionDuration,
         // The springs shape the motion; the transition itself is linear.
         transitionCurve: Curves.linear,
       );

  final SheetController _sheetController;

  /// The caller's inherited themes, which the navigator would otherwise hide.
  final CapturedThemes? _themes;

  /// The page navigator of a paged sheet; null for a modal sheet.
  final GlobalKey<NavigatorState>? _pageNavigatorKey;
  _DragTrackingController? _dragController;
  bool _dismissingSheet = false;

  /// Closes the whole sheet as `maybePop` does, from any page of a paged one.
  void dismissSheet() => _asSheetDismissal(() => navigator?.maybePop());

  // Holds only for the synchronous part of [dismiss], which is where
  // `maybePop` asks [willPop].
  void _asSheetDismissal(VoidCallback dismiss) {
    _dismissingSheet = true;
    try {
      dismiss();
    } finally {
      _dismissingSheet = false;
    }
  }

  /// A back gesture or back button steps back a page before it closes a paged
  /// sheet.
  ///
  /// willPop, not a PopScope: a `doNotPop` disposition would also disable
  /// swipe-to-dismiss and the close button.
  @override
  Future<RoutePopDisposition> willPop() async {
    final pages = _pageNavigatorKey?.currentState;
    if (!_dismissingSheet && pages != null) {
      Route<Object?>? top;
      // Pops nothing: the predicate accepts the first route it sees.
      pages.popUntil((route) {
        top = route;
        return true;
      });
      // A blocked first page is asked too, so its PopScope is honoured.
      if (pages.canPop() || top?.popDisposition == RoutePopDisposition.doNotPop) {
        await pages.maybePop();
        return RoutePopDisposition.doNotPop;
      }
    }
    // Deprecated, but still what `maybePop` asks first.
    // ignore: deprecated_member_use
    return super.willPop();
  }

  /// smooth_sheets' barrier, told apart from a back gesture and labelled.
  @override
  Widget buildModalBarrier() {
    final barrier = super.buildModalBarrier();
    return Builder(
      builder: (context) {
        final label = bubblesLocalizations(context)?.modalBarrierDismissLabel ?? 'Dismiss';
        return switch (barrier) {
          AnimatedModalBarrier(:final onDismiss?) => AnimatedModalBarrier(
            color: barrier.color,
            dismissible: barrier.dismissible,
            semanticsLabel: barrierLabel ?? label,
            barrierSemanticsDismissible: barrier.barrierSemanticsDismissible,
            onDismiss: () => _asSheetDismissal(onDismiss),
          ),
          ModalBarrier(:final onDismiss?) => ModalBarrier(
            color: barrier.color,
            dismissible: barrier.dismissible,
            semanticsLabel: barrierLabel ?? label,
            barrierSemanticsDismissible: barrier.barrierSemanticsDismissible,
            onDismiss: () => _asSheetDismissal(onDismiss),
          ),
          _ => barrier,
        };
      },
    );
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final page = super.buildPage(context, animation, secondaryAnimation);
    return BubblesSheetRouteScope(
      route: this,
      // A screen reader treats the sheet as a route of its own.
      child: Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        child: _themes?.wrap(page) ?? page,
      ),
    );
  }

  @override
  AnimationController createAnimationController() {
    return _dragController = _DragTrackingController(
      duration: transitionDuration,
      debugLabel: debugLabel,
      vsync: navigator!,
      tolerance: _tolerance,
    );
  }

  /// Within about half a physical pixel of the sheet's travel, in controller
  /// units. A sheet that has laid out knows its own travel (see
  /// [_RenderSheetTravel.travelFor]); before that, the navigator's height is
  /// the longest it can be.
  Tolerance _tolerance() {
    final context = navigator?.context;
    final box = context?.findRenderObject();
    final navigatorHeight = box is RenderBox && box.hasSize ? box.size.height : 800.0;
    final travel = _RenderSheetTravel.travelFor(_sheetController.metrics, navigatorHeight);
    final devicePixelRatio = context == null ? 1.0 : View.maybeOf(context)?.devicePixelRatio ?? 1.0;
    final distance = 0.5 / (devicePixelRatio * math.max(travel, 1));
    return Tolerance(distance: distance, velocity: distance * 20);
  }

  /// Opening and closing are springs on the controller value. A swipe-to-dismiss
  /// release leaves at the finger's speed instead (see [_ThrowSimulation]).
  ///
  /// Both start from where the controller is, so closing a half-open sheet
  /// carries on from that position (without its speed).
  @override
  Simulation? createSimulation({required bool forward}) {
    final from = controller!.value;
    if (forward) {
      return SpringSimulation(kBubblesOpenSpring, from, 1, 0, snapToEnd: true, tolerance: _tolerance());
    }
    final velocity = _dragController?.takeReleaseVelocity();
    if (velocity != null) return _ThrowSimulation(from: from, speed: -velocity);
    return SpringSimulation(kBubblesCloseSpring, from, 0, 0, snapToEnd: true, tolerance: _tolerance());
  }

  /// Linear in the sheet's position, which is what the barrier follows during a
  /// button, barrier or back driven open and close (while a finger drives the
  /// route, smooth_sheets ties the barrier to the sheet's visibility instead).
  @override
  Curve get barrierCurve => Curves.linear;

  /// Slides the sheet by its own distance to the bottom of the screen; see
  /// [_SheetTravelTransition].
  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _SheetTravelTransition(
      animation: animation,
      controller: _sheetController,
      userGestureInProgress: () => navigator?.userGestureInProgress ?? false,
      disableAnimations: MediaQuery.maybeDisableAnimationsOf(context) ?? false,
      child: child,
    );
  }

  @override
  void dispose() {
    super.dispose();
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) => _sheetController.dispose());
    // Disposal waits on a frame; make sure one is coming so the controller
    // never lingers on an otherwise idle app.
    binding.ensureVisualUpdate();
  }
}

/// Lets a sheet's own chrome reach the route that hosts it without depending on
/// `ModalRoute`.
@internal
class BubblesSheetRouteScope extends InheritedWidget {
  const BubblesSheetRouteScope({required this.route, required super.child, super.key});

  final BubblesSheetRoute<Object?> route;

  static BubblesSheetRoute<Object?>? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<BubblesSheetRouteScope>()?.route;

  @override
  bool updateShouldNotify(BubblesSheetRouteScope oldWidget) => !identical(route, oldWidget.route);
}

/// The route's animation controller, which also remembers how fast it was last
/// dragged.
///
/// smooth_sheets' swipe-to-dismiss moves the sheet by assigning
/// [AnimationController.value] with every drag update (and nothing else does:
/// the controller's own animations step an internal field). So each assignment
/// is a finger sample, and the speed at release is the slope of the last few.
///
/// Time comes from the frame timestamps, which `flutter_test` drives and a
/// stopwatch would not. They only advance while frames run, so a finger that
/// rests still produces no frames to age the samples; a timer forgets them
/// instead, [_staleAfter] after the last one, so a release after a pause is not
/// a fling.
class _DragTrackingController extends AnimationController {
  _DragTrackingController({super.duration, super.debugLabel, required super.vsync, required this.tolerance});

  /// How close to its target a rebound spring has to be to end.
  final Tolerance Function() tolerance;

  /// How far back the speed is read: long enough to smooth frame-to-frame
  /// jitter, short enough to be the speed at release rather than the average
  /// drag.
  static const Duration _window = Duration(milliseconds: 100);

  /// Samples older than this are not a release in progress. About five frames:
  /// a finger that has stopped for this long has stopped.
  static const Duration _staleAfter = Duration(milliseconds: 80);

  final List<(Duration, double)> _samples = [];
  Timer? _staleTimer;

  @override
  set value(double newValue) {
    final now = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    // Several updates can land in one frame; the last one is where it is.
    if (_samples.isNotEmpty && _samples.last.$1 == now) _samples.removeLast();
    _samples.add((now, newValue));
    _samples.removeWhere((sample) => now - sample.$1 > _window);
    _staleTimer?.cancel();
    _staleTimer = Timer(_staleAfter, _samples.clear);
    super.value = newValue;
  }

  /// The speed the controller was dragged at, in value units (1.0 is one
  /// viewport height) per second, positive towards 1; or null if it was not
  /// being dragged just now. Forgets the samples so a release is used once.
  double? takeReleaseVelocity() {
    final samples = List.of(_samples);
    _samples.clear();
    _staleTimer?.cancel();
    if (samples.length < 2) return null;

    // Least-squares slope of value over time.
    final n = samples.length;
    final meanT = samples.fold(0.0, (sum, s) => sum + s.$1.inMicroseconds / 1e6) / n;
    final meanV = samples.fold(0.0, (sum, s) => sum + s.$2) / n;
    var covariance = 0.0;
    var variance = 0.0;
    for (final (t, v) in samples) {
      final dt = t.inMicroseconds / 1e6 - meanT;
      covariance += dt * (v - meanV);
      variance += dt * dt;
    }
    return variance == 0 ? 0 : covariance / variance;
  }

  /// A rebound to fully open (the release did not dismiss) is the open spring
  /// seeded with the finger's speed instead of a restarted curve. [upperBound]
  /// clamps it, so a throw upwards cannot overshoot.
  @override
  TickerFuture animateTo(double target, {Duration? duration, Curve curve = Curves.linear}) {
    if (target != upperBound || value >= upperBound) return super.animateTo(target, duration: duration, curve: curve);
    final velocity = takeReleaseVelocity() ?? 0;
    return animateWith(
      SpringSimulation(kBubblesOpenSpring, value, target, velocity, snapToEnd: true, tolerance: tolerance()),
    );
  }

  @override
  void dispose() {
    _staleTimer?.cancel();
    super.dispose();
  }
}

/// The slowest a swipe-to-dismiss leaves at, in viewport heights per second
/// (0.4 is about 320 px/s on an 800 px viewport).
///
/// A release past the threshold has decided to dismiss, so a slow one must not
/// crawl: the sheet picks up to at least this speed, and the acceleration
/// below does the rest.
const double _kMinThrowSpeed = 0.4;

/// How hard a swipe-to-dismiss accelerates away from the release, in viewport
/// heights per second squared.
///
/// Starts at the finger's own speed, so there is no jump, and speeds up like
/// something let go of, so even a slow release clears the screen in about a third of a
/// second: a sheet 99% visible, at the minimum speed, leaves in 0.33 s, one at
/// 40% in 0.19 s, and a 2000 px/s throw (2.5 heights per second) in under 0.1 s.
const double _kThrowAcceleration = 16;

/// A swipe-to-dismiss leaving at the finger's speed: the sheet continues at the
/// release velocity and accelerates until it is off the screen.
///
/// The route's controller value is the visible fraction of the sheet, so this
/// runs from `from` down to 0, where the animation is dismissed and the route
/// pops for good.
class _ThrowSimulation extends Simulation {
  _ThrowSimulation({required this.from, required double speed}) : speed = math.max(speed, _kMinThrowSpeed);

  final double from;
  final double speed;

  @override
  double x(double time) => from - speed * time - 0.5 * _kThrowAcceleration * time * time;

  @override
  double dx(double time) => -speed - _kThrowAcceleration * time;

  @override
  bool isDone(double time) => x(time) <= 0;
}

/// Slides its child down by `(1 - animation.value)` of the sheet's travel.
///
/// A button, barrier or back driven transition travels the sheet's own distance
/// to the bottom of the screen, as UIKit's does: at value 0 the sheet's top edge
/// sits exactly on the screen's bottom edge, however short the sheet is, and a
/// short sheet covers less ground in the same time. That distance is `D = H -
/// (viewport height - offset)`: the sheet's top is `offset` above the viewport's
/// bottom, and the viewport starts at the
/// top of the route, so the floating inset and the navigation-bar lift below it
/// are inside `H - viewport height`). It is read from the
/// [SheetController]'s metrics when painting, which is after the sheet has laid
/// out, so the first frame of an open already has the sheet's real extent.
///
/// While `navigator.userGestureInProgress` is set the travel is the navigator's
/// height instead (`H`): smooth_sheets' swipe-to-dismiss writes the route value
/// as `draggedDistance = H * (1 - value)` and its release rules rely on that.
/// The two agree at value 1 and at value 0, which is where a drag starts and
/// ends from rest. The accepted edge: grabbing the sheet mid-open switches the
/// mapping, so the sheet jumps by the difference of the two, scaled by how far
/// from rest it still was.
///
/// With reduced motion the sheet cross-fades in place instead, unless a finger
/// has dragged it since it was last fully open: a released drag slides on from
/// where the finger left it.
class _SheetTravelTransition extends SingleChildRenderObjectWidget {
  const _SheetTravelTransition({
    required this.animation,
    required this.controller,
    required this.userGestureInProgress,
    required this.disableAnimations,
    required super.child,
  });

  final Animation<double> animation;
  final SheetController controller;
  final ValueGetter<bool> userGestureInProgress;
  final bool disableAnimations;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSheetTravel(
    animation: animation,
    controller: controller,
    userGestureInProgress: userGestureInProgress,
    disableAnimations: disableAnimations,
  );

  @override
  void updateRenderObject(BuildContext context, _RenderSheetTravel renderObject) {
    renderObject
      ..animation = animation
      ..controller = controller
      ..userGestureInProgress = userGestureInProgress
      ..disableAnimations = disableAnimations;
  }
}

class _RenderSheetTravel extends RenderProxyBox {
  _RenderSheetTravel({
    required Animation<double> animation,
    required SheetController controller,
    required this.userGestureInProgress,
    required bool disableAnimations,
  }) : _animation = animation,
       _controller = controller,
       _disableAnimations = disableAnimations;

  ValueGetter<bool> userGestureInProgress;
  bool _dragged = false;
  bool _fades = false;

  bool _disableAnimations;
  // Write-only: the render object never reads it back, the widget owns it.
  // ignore: avoid_setters_without_getters
  set disableAnimations(bool value) {
    if (value == _disableAnimations) return;
    _disableAnimations = value;
    _onTick();
  }

  void _onTick() {
    if (_animation.value >= 1) {
      _dragged = false;
    } else if (userGestureInProgress()) {
      _dragged = true;
    }
    final fades = !_dragged && bubblesReduceMotion(disableAnimations: _disableAnimations);
    if (fades != _fades) {
      _fades = fades;
      markNeedsCompositingBitsUpdate();
    }
    markNeedsPaint();
    // The translation moves the semantics rects too. Flutter 3.44 keeps the
    // cached ones otherwise, leaving them where the open animation was.
    markNeedsSemanticsUpdate();
  }

  @override
  bool get alwaysNeedsCompositing => _fades && child != null;

  Animation<double> _animation;
  // Write-only: the render object never reads it back, the widget owns it.
  // ignore: avoid_setters_without_getters
  set animation(Animation<double> value) {
    if (value == _animation) return;
    if (attached) _animation.removeListener(_onTick);
    _animation = value;
    if (attached) _animation.addListener(_onTick);
    _onTick();
  }

  SheetController _controller;
  // Write-only: the render object never reads it back, the widget owns it.
  // ignore: avoid_setters_without_getters
  set controller(SheetController value) {
    if (value == _controller) return;
    _controller = value;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _animation.addListener(_onTick);
    _onTick();
  }

  @override
  void detach() {
    _animation.removeListener(_onTick);
    super.detach();
  }

  Offset get _translation {
    final remaining = 1 - _animation.value;
    if (remaining <= 0 || _fades) return Offset.zero;
    final travel = userGestureInProgress() ? size.height : travelFor(_controller.metrics, size.height);
    return Offset(0, remaining * travel);
  }

  /// The sheet's distance to the bottom of a route [height] tall; [height]
  /// itself when the sheet has not laid out yet.
  static double travelFor(SheetMetrics? metrics, double height) {
    if (metrics == null) return height;
    return math.max(0, height - (metrics.viewportSize.height - metrics.offset));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return result.addWithPaintOffset(
      offset: _translation,
      position: position,
      hitTest: (result, position) => super.hitTestChildren(result, position: position),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    if (!_fades) {
      layer = null;
      super.paint(context, offset + _translation);
      return;
    }
    final alpha = (_animation.value.clamp(0.0, 1.0) * 255).round();
    layer = context.pushOpacity(offset, alpha, super.paint, oldLayer: layer as OpacityLayer?);
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final translation = _translation;
    transform.translateByDouble(translation.dx, translation.dy, 0, 1);
  }
}
