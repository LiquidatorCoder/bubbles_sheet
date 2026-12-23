import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Long labels and large text stay inside the chrome, and each button names
/// itself once.
void main() {
  const long = 'Apply every one of the forty-seven filters you picked and show the results right away please';

  void sizeView(WidgetTester tester, {double textScale = 1}) {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = const Size(375, 812);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(() {
      tester.view
        ..resetPhysicalSize()
        ..resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
  }

  Future<void> open(WidgetTester tester, void Function(BuildContext) show) async {
    await tester.pumpWidget(
      MaterialApp(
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

  Widget body(BuildContext _) => const SizedBox(height: 100);

  testWidgets('a long CTA title wraps inside the pill, which grows with the text', (tester) async {
    sizeView(tester, textScale: 3);
    await open(
      tester,
      (context) => showBubblesSheet<void>(
        context,
        primaryCta: BubblesSheetCta(title: long, icon: Icons.check, onTap: () {}),
        builder: body,
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.widget<Text>(find.text(long)).maxLines, 2);
    expect(tester.getSize(find.byType(AnimatedContainer)).height, greaterThan(56));
  });

  testWidgets('a long trailing label leaves the title room', (tester) async {
    sizeView(tester);
    await open(
      tester,
      (context) => showBubblesSheet<void>(
        context,
        title: 'Filter',
        trailingAction: BubblesSheetAction(label: long, onTap: () {}),
        builder: body,
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.text(long)).width, lessThan(375 / 3));
    expect(tester.getSize(find.text('Filter')).width, greaterThan(40));
  });

  testWidgets('header text stops scaling at 1.5, body and CTA do not', (tester) async {
    sizeView(tester, textScale: 3);
    await open(
      tester,
      (context) => showBubblesSheet<void>(
        context,
        title: 'Filter',
        trailingAction: BubblesSheetAction(label: 'Clear', onTap: () {}),
        primaryCta: BubblesSheetCta(title: 'Go', onTap: () {}),
        builder: (_) => const Text('body'),
      ),
    );
    double scaled(String text) {
      final widget = tester.widget<Text>(find.text(text));
      return (widget.textScaler ?? MediaQuery.textScalerOf(tester.element(find.text(text)))).scale(10);
    }

    expect(scaled('Filter'), 15);
    expect(scaled('Clear'), 15);
    expect(scaled('Go'), 30);
    expect(scaled('body'), 30);
  });

  testWidgets('a live CTA that returns null leaves no gap, and is built once per build', (tester) async {
    final live = ValueNotifier(false);
    addTearDown(live.dispose);
    var calls = 0;
    await open(
      tester,
      (context) => showBubblesSheet<void>(
        context,
        primaryCtaListenable: live,
        primaryCtaBuilder: (_) {
          calls++;
          return live.value ? BubblesSheetCta(title: 'Go', onTap: () {}) : null;
        },
        builder: body,
      ),
    );
    final hidden = tester.getSize(find.byType(SheetContentScaffold)).height;
    calls = 0;
    live.value = true;
    await tester.pumpAndSettle();
    expect(calls, 1);
    final ctaHeight = tester.getSize(find.byType(AnimatedContainer)).height;
    final padding = const BubblesSheetMetrics().ctaPadding.vertical;
    expect(tester.getSize(find.byType(SheetContentScaffold)).height - hidden, ctaHeight + padding);
  });

  testWidgets('CTA, live CTA and trailing action announce their label once', (tester) async {
    final handle = tester.ensureSemantics();
    final live = ValueNotifier(4);
    addTearDown(live.dispose);
    await open(
      tester,
      (context) => showBubblesSheet<void>(
        context,
        trailingAction: BubblesSheetAction(label: 'Clear', onTap: () {}),
        primaryCtaListenable: live,
        primaryCtaBuilder: (_) => BubblesSheetCta(title: 'Apply ${live.value}', onTap: () {}),
        builder: body,
      ),
    );
    expect(tester.getSemantics(find.text('Apply 4')).label, 'Apply 4');
    expect(tester.getSemantics(find.text('Clear')).label, 'Clear');

    live.value = 5;
    await tester.pumpAndSettle();
    expect(tester.getSemantics(find.text('Apply 5')).label, 'Apply 5');
    handle.dispose();
  });
}
