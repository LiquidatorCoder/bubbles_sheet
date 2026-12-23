import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// A sheet with a `fit` detent lays its content out at one width while the
/// floating inset follows its height. When the width followed the inset, every
/// frame of a height animation in the body laid it out at a new width, and
/// `AnimatedSize` starts again whenever its child's size changes.
void main() {
  const screen = Size(400, 800);
  const inset = 16.0;
  const body = Key('body');

  tearDown(BubblesDeviceCornerRadius.resetForTesting);

  Future<void> open(
    WidgetTester tester,
    WidgetBuilder builder, {
    List<BubblesSheetDetent>? detents,
  }) async {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = screen;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => detents == null
                  ? showBubblesSheet<void>(context, title: 'Steady', builder: builder)
                  : showBubblesSheet<void>(context, title: 'Steady', detents: detents, builder: builder),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  RRect painted(WidgetTester tester) {
    final render = tester.renderObject<RenderClipRRect>(
      find
          .descendant(
            of: find.byType(Sheet),
            matching: find.byWidgetPredicate(
              (w) => w is ClipRRect && w.clipper.runtimeType.toString() == '_SurfaceClipper',
            ),
          )
          .first,
    );
    return render.clipper!.getClip(render.size).shift(render.localToGlobal(Offset.zero));
  }

  for (final (label, detents) in [
    ('fit', const [BubblesSheetDetent.fit]),
    ('fit and large', const [BubblesSheetDetent.fit, BubblesSheetDetent.large]),
  ]) {
    testWidgets('a height animation in a $label sheet finishes on time while the inset follows it', (tester) async {
      final height = ValueNotifier<double>(200);
      addTearDown(height.dispose);
      await open(
        tester,
        (_) => ValueListenableBuilder<double>(
          valueListenable: height,
          builder: (_, value, _) => AnimatedSize(
            duration: const Duration(milliseconds: 220),
            child: SizedBox(key: body, width: double.infinity, height: value),
          ),
        ),
        detents: detents,
      );
      double shown() => tester.getSize(find.byType(AnimatedSize)).height;

      for (final target in [600.0, 200.0]) {
        height.value = target;
        await tester.pump();
        final widths = <double>{};
        final lefts = <double>[];
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          widths.add(tester.getSize(find.byKey(body)).width);
          lefts.add(painted(tester).left);
        }
        expect(shown(), target);
        expect(widths, {screen.width - 2 * inset});
        expect(lefts.toSet().length, greaterThan(5), reason: 'the painted inset still follows the height: $lefts');
        await tester.pumpAndSettle();
      }
      expect(painted(tester).left, inset);
      expect(painted(tester).right, screen.width - inset);
    });
  }

  testWidgets('the content keeps its width when the sheet is dragged to large', (tester) async {
    await open(
      tester,
      (_) => const SizedBox(key: body, width: double.infinity, height: 200),
      detents: const [BubblesSheetDetent.fit, BubblesSheetDetent.large],
    );
    final floating = tester.getRect(find.byKey(body));
    await tester.drag(find.text('Steady'), const Offset(0, -500));
    await tester.pumpAndSettle();
    final large = tester.getRect(find.byKey(body));
    expect((large.left, large.right), (floating.left, floating.right));
    expect(painted(tester).left, 0);
    expect(painted(tester).right, screen.width);
  });

  testWidgets('a floating sheet leaves its side margins to the barrier', (tester) async {
    await open(tester, (_) => const SizedBox(key: body, width: double.infinity, height: 200));
    final sheet = painted(tester);
    expect(sheet.left, inset);
    await tester.tapAt(Offset(inset / 2, sheet.top + sheet.height / 2));
    await tester.pumpAndSettle();
    expect(find.byKey(body), findsNothing);
  });

  testWidgets('a flush sheet takes touches up to the screen edge', (tester) async {
    await open(tester, (_) => const SizedBox(key: body, width: double.infinity, height: 900));
    expect(painted(tester).left, 0);
    final edge = Offset(inset / 2, painted(tester).top + 60);

    await tester.tapAt(edge);
    await tester.pumpAndSettle();
    expect(find.byKey(body), findsOneWidget);

    final gesture = await tester.startGesture(edge);
    for (var i = 0; i < 5; i++) {
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(painted(tester).top, greaterThan(edge.dy));
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('empty surface below short content does not dismiss a large sheet', (tester) async {
    await open(
      tester,
      (_) => const SizedBox(key: body, width: double.infinity, height: 200),
      detents: const [BubblesSheetDetent.fit, BubblesSheetDetent.large],
    );
    await tester.drag(find.text('Steady'), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tapAt(Offset(screen.width / 2, screen.height - 40));
    await tester.pumpAndSettle();
    expect(find.byKey(body), findsOneWidget);
  });

  testWidgets('a sheet without a fit detent still gives its content the full width at large', (tester) async {
    await open(
      tester,
      (_) => const SizedBox.expand(key: body),
      detents: const [BubblesSheetDetent.medium, BubblesSheetDetent.large],
    );
    expect(tester.getSize(find.byKey(body)).width, screen.width - 2 * inset);
    await tester.drag(find.text('Steady'), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(body)).width, screen.width);
  });
}
