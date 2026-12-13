import 'dart:async';

import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// How the finger leaves the glass.
enum Release { pause, flickUp, flickDown }

/// Pins that a sheet pulled past its top detent by dragging its scrollable
/// content (not the title) springs back to the detent promptly after release,
/// instead of hanging displaced and creeping home over seconds. The content's
/// own scroll simulation must not be what settles the overdrag.
void main() {
  const screen = Size(400, 800);
  const stepMs = 10;

  tearDown(BubblesDeviceCornerRadius.resetForTesting);

  /// Opens a sheet titled 'Sheet' whose body is a ListView of [items] tiles;
  /// the last tile is a button that bumps [taps].
  Future<ValueNotifier<int>> open(
    WidgetTester tester, {
    required int items,
    List<BubblesSheetDetent> detents = const [BubblesSheetDetent.large],
    TargetPlatform platform = TargetPlatform.iOS,
    bool shrinkWrap = false,
  }) async {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = screen;
    addTearDown(
      () => tester.view
        ..resetPhysicalSize()
        ..resetDevicePixelRatio(),
    );

    final taps = ValueNotifier<int>(0);
    addTearDown(taps.dispose);
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        // iOS, where the content's own physics bounce and the sheet is pulled past its detent.
        theme: ThemeData(platform: platform),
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
        detents: detents,
        builder: (_) => ListView(
          shrinkWrap: shrinkWrap,
          children: [
            for (var i = 0; i < items - 1; i++) ListTile(title: Text('Item $i')),
            ListTile(title: const Text('Action'), onTap: () => taps.value++),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    return taps;
  }

  double titleTop(WidgetTester tester) => tester.getTopLeft(find.text('Sheet')).dy;

  /// Drags [dys] (one entry per 10 ms) from the centre of [from], returning the
  /// gesture still down and the time of the last event.
  Future<({TestGesture gesture, int elapsedMs})> dragFrom(WidgetTester tester, Finder from, List<double> dys) async {
    final gesture = await tester.startGesture(tester.getCenter(from));
    var elapsed = 0;
    for (final dy in dys) {
      await tester.pump(const Duration(milliseconds: stepMs));
      elapsed += stepMs;
      await gesture.moveBy(Offset(0, dy), timeStamp: Duration(milliseconds: elapsed));
    }
    return (gesture: gesture, elapsedMs: elapsed);
  }

  /// Pumps 3 s in 10 ms steps after release and returns the sheet's offset from
  /// [rest] (positive = still pulled up past the detent) at each checkpoint.
  Future<Map<int, double>> trace(WidgetTester tester, double rest) async {
    final samples = <int, double>{0: rest - titleTop(tester)};
    for (var ms = stepMs; ms <= 3000; ms += stepMs) {
      await tester.pump(const Duration(milliseconds: stepMs));
      if (const {200, 500, 1000, 3000}.contains(ms)) samples[ms] = rest - titleTop(tester);
    }
    return samples;
  }

  // Content short enough to fit, so the list itself has nothing to scroll and the
  // finger's whole travel pulls the sheet. (A long list scrolled to its end does
  // not pull the sheet at all: `onlyFromTop` keeps the drag with the content.)
  final bodies = <String, ({TargetPlatform platform, List<BubblesSheetDetent> detents})>{
    'android, large only': (platform: TargetPlatform.android, detents: const [BubblesSheetDetent.large]),
    'ios, large only': (platform: TargetPlatform.iOS, detents: const [BubblesSheetDetent.large]),
    'android, fit and large': (
      platform: TargetPlatform.android,
      detents: const [BubblesSheetDetent.fit, BubblesSheetDetent.large],
    ),
  };

  for (final entry in bodies.entries) {
    for (final release in Release.values) {
      testWidgets('content pulled past the top detent springs back within 1 s: ${entry.key}, ${release.name}', (
        tester,
      ) async {
        final multi = entry.value.detents.length > 1;
        final taps = await open(
          tester,
          items: 3,
          platform: entry.value.platform,
          detents: entry.value.detents,
          shrinkWrap: multi,
        );
        if (multi) {
          // Lift the sheet from its fit detent to large by its title first.
          final lift = await dragFrom(tester, find.text('Sheet'), List.filled(40, -10.0));
          await lift.gesture.up(timeStamp: Duration(milliseconds: lift.elapsedMs));
          await tester.pumpAndSettle();
        }
        final rest = titleTop(tester);

        // The finger lands on a list item, never the title.
        final dys = switch (release) {
          Release.pause => List.filled(25, -10.0), // 250 px, then 320 ms still
          Release.flickUp => List.filled(21, -12.0), // ~1200 px/s, lifted at speed
          Release.flickDown => [...List.filled(25, -10.0), ...List.filled(4, 12.0)], // turns back, lifted moving down
        };
        final drag = await dragFrom(tester, find.text('Item 0'), dys);
        expect(rest - titleTop(tester), greaterThan(10), reason: 'the sheet must be pulled past its detent');

        var upAt = drag.elapsedMs;
        if (release == Release.pause) {
          await tester.pump(const Duration(milliseconds: 320));
          upAt += 320;
        }
        await drag.gesture.up(timeStamp: Duration(milliseconds: upAt));

        final samples = await trace(tester, rest);
        expect(
          samples[1000]!.abs(),
          lessThanOrEqualTo(1),
          reason: 'sheet offset (px above the detent) by ms after release: $samples',
        );

        await tester.pumpAndSettle();
        expect(titleTop(tester), moreOrLessEquals(rest, epsilon: 1), reason: 'stays at the detent: $samples');

        await tester.tap(find.text('Action'));
        await tester.pump();
        expect(taps.value, 1, reason: 'a button in the content is hit-testable after the settle');
      });
    }
  }

  testWidgets('list flung into its end springs the sheet back within 1 s of its peak: android, large only', (
    tester,
  ) async {
    final taps = await open(tester, items: 25, platform: TargetPlatform.android);
    final rest = titleTop(tester);

    // A fast upward fling from a tile: the list runs to its end and the leftover
    // of its ballistic pulls the sheet past the detent.
    await tester.fling(find.text('Item 5'), const Offset(0, -300), 8000);

    final samples = <int, double>{};
    var peak = 0.0;
    var peakAt = 0;
    for (var ms = 0; ms <= 6000; ms += stepMs) {
      final offset = rest - titleTop(tester);
      samples[ms] = offset;
      if (offset > peak) {
        peak = offset;
        peakAt = ms;
      }
      await tester.pump(const Duration(milliseconds: stepMs));
    }
    expect(peak, greaterThan(1), reason: 'the fling must carry the sheet past its detent: $samples');
    expect(
      samples[peakAt + 1000]!.abs(),
      lessThanOrEqualTo(1),
      reason: 'sheet offset (px above the detent) peaked at $peakAt ms: ${samples[peakAt + 1000]} at +1 s; $samples',
    );

    await tester.pumpAndSettle();
    expect(titleTop(tester), moreOrLessEquals(rest, epsilon: 1));

    // The list is at its end, so the bottom-most tile is the action button.
    await tester.tap(find.text('Action'));
    await tester.pump();
    expect(taps.value, 1, reason: 'a button in the content is hit-testable after the settle');
  });

  testWidgets('control: dragging the title past the top detent springs back within 1 s', (tester) async {
    await open(tester, items: 3);
    final rest = titleTop(tester);

    final drag = await dragFrom(tester, find.text('Sheet'), List.filled(25, -10.0));
    expect(rest - titleTop(tester), greaterThan(10));
    await tester.pump(const Duration(milliseconds: 320));
    await drag.gesture.up(timeStamp: Duration(milliseconds: drag.elapsedMs + 320));

    final samples = await trace(tester, rest);
    expect(samples[1000]!.abs(), lessThanOrEqualTo(1), reason: 'offsets by ms: $samples');
  });
}
