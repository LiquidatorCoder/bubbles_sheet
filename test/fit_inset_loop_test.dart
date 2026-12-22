import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regression for a tall fit sheet that never settled. Between the flush
/// thresholds the floating inset follows the sheet's height, so a taller sheet
/// is a wider one. A line of text that wraps at the narrow width and not at the
/// wide one then made the sheet taller, wider, shorter and narrower again, one
/// step per frame, for as long as it was open.
void main() {
  const screen = Size(400, 800);

  Future<void> open(WidgetTester tester, {required double wrapBelow, required ValueNotifier<double> height}) async {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = screen;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showBubblesSheet<void>(
                context,
                title: 'Tall',
                builder: (_) => ValueListenableBuilder<double>(
                  valueListenable: height,
                  builder: (_, height, _) => LayoutBuilder(
                    builder: (_, constraints) => SizedBox(
                      key: const Key('body'),
                      width: double.infinity,
                      height: constraints.maxWidth < wrapBelow ? height + 20 : height,
                    ),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 90; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<Set<Size>> sizesOver(WidgetTester tester, int frames) async {
    final sizes = <Size>{};
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      sizes.add(tester.getSize(find.byKey(const Key('body'))));
    }
    return sizes;
  }

  testWidgets('a tall fit sheet holds still wherever its text wraps', (tester) async {
    final height = ValueNotifier<double>(0);
    addTearDown(height.dispose);
    final restless = <String>[];
    for (var body = 400.0; body <= 660; body += 20) {
      for (var wrapBelow = 369.0; wrapBelow < 400; wrapBelow += 2) {
        height.value = body;
        await open(tester, wrapBelow: wrapBelow, height: height);
        final sizes = await sizesOver(tester, 12);
        if (sizes.length > 1) restless.add('body $body, wraps below $wrapBelow: $sizes');
        await tester.pumpWidget(const SizedBox());
      }
    }
    expect(restless, isEmpty);
  });

  for (final (label, drag) in <(String, double)>[('up', -60), ('down', 60)]) {
    testWidgets('a tall fit sheet settles after a drag $label', (tester) async {
      final height = ValueNotifier<double>(0);
      addTearDown(height.dispose);
      final restless = <String>[];
      for (var body = 400.0; body <= 640; body += 40) {
        for (var wrapBelow = 369.0; wrapBelow < 400; wrapBelow += 3) {
          height.value = body;
          await open(tester, wrapBelow: wrapBelow, height: height);
          final gesture = await tester.startGesture(tester.getCenter(find.text('Tall')));
          for (var i = 0; i < 6; i++) {
            await gesture.moveBy(Offset(0, drag / 6));
            await tester.pump(const Duration(milliseconds: 16));
          }
          final held = await sizesOver(tester, 6);
          await tester.pump(const Duration(milliseconds: 200));
          await gesture.up();
          for (var i = 0; i < 90; i++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          final settled = await sizesOver(tester, 8);
          if (held.length > 1) restless.add('held, body $body, wraps below $wrapBelow: $held');
          if (settled.length > 1) restless.add('settled, body $body, wraps below $wrapBelow: $settled');
          await tester.pumpWidget(const SizedBox());
        }
      }
      expect(restless, isEmpty);
    });
  }

  testWidgets('the inset still follows content that grows or shrinks while open', (tester) async {
    final height = ValueNotifier<double>(200);
    addTearDown(height.dispose);
    await open(tester, wrapBelow: 0, height: height);
    double width() => tester.getSize(find.byKey(const Key('body'))).width;
    expect(width(), screen.width - 32);

    height.value = 560;
    await tester.pumpAndSettle();
    expect(width(), greaterThan(385));

    height.value = 200;
    await tester.pumpAndSettle();
    expect(width(), screen.width - 32);
  });
}
