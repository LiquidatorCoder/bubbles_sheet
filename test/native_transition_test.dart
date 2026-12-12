import 'dart:math' as math;

import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pins a button, barrier or back driven open and close to UIKit's, frame by
/// frame.
///
/// Measured on iOS 26.5 (`sheetPresentationController`, 60 fps recordings of the
/// sheet's top edge): a present is a critically damped spring from rest with
/// omega 18.4 s^-1, a dismiss one with damping ratio 1.04 and omega 19.2 s^-1;
/// both travel the sheet's own distance to the bottom of the screen, and the
/// backdrop's opacity is linear in the sheet's position.
///
/// The curves below are the closed forms of those two springs, written out here
/// rather than taken from the route's own `SpringSimulation`, so the test does
/// not agree with the code by construction.
void main() {
  const screen = Size(400, 800);
  const frame = Duration(milliseconds: 16);
  const barrierAlpha = 0x33 / 255;

  tearDown(BubblesDeviceCornerRadius.resetForTesting);

  /// The fraction of the way in at [t] seconds: `1 - (1 + wt) e^(-wt)`.
  double presented(double t) {
    const omega = 18.4;
    return 1 - (1 + omega * t) * math.exp(-omega * t);
  }

  /// The fraction of the way in at [t] seconds of a dismiss: an overdamped
  /// spring from 1 to 0 at rest, `(r2 e^(r1 t) - r1 e^(r2 t)) / (r2 - r1)`.
  double dismissed(double t) {
    const omega = 19.2;
    const ratio = 1.04;
    final root = math.sqrt(ratio * ratio - 1);
    final r1 = -omega * (ratio - root);
    final r2 = -omega * (ratio + root);
    return (r2 * math.exp(r1 * t) - r1 * math.exp(r2 * t)) / (r2 - r1);
  }

  void sizeView(WidgetTester tester) {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = screen;
    addTearDown(
      () => tester.view
        ..resetViewInsets()
        ..resetPhysicalSize()
        ..resetDevicePixelRatio(),
    );
  }

  /// The sheet's opacity-over-max: how far in the barrier thinks the sheet is.
  double barrierProgress(WidgetTester tester) {
    final alphas = tester
        .widgetList<ModalBarrier>(find.byType(ModalBarrier))
        .map((barrier) => barrier.color?.a)
        .whereType<double>();
    return (alphas.isEmpty ? 0 : alphas.reduce(math.max)) / barrierAlpha;
  }

  final scenarios = <(String, Finder, Future<void> Function(BuildContext))>[
    (
      'fit sheet',
      find.byType(Sheet, skipOffstage: false),
      (context) => showBubblesSheet<void>(
        context,
        title: 'Fit',
        builder: (_) => const SizedBox(height: 200, width: double.infinity),
      ),
    ),
    (
      'large sheet',
      find.byType(Sheet, skipOffstage: false),
      (context) => showBubblesSheet<void>(
        context,
        title: 'Large',
        detents: const [BubblesSheetDetent.large],
        builder: (_) => const SizedBox(height: 200, width: double.infinity),
      ),
    ),
    (
      'paged sheet',
      find.byType(PagedSheet, skipOffstage: false),
      (context) => showBubblesPagedSheet<void>(
        context,
        builder: (_) => const Material(
          color: Colors.transparent,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BubblesPagedSheetHeader(title: 'Paged', showClose: true),
              SizedBox(height: 160),
            ],
          ),
        ),
      ),
    ),
  ];

  for (final (name, sheet, show) in scenarios) {
    group(name, () {
      late GlobalKey<NavigatorState> nav;
      late double restTop;
      late double travel;

      Future<void> pumpHost(WidgetTester tester) async {
        sizeView(tester);
        nav = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: nav,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(onPressed: () => show(context), child: const Text('open')),
              ),
            ),
          ),
        );
      }

      /// Opens the sheet, samples the settled geometry, and closes it again so
      /// each test starts from a known `restTop` with nothing on screen.
      Future<void> measure(WidgetTester tester) async {
        await pumpHost(tester);
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        restTop = tester.getTopLeft(sheet).dy;
        travel = screen.height - restTop;
        nav.currentState!.pop();
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
      }

      testWidgets('opens on the native present spring, from the bottom of the screen', (tester) async {
        await measure(tester);
        await tester.tap(find.text('open'));
        await tester.pump();

        // The very first frame (the route is still offstage in it, which is why
        // the finders see offstage widgets): the sheet is entirely below the screen.
        expect(tester.getTopLeft(sheet).dy, closeTo(screen.height, 1));
        expect(barrierProgress(tester), closeTo(0, 0.02));

        for (var ms = 0; ms <= 700; ms += 16) {
          final expected = presented(ms / 1000);
          final top = tester.getTopLeft(sheet).dy;
          final progress = (screen.height - top) / travel;
          expect((progress - expected) * travel, closeTo(0, 1), reason: 'open at $ms ms: sheet top $top');
          expect(barrierProgress(tester), closeTo(progress, 0.02), reason: 'barrier at $ms ms');
          await tester.pump(frame);
        }
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(sheet).dy, closeTo(restTop, 0.5));
      });

      testWidgets('closes on the native dismiss spring, back to the bottom of the screen', (tester) async {
        await measure(tester);
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        nav.currentState!.pop();
        await tester.pump();

        var ms = 0;
        while (sheet.evaluate().isNotEmpty) {
          final expected = dismissed(ms / 1000);
          final top = tester.getTopLeft(sheet).dy;
          final progress = (screen.height - top) / travel;
          expect((progress - expected) * travel, closeTo(0, 1), reason: 'close at $ms ms: sheet top $top');
          expect(barrierProgress(tester), closeTo(progress, 0.02), reason: 'barrier at $ms ms');
          await tester.pump(frame);
          ms += 16;
          expect(ms, lessThan(1000), reason: 'the close spring never ended');
        }
        // 99% at 376 ms on iOS; the last pixel goes by about half a second.
        expect(ms, inInclusiveRange(320, 640));
      });
    });
  }
}
