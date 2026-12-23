import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// A sheet capped narrower than the screen is a centred floating card at every
/// detent.
void main() {
  setUp(() => BubblesDeviceCornerRadius.setValueForTesting(50));
  tearDown(BubblesDeviceCornerRadius.resetForTesting);

  Future<void> open(WidgetTester tester, void Function(BuildContext) show, {double width = 1000}) async {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = Size(width, 800);
    addTearDown(
      () => tester.view
        ..resetPhysicalSize()
        ..resetDevicePixelRatio(),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          extensions: const [BubblesSheetThemeData(metrics: BubblesSheetMetrics(maxWidth: 500))],
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(onPressed: () => show(context), child: const Text('open')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  RRect clip(WidgetTester tester) {
    final finder = find.byWidgetPredicate(
      (w) => w is ClipRRect && w.clipper.runtimeType.toString() == '_SurfaceClipper',
    );
    final render = tester.renderObject<RenderClipRRect>(finder);
    return render.clipper!.getClip(render.size).shift(render.localToGlobal(Offset.zero));
  }

  void expectFloatingCard(WidgetTester tester) {
    final shape = clip(tester);
    expect(shape.left, 250);
    expect(shape.right, 750);
    expect(shape.bottom, moreOrLessEquals(800 - 16, epsilon: 0.5));
    expect(shape.blRadiusX, moreOrLessEquals(34, epsilon: 0.5));
  }

  testWidgets('a modal sheet at large stays a centred floating card', (tester) async {
    await open(
      tester,
      (c) => showBubblesSheet<void>(
        c,
        detents: [BubblesSheetDetent.large],
        builder: (_) => const SizedBox.expand(),
      ),
    );
    expectFloatingCard(tester);
  });

  testWidgets('a fit sheet is a centred floating card with content at the full cap', (tester) async {
    await open(
      tester,
      (c) => showBubblesSheet<void>(
        c,
        builder: (_) => const SizedBox(key: Key('body'), width: double.infinity, height: 2000),
      ),
    );
    expectFloatingCard(tester);
    final body = tester.getRect(find.byKey(const Key('body')));
    expect((body.left, body.right), (250, 750));
  });

  // As painted: once the frame is over the flush has caught up.
  testWidgets('a flush fit sheet is the capped card in the very frame the window outgrows the cap', (tester) async {
    await open(
      tester,
      (c) => showBubblesSheet<void>(c, builder: (_) => const SizedBox(height: 2000)),
      width: 520,
    );
    RRect layer() => tester.layers.whereType<ClipRRectLayer>().single.clipRRect!;
    expect((layer().left, layer().right), (0, 520));

    tester.view.physicalSize = const Size(1000, 800);
    await tester.pump();
    expect((layer().left, layer().right), (250, 750));
    expect(layer().blRadiusX, 34);
    await tester.pumpAndSettle();
    expectFloatingCard(tester);
  });

  testWidgets('a tall paged sheet stays a centred floating card', (tester) async {
    await open(tester, (c) => showBubblesPagedSheet<void>(c, builder: (_) => const SizedBox(height: 2000)));
    expectFloatingCard(tester);
  });

  testWidgets('a screen narrower than the cap is unchanged', (tester) async {
    await open(
      tester,
      (c) => showBubblesSheet<void>(
        c,
        detents: [BubblesSheetDetent.large],
        builder: (_) => const SizedBox.expand(),
      ),
      width: 400,
    );
    expect(clip(tester).left, 0);
    expect(clip(tester).right, 400);
  });

  test('metrics equality and copyWith cover maxWidth', () {
    const capped = BubblesSheetMetrics(maxWidth: 500);
    expect(capped, isNot(const BubblesSheetMetrics()));
    expect(capped.copyWith(), capped);
    expect(capped.copyWith(resetMaxWidth: true), const BubblesSheetMetrics());
  });
}
