import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

// How every Bubbles sheet, modal or paged, comes and goes when a button, the
// barrier or the back gesture drives it (a drag takes over, see
// [BubblesSheetRoute]).
//
// Entrance: 500 ms on the iOS sheet curve, cubic-bezier(0.32, 0.72, 0, 1): it
// covers most of the way in the first third and spends the rest settling,
// which is why it has to run longer than a plain ease-out to read as smooth.
//
// Exit: faster than the entrance, 300 ms, because the user has already decided
// and is waiting for the screen back. It is the entrance curve mirrored in
// time, so the sheet leaves fast off the line and eases out as it clears the
// edge. Neither overshoots: a bounce belongs to a released drag only.
@internal
const Duration kBubblesSheetTransitionDuration = Duration(milliseconds: 500);
@internal
const Duration kBubblesSheetReverseTransitionDuration = Duration(milliseconds: 300);
@internal
const Curve kBubblesSheetTransitionCurve = Cubic(0.32, 0.72, 0, 1);
@internal
final Curve kBubblesSheetReverseTransitionCurve = kBubblesSheetTransitionCurve.flipped;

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
  }) : _sheetController = controller,
       super(
         swipeDismissSensitivity: kBubblesSwipeDismissSensitivity,
         transitionDuration: kBubblesSheetTransitionDuration,
         transitionCurve: kBubblesSheetTransitionCurve,
       );

  final SheetController _sheetController;
  _DragTrackingController? _dragController;

  @override
  Duration get reverseTransitionDuration => kBubblesSheetReverseTransitionDuration;

  @override
  AnimationController createAnimationController() {
    return _dragController = _DragTrackingController(
      duration: transitionDuration,
      reverseDuration: reverseTransitionDuration,
      debugLabel: debugLabel,
      vsync: navigator!,
    );
  }

  /// A swipe-to-dismiss release leaves at the finger's speed instead of
  /// restarting a fixed-duration curve; any other pop uses the curve.
  @override
  Simulation? createSimulation({required bool forward}) {
    if (forward) return null;
    final velocity = _dragController?.takeReleaseVelocity();
    if (velocity == null) return null;
    return _ThrowSimulation(from: controller!.value, speed: -velocity);
  }

  /// Linear while a finger (or its release) drives the animation, so the sheet
  /// tracks it 1:1; otherwise the entrance curve going in and the exit curve
  /// going out. Picking by status, as `CurvedAnimation` does, moves the sheet
  /// abruptly if a close interrupts the entrance, which is accepted: the same
  /// holds for Flutter's own routes.
  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final Curve curve;
    if (navigator?.userGestureInProgress ?? false) {
      curve = Curves.linear;
    } else if (animation.status == AnimationStatus.reverse) {
      curve = kBubblesSheetReverseTransitionCurve;
    } else {
      curve = kBubblesSheetTransitionCurve;
    }
    return SlideTransition(
      position: animation.drive(Tween(begin: const Offset(0, 1), end: Offset.zero).chain(CurveTween(curve: curve))),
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
  _DragTrackingController({super.duration, super.reverseDuration, super.debugLabel, required super.vsync});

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

  /// A rebound to fully open (the release did not dismiss) carries the finger's
  /// speed on a critically damped spring instead of restarting a curve.
  /// [upperBound] clamps it, so a throw upwards cannot overshoot.
  @override
  TickerFuture animateTo(double target, {Duration? duration, Curve curve = Curves.linear}) {
    final velocity = target == upperBound && value < upperBound ? takeReleaseVelocity() : null;
    if (velocity == null) return super.animateTo(target, duration: duration, curve: curve);
    return animateWith(SpringSimulation(kBubblesReboundSpring, value, target, velocity, snapToEnd: true));
  }

  @override
  void dispose() {
    _staleTimer?.cancel();
    super.dispose();
  }
}

/// The spring a non-dismissing swipe release rebounds with: critically damped,
/// omega 18 s^-1. About 0.4 s to settle a 30% pull, with no overshoot of its own
/// (the controller clamps at fully open anyway).
@internal
final SpringDescription kBubblesReboundSpring = SpringDescription.withDampingRatio(mass: 1, stiffness: 324, ratio: 1);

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
