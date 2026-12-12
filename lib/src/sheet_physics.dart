import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kMinFlingVelocity;
import 'package:flutter/widgets.dart' show ScrollSpringSimulation, Simulation, SpringDescription;
import 'package:smooth_sheets/smooth_sheets.dart';

/// The spring a released drag settles with: a slight bounce, never a wobble.
///
/// Damping ratio 0.85 (about "bounce 0.15"), mass 1, stiffness 400, so
/// omega = 20 s^-1. smooth_sheets' default (mass 0.5, stiffness 100, ratio 1.1)
/// is overdamped, with a slow tail that "creeps" into place. At 0.85 the
/// overshoot of a plain snap is under 1% of the distance travelled, and it only
/// becomes visible when the release is fast and lands close to its detent, which
/// is exactly when the finger "threw" the sheet. The seed velocity is the real release velocity, see
/// [kBubblesMaxLandingVelocity].
///
/// Only a drag's release uses this: a button, the barrier, back and the
/// accessibility step all animate along a curve, which never overshoots.
@internal
final SpringDescription kBubblesSnapSpring = SpringDescription.withDampingRatio(mass: 1, stiffness: 400, ratio: 0.85);

/// The spring page-to-page height changes of a paged sheet settle with.
///
/// Critically damped (ratio 1.0) and stiffer than smooth_sheets' default:
/// omega = 20 s^-1, about 0.4 s to settle 400 px to 1 px with no overshoot at
/// all. A page changing height is not a gesture, so it must not bounce.
@internal
final SpringDescription kBubblesPagedSnapSpring = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 400,
  ratio: 1,
);

/// How fast, in px/s, a release may seed the snap spring when it lands
/// (almost) right on its detent. The limit grows with the distance still to go,
/// see [BubblesSheetPhysics.createBallisticSimulation].
///
/// Seeded at v with no distance to cover, the spring overshoots by about v / 65
/// px, so 900 px/s carries the sheet about 14 px past its detent and back: a
/// bounce you can see, not a wobble. Unlimited, a 4000 px/s throw released a
/// few pixels short of large flew 65 px past it, off the top of the screen.
/// smooth_sheets' own physics capped every release at 533 px/s, which made every
/// fling feel the same; here the cap only bites when there is no room left.
@internal
const double kBubblesMaxLandingVelocity = 900;

/// How far ahead, in seconds, a release is projected to decide where it lands.
///
/// iOS reads a release as "where would this have stopped if left to coast": the
/// offset plus the velocity times a short horizon. 0.2 s makes an 800 px/s
/// fling cover 160 px of intent, enough to pass the halfway point between two
/// detents less than 320 px apart, while a 300 px/s flick (60 px) needs to be
/// nearly halfway already. See also [kBubblesAdvanceVelocity], which makes a
/// short but quick flick advance one detent regardless.
@internal
const double kBubblesProjection = 0.2;

/// The release speed, in px/s, at which a flick advances to the next detent in
/// its direction even if its projection falls short of it.
///
/// Distance OR velocity: a drag that did not reach halfway still moves on if
/// the finger was clearly going that way. 500 px/s is well above the 50 px/s
/// ([kMinFlingVelocity]) at which Flutter starts calling a release a fling, and
/// below a casual flick (about 800 px/s and up), so a hesitant release does
/// not advance.
@internal
const double kBubblesAdvanceVelocity = 500;

/// The distance, in logical px, a sheet can be dragged past its bounds, however
/// far the finger goes: the rubber band never exceeds this.
///
/// The band is the iOS formula `d * (1 - 1 / (x * c / d + 1))` for a raw
/// overdrag `x`, so it starts at slope `c` and flattens towards `d`: 100 px of
/// finger travel shows about 38 px, 300 px about 70 px, and it never stops
/// responding (no hard wall, unlike smooth_sheets' own bouncing physics).
@internal
const double kBubblesRubberBandLimit = 120;

/// The initial slope of the rubber band: how much of the first pixels of an
/// overdrag the sheet follows. 0.55 is iOS's constant for scroll views.
@internal
const double kBubblesRubberBandStiffness = 0.55;

/// A [SheetPhysics] with an iOS-style rubber band at the edges and a
/// velocity-seeded settle.
///
/// smooth_sheets' `BouncingSheetPhysics` hard-stops an overdrag at
/// `bounceExtent` and caps the release velocity at `bounceExtent / resistance *
/// 200` (533 px/s here), so a hard fling and a gentle one settled identically.
/// This one never hard-stops, and hands the real release velocity to the
/// spring, limited only so that it cannot throw the sheet past its detent (see
/// [kBubblesMaxLandingVelocity]).
@internal
class BubblesSheetPhysics extends SheetPhysics with SheetPhysicsMixin {
  const BubblesSheetPhysics();

  @override
  SpringDescription get spring => kBubblesSnapSpring;

  /// Zero, as in smooth_sheets' `BouncingSheetPhysics`.
  ///
  /// `SheetPhysicsMixin` clips an offset that leaves the bounds and ends the
  /// ballistic animation on the spot (`BallisticSheetActivity` does the
  /// clipping with this value), so the settle spring could never carry a sheet
  /// past its detent, and a sheet at its top detent could not stretch past it
  /// either. The rubber band in [applyPhysicsToOffset] is what limits the drag.
  @override
  double computeOverflow(double delta, SheetMetrics metrics) => 0;

  @override
  double applyPhysicsToOffset(double delta, SheetMetrics metrics) {
    final min = metrics.minOffset;
    final max = metrics.maxOffset;
    final current = metrics.offset;

    // Stateless: undo the band on where the sheet is now to get the finger's
    // (raw) position, move it by the delta, and apply the band again. Moving
    // back towards the bounds from an overdrag goes through the same inverse,
    // so the sheet retraces the band instead of jumping.
    final double raw;
    if (current > max) {
      raw = max + _unband(current - max);
    } else if (current < min) {
      raw = min - _unband(min - current);
    } else {
      raw = current;
    }
    final target = raw + delta;
    final double shown;
    if (target > max) {
      shown = max + _band(target - max);
    } else if (target < min) {
      shown = min - _band(min - target);
    } else {
      shown = target;
    }
    return shown - current;
  }

  @override
  Simulation? createBallisticSimulation(double velocity, SheetMetrics metrics, SheetSnapGrid snapGrid) {
    final snap = snapGrid.getSnapOffset(metrics, metrics.offset, velocity).resolve(metrics);
    final distance = snap - metrics.offset;
    if (distance.abs() < 0.5 / metrics.devicePixelRatio) return null;

    // Flinging up an over-dragged sheet, or down an under-dragged one, would
    // seed the spring against its own destination; smooth_sheets zeroes that
    // too, since it makes the motion unstable.
    //
    // Otherwise the real release velocity, but no more than the spring can
    // absorb without flying past the detent: it takes the spring's decay rate
    // (damping / 2 mass, 17 s^-1 here) times the distance left to burn off a
    // velocity before the target, and [kBubblesMaxLandingVelocity] is what may
    // still be left on arrival.
    final limit = spring.damping / (2 * spring.mass) * distance.abs() + kBubblesMaxLandingVelocity;
    final seed = velocity.sign == distance.sign ? velocity.clamp(-limit, limit) : 0.0;
    return ScrollSpringSimulation(spring, metrics.offset, snap, seed);
  }

  /// The displayed overdrag for a raw one.
  static double _band(double raw) {
    const d = kBubblesRubberBandLimit;
    return d * (1 - 1 / (raw * kBubblesRubberBandStiffness / d + 1));
  }

  /// The raw overdrag that [_band] displays as [shown].
  static double _unband(double shown) {
    const d = kBubblesRubberBandLimit;
    // Float error must not push the divisor to zero or below.
    final clamped = math.min(shown, d * 0.999);
    return d / kBubblesRubberBandStiffness * clamped / (d - clamped);
  }
}

/// Snap targets that read the release as a throw, not just a position.
///
/// smooth_sheets' own grid picks the neighbour of the nearest detent for any
/// fling, however slow, and never one further out. This one projects the
/// release ([kBubblesProjection]) so a hard throw can pass the adjacent detent,
/// and lets a quick flick that falls short of halfway still advance
/// ([kBubblesAdvanceVelocity]).
@internal
class BubblesMomentumSnapGrid implements SheetSnapGrid {
  const BubblesMomentumSnapGrid({required this.snaps});

  final List<SheetOffset> snaps;

  @override
  SheetOffset getSnapOffset(ViewportLayout layout, double offset, double velocity) {
    assert(snaps.isNotEmpty, 'A sheet needs at least one detent.');
    final stops = [for (final snap in snaps) (snap, snap.resolve(layout))]..sort((a, b) => a.$2.compareTo(b.$2));
    if (offset < stops.first.$2) return stops.first.$1;
    if (offset > stops.last.$2) return stops.last.$1;
    if (velocity.abs() < kMinFlingVelocity) return _nearest(stops, offset);

    var target = _nearest(stops, offset + velocity * kBubblesProjection);
    if (velocity.abs() >= kBubblesAdvanceVelocity) {
      // A flick that is clearly going somewhere moves at least one detent in
      // its direction, even if it did not reach halfway.
      final px = target.resolve(layout);
      final notAhead = velocity > 0 ? px <= offset + 0.5 : px >= offset - 0.5;
      if (notAhead) {
        final ahead = velocity > 0
            ? stops.where((s) => s.$2 > offset + 0.5).firstOrNull
            : stops.where((s) => s.$2 < offset - 0.5).lastOrNull;
        if (ahead != null) target = ahead.$1;
      }
    }
    return target;
  }

  SheetOffset _nearest(List<(SheetOffset, double)> stops, double position) {
    var best = stops.first;
    for (final stop in stops) {
      if ((stop.$2 - position).abs() < (best.$2 - position).abs()) best = stop;
    }
    return best.$1;
  }

  @override
  (SheetOffset, SheetOffset) getBoundaries(ViewportLayout layout) {
    assert(snaps.isNotEmpty, 'A sheet needs at least one detent.');
    var min = snaps.first;
    var max = snaps.first;
    var resolvedMin = min.resolve(layout);
    var resolvedMax = resolvedMin;
    for (final snap in snaps.skip(1)) {
      final resolved = snap.resolve(layout);
      if (resolved < resolvedMin) {
        min = snap;
        resolvedMin = resolved;
      } else if (resolved > resolvedMax) {
        max = snap;
        resolvedMax = resolved;
      }
    }
    return (min, max);
  }
}
