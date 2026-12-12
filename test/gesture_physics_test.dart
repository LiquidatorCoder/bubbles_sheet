import 'dart:async';

import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pins how a sheet moves under and after a finger: a rubber band at the edges
/// instead of a wall, a release that hands its real velocity to the settle, a
/// fling that can pass the adjacent detent, a bounce only after a drag, and a
/// swipe-to-dismiss that leaves at the finger's speed.
void main() {
  const screen = Size(400, 800);
  const stepMs = 10;

  tearDown(BubblesDeviceCornerRadius.resetForTesting);

  /// Opens a fresh sheet titled 'Sheet' (replacing any earlier app in the test).
  Future<ValueNotifier<bool>> open(
    WidgetTester tester, {
    List<BubblesSheetDetent> detents = const [BubblesSheetDetent.fit, BubblesSheetDetent.large],
    bool swipeDismissible = true,
  }) async {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = screen;
    addTearDown(
      () => tester.view
        ..resetPhysicalSize()
        ..resetDevicePixelRatio(),
    );

    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              ctx = context;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    final done = ValueNotifier<bool>(false);
    addTearDown(done.dispose);
    unawaited(
      showBubblesSheet<void>(
        ctx,
        title: 'Sheet',
        detents: detents,
        swipeDismissible: swipeDismissible,
        builder: (_) => const SizedBox(height: 200, width: double.infinity),
      ).then((_) => done.value = true),
    );
    await tester.pumpAndSettle();
    return done;
  }

  double titleTop(WidgetTester tester) => tester.getTopLeft(find.text('Sheet')).dy;

  /// The rounded rect the sheet's surface paints and clips to, in global
  /// coordinates.
  RRect surfaceClip(WidgetTester tester) {
    final surface = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_BubblesSheetSurface');
    final clip = find.descendant(of: surface, matching: find.byType(ClipRRect)).first;
    final render = tester.renderObject<RenderClipRRect>(clip);
    final local = render.clipper!.getClip(render.size);
    return local.shift(render.localToGlobal(Offset.zero));
  }

  /// Puts a finger on the title and moves it by one entry of [dys] every 10 ms
  /// (frames in between, timestamped so Flutter measures a velocity), calling
  /// [onStep] with the title's top after each. Returns the gesture, still down;
  /// [elapsedMs] is when the next event lands.
  Future<({TestGesture gesture, int elapsedMs})> move(
    WidgetTester tester,
    List<double> dys, {
    void Function(double top)? onStep,
  }) async {
    final gesture = await tester.startGesture(tester.getCenter(find.text('Sheet')));
    var elapsed = 0;
    for (final dy in dys) {
      await tester.pump(const Duration(milliseconds: stepMs));
      elapsed += stepMs;
      await gesture.moveBy(Offset(0, dy), timeStamp: Duration(milliseconds: elapsed));
      onStep?.call(titleTop(tester));
    }
    return (gesture: gesture, elapsedMs: elapsed);
  }

  /// Holds the finger still for [ms] (so it reads as stopped), then lifts it.
  Future<void> releaseAfterPause(WidgetTester tester, ({TestGesture gesture, int elapsedMs}) drag, int ms) async {
    await tester.pump(Duration(milliseconds: ms));
    await drag.gesture.up(timeStamp: Duration(milliseconds: drag.elapsedMs + ms));
  }

  /// A drag of [distance] px (up is negative) at [velocity] px/s, lifted
  /// straight away. Returns nothing; the sheet is left settling.
  Future<void> fling(WidgetTester tester, {required double distance, required double velocity}) async {
    final steps = (distance.abs() / (velocity * stepMs / 1000)).round();
    final drag = await move(tester, List.filled(steps, distance / steps));
    await drag.gesture.up(timeStamp: Duration(milliseconds: drag.elapsedMs));
  }

  testWidgets('dragging past the top detent stretches with growing resistance and springs back', (tester) async {
    await open(tester);
    await fling(tester, distance: -400, velocity: 800);
    await tester.pumpAndSettle();
    final large = titleTop(tester);

    // 30 steps of 10 px: 300 px of finger travel past a sheet already at large.
    final tops = <double>[];
    final drag = await move(tester, List.filled(30, -10.0), onStep: tops.add);
    final past = [for (final top in tops) large - top];

    expect(past[14], inExclusiveRange(15, 100), reason: 'at 150 px of finger the band still follows: $past');
    expect(past.last, inExclusiveRange(30, 120), reason: 'at 300 px the band has flattened out: $past');
    expect(past.last, lessThan(300 * 0.55), reason: 'with resistance, not 1:1: $past');
    // Never a wall: every further step of the finger still moves the sheet.
    for (var i = 1; i < past.length; i++) {
      expect(past[i], greaterThan(past[i - 1] + 0.05), reason: 'step $i stalled: $past');
    }
    // Resistance grows: each step is worth less than the one before.
    expect(past[29] - past[28], lessThan(past[1] - past[0]));

    await releaseAfterPause(tester, drag, 200);
    await tester.pumpAndSettle();
    expect(titleTop(tester), moreOrLessEquals(large, epsilon: 1));
  });

  testWidgets('a fit-only sheet rubber-bands, keeps its bottom edge and returns', (tester) async {
    await open(tester, detents: const [BubblesSheetDetent.fit]);
    final rest = titleTop(tester);
    final restBottom = surfaceClip(tester).bottom;

    final drag = await move(tester, List.filled(30, -10.0));
    final lifted = rest - titleTop(tester);
    expect(lifted, inExclusiveRange(30, 120));
    expect(
      surfaceClip(tester).bottom,
      moreOrLessEquals(restBottom, epsilon: 2),
      reason: 'the surface must stretch up from a fixed bottom edge, not lift off and expose the barrier',
    );

    await releaseAfterPause(tester, drag, 200);
    await tester.pumpAndSettle();
    expect(titleTop(tester), moreOrLessEquals(rest, epsilon: 1));
    expect(surfaceClip(tester).bottom, moreOrLessEquals(restBottom, epsilon: 0.5));
  });

  testWidgets('a sheet that cannot be swiped away rubber-bands below its lowest detent and returns', (tester) async {
    final done = await open(tester, swipeDismissible: false);
    final rest = titleTop(tester);

    final tops = <double>[];
    final drag = await move(tester, List.filled(30, 10.0), onStep: tops.add);
    final sunk = [for (final top in tops) top - rest];
    expect(sunk.last, inExclusiveRange(30, 120), reason: '$sunk');
    for (var i = 1; i < sunk.length; i++) {
      expect(sunk[i], greaterThan(sunk[i - 1] + 0.05), reason: 'step $i stalled: $sunk');
    }

    await releaseAfterPause(tester, drag, 200);
    await tester.pumpAndSettle();
    expect(titleTop(tester), moreOrLessEquals(rest, epsilon: 1));
    expect(done.value, isFalse);
  });

  group('momentum', () {
    const threeDetents = [BubblesSheetDetent.fit, BubblesSheetDetent.medium, BubblesSheetDetent.large];

    Future<double> topAfter(
      WidgetTester tester, {
      required Future<void> Function() gesture,
      List<BubblesSheetDetent> detents = threeDetents,
    }) async {
      await open(tester, detents: detents);
      await gesture();
      await tester.pumpAndSettle();
      return titleTop(tester);
    }

    testWidgets('a hard fling from fit passes medium and lands on large', (tester) async {
      final fit = await topAfter(tester, gesture: () async {});
      final large = await topAfter(
        tester,
        gesture: () async {
          // A slow drag to the top: released at rest, it settles on large.
          final drag = await move(tester, List.filled(60, -10.0));
          await releaseAfterPause(tester, drag, 200);
        },
      );
      final medium = await topAfter(
        tester,
        gesture: () async {
          final drag = await move(tester, List.filled(15, -10.0));
          await releaseAfterPause(tester, drag, 200);
        },
      );
      expect(large, lessThan(medium));
      expect(medium, lessThan(fit));

      final flung = await topAfter(tester, gesture: () => fling(tester, distance: -100, velocity: 2000));
      expect(flung, moreOrLessEquals(large, epsilon: 1), reason: 'medium is at $medium, fit at $fit');
    });

    testWidgets('a quick short flick still advances one detent, a hesitant one does not', (tester) async {
      final fit = await topAfter(tester, gesture: () async {});
      final medium = await topAfter(
        tester,
        gesture: () async {
          final drag = await move(tester, List.filled(15, -10.0));
          await releaseAfterPause(tester, drag, 200);
        },
      );

      // 40 px at 800 px/s: far short of halfway, but clearly going up.
      final quick = await topAfter(tester, gesture: () => fling(tester, distance: -40, velocity: 800));
      expect(quick, moreOrLessEquals(medium, epsilon: 1));

      // 20 px at ~150 px/s: not a throw.
      final hesitant = await topAfter(tester, gesture: () => fling(tester, distance: -20, velocity: 150));
      expect(hesitant, moreOrLessEquals(fit, epsilon: 1));
    });

    testWidgets('a slow, short drag that does not reach halfway snaps back', (tester) async {
      final fit = await topAfter(tester, gesture: () async {});
      final back = await topAfter(
        tester,
        gesture: () async {
          final drag = await move(tester, List.filled(6, -10.0));
          await releaseAfterPause(tester, drag, 200);
        },
      );
      expect(back, moreOrLessEquals(fit, epsilon: 1));
    });
  });

  testWidgets('the release velocity seeds the settle: a harder fling covers more in the first frames', (tester) async {
    Future<double> firstFramesTravel(double velocity) async {
      await open(tester);
      final steps = (60 / (velocity * stepMs / 1000)).round();
      final drag = await move(tester, List.filled(steps, -60.0 / steps));
      final atRelease = titleTop(tester);
      await drag.gesture.up(timeStamp: Duration(milliseconds: drag.elapsedMs));
      // The first frame of the animation is at time zero.
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      return atRelease - titleTop(tester);
    }

    final slow = await firstFramesTravel(1000);
    final fast = await firstFramesTravel(3000);
    // smooth_sheets' own physics capped the seed at 533 px/s, which would make
    // these identical.
    expect(fast, greaterThan(slow + 15), reason: 'slow $slow px, fast $fast px');
  });

  testWidgets('a hard throw released almost at the top detent bounces slightly, not off the screen', (tester) async {
    await open(tester);
    final fit = titleTop(tester);
    // Settle on large once to learn where it is.
    await fling(tester, distance: -400, velocity: 800);
    await tester.pumpAndSettle();
    final large = titleTop(tester);
    await open(tester);

    // 4000 px/s, released about 10 px short of large: nothing left to burn the
    // speed off in, so a spring seeded with all of it flew about 65 px past.
    await fling(tester, distance: -(fit - large - 10), velocity: 4000);
    var highest = titleTop(tester);
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      highest = highest < titleTop(tester) ? highest : titleTop(tester);
    }
    expect(highest, lessThan(large), reason: 'a throw bounces past the detent');
    expect(highest, greaterThan(large - 20), reason: 'but only slightly: large is at $large, it reached $highest');
    expect(titleTop(tester), moreOrLessEquals(large, epsilon: 1));
  });

  group('no bounce unless a finger threw the sheet', () {
    testWidgets('opening and closing by button never overshoots, and the exit is faster', (tester) async {
      late BuildContext ctx;
      tester.view
        ..devicePixelRatio = 1.0
        ..physicalSize = screen;
      addTearDown(
        () => tester.view
          ..resetPhysicalSize()
          ..resetDevicePixelRatio(),
      );
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ctx = context;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
      unawaited(
        showBubblesSheet<void>(
          ctx,
          title: 'Sheet',
          builder: (_) => const SizedBox(height: 200, width: double.infinity),
        ),
      );

      // Entrance: the title only ever moves up, and ends where it rests.
      final enterTops = <double>[];
      var enterMs = 0;
      await tester.pump();
      while (tester.binding.hasScheduledFrame && enterMs < 2000) {
        await tester.pump(const Duration(milliseconds: 16));
        enterMs += 16;
        enterTops.add(titleTop(tester));
      }
      final rest = enterTops.last;
      expect(enterTops.reduce((a, b) => a < b ? a : b), greaterThanOrEqualTo(rest - 0.5), reason: '$enterTops');
      for (var i = 1; i < enterTops.length; i++) {
        expect(enterTops[i], lessThanOrEqualTo(enterTops[i - 1] + 0.01), reason: 'entrance is monotonic: $enterTops');
      }
      // The iOS sheet spring is front-loaded: well over half the way in by a third of the time.
      final third = enterTops[(enterTops.length / 3).floor() - 1];
      expect((screen.height - third) / (screen.height - rest), greaterThan(0.5), reason: '$enterTops');

      // Exit through the barrier: the title only ever moves down.
      await tester.tapAt(const Offset(200, 40));
      final exitTops = <double>[];
      var exitMs = 0;
      await tester.pump();
      while (find.text('Sheet').evaluate().isNotEmpty && exitMs < 2000) {
        await tester.pump(const Duration(milliseconds: 16));
        exitMs += 16;
        if (find.text('Sheet').evaluate().isNotEmpty) exitTops.add(titleTop(tester));
      }
      expect(exitTops.first, greaterThanOrEqualTo(rest - 0.01));
      for (var i = 1; i < exitTops.length; i++) {
        expect(exitTops[i], greaterThanOrEqualTo(exitTops[i - 1] - 0.01), reason: 'exit is monotonic: $exitTops');
      }
      // Leaves fast off the line: over half the distance gone after a third of the time.
      final exitThird = exitTops[(exitMs / 16 / 3).floor() - 1];
      expect((exitThird - rest) / (screen.height - rest), greaterThan(0.5), reason: '$exitTops');

      expect(exitMs, lessThanOrEqualTo(560), reason: 'exit took ${exitMs}ms');
      expect(enterMs, greaterThanOrEqualTo(480), reason: 'entrance took ${enterMs}ms');
      expect(exitMs, lessThan(enterMs));
    });
  });

  group('swipe to dismiss hands the finger speed to the exit', () {
    /// Drags down by 60 px at [velocity] px/s from fit, lifts, and returns how
    /// many 16 ms frames until the sheet is gone.
    Future<int> framesToLeave(WidgetTester tester, double velocity) async {
      final done = await open(tester);
      final steps = (60 / (velocity * stepMs / 1000)).round();
      final drag = await move(tester, List.filled(steps, 60.0 / steps));
      await drag.gesture.up(timeStamp: Duration(milliseconds: drag.elapsedMs));
      var frames = 0;
      while (find.text('Sheet').evaluate().isNotEmpty && frames < 100) {
        await tester.pump(const Duration(milliseconds: 16));
        frames++;
      }
      await tester.pumpAndSettle();
      expect(done.value, isTrue, reason: 'a release at $velocity px/s should dismiss');
      return frames;
    }

    testWidgets('a harder throw leaves sooner, and both finish', (tester) async {
      final soft = await framesToLeave(tester, 600);
      final hard = await framesToLeave(tester, 2000);
      expect(hard, lessThan(soft), reason: 'soft $soft frames, hard $hard frames');
      expect(soft * 16, lessThanOrEqualTo(400));
    });

    testWidgets('a pull that is not dismissed returns without restarting', (tester) async {
      final done = await open(tester);
      final rest = titleTop(tester);
      // 40 px down, then held: released at rest, under the threshold.
      final drag = await move(tester, List.filled(4, 10.0));
      final pulled = titleTop(tester);
      expect(pulled, greaterThan(rest + 20), reason: 'the drag must have pulled the sheet down');
      await releaseAfterPause(tester, drag, 200);
      await tester.pumpAndSettle();
      expect(done.value, isFalse);
      expect(titleTop(tester), moreOrLessEquals(rest, epsilon: 1));
    });
  });
}
