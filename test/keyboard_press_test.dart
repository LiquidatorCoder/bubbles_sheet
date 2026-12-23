import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The chrome's buttons take keyboard focus and show that they were pressed.
void main() {
  var cleared = 0;
  var applied = 0;

  Future<void> open(WidgetTester tester) async {
    cleared = 0;
    applied = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => GestureDetector(
              onTap: () => showBubblesSheet<void>(
                context,
                title: 'Filter',
                trailingAction: BubblesSheetAction(label: 'Clear', onTap: () => cleared++),
                primaryCta: BubblesSheetCta(title: 'Apply', onTap: () => applied++),
                builder: (_) => const SizedBox(height: 100),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  bool focused(WidgetTester tester, String label) => Focus.of(tester.element(find.text(label))).hasPrimaryFocus;

  Future<void> tabTo(WidgetTester tester, String label) async {
    for (var i = 0; i < 6 && !focused(tester, label); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(focused(tester, label), isTrue);
  }

  testWidgets('Tab reaches the buttons and Enter or Space presses them', (tester) async {
    await open(tester);

    await tabTo(tester, 'Clear');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(cleared, 1);

    await tabTo(tester, 'Apply');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(applied, 1);
  });

  double scaleOf(WidgetTester tester, Finder child) =>
      tester.widget<AnimatedScale>(find.ancestor(of: child, matching: find.byType(AnimatedScale)).first).scale;

  testWidgets('a held CTA and close button scale down, a held text action fades', (tester) async {
    await open(tester);

    for (final (finder, scale) in [(find.text('Apply'), 0.96), (find.byIcon(Icons.close_rounded), 0.92)]) {
      final gesture = await tester.startGesture(tester.getCenter(finder));
      await tester.pump(const Duration(milliseconds: 200));
      expect(scaleOf(tester, finder), scale);
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(scaleOf(tester, finder), 1);
    }

    final gesture = await tester.startGesture(tester.getCenter(find.text('Clear')));
    await tester.pump(const Duration(milliseconds: 200));
    final fade = find.ancestor(of: find.text('Clear'), matching: find.byType(AnimatedOpacity)).first;
    expect(tester.widget<AnimatedOpacity>(fade).opacity, 0.6);
    await gesture.cancel();
  });

  testWidgets('reduced motion presses without scaling', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(tester);

    final gesture = await tester.startGesture(tester.getCenter(find.text('Apply')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(scaleOf(tester, find.text('Apply')), 1);
    await gesture.cancel();
  });

  Future<void> openListening(WidgetTester tester, ValueNotifier<bool> enabled) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => GestureDetector(
              onTap: () => showBubblesSheet<void>(
                context,
                title: 'Filter',
                primaryCtaListenable: enabled,
                primaryCtaBuilder: (_) => BubblesSheetCta(title: 'Apply', enabled: enabled.value, onTap: () {}),
                builder: (_) => const SizedBox(height: 100),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('a CTA disabled while held does not throw, offers no tap, and comes back unpressed', (tester) async {
    final semantics = tester.ensureSemantics();
    final enabled = ValueNotifier(true);
    addTearDown(enabled.dispose);
    await openListening(tester, enabled);
    bool tappable() =>
        tester.getSemantics(find.bySemanticsLabel('Apply')).getSemanticsData().hasAction(SemanticsAction.tap);
    expect(tappable(), isTrue);

    final gesture = await tester.startGesture(tester.getCenter(find.text('Apply')));
    await tester.pump(const Duration(milliseconds: 200));
    enabled.value = false;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tappable(), isFalse);

    enabled.value = true;
    await tester.pumpAndSettle();
    expect(scaleOf(tester, find.text('Apply')), 1);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(scaleOf(tester, find.text('Apply')), 1);
    semantics.dispose();
  });

  testWidgets('closing the sheet while the CTA is held does not throw', (tester) async {
    await open(tester);
    final gesture = await tester.startGesture(tester.getCenter(find.text('Apply')));
    await tester.pump(const Duration(milliseconds: 200));
    Navigator.of(tester.element(find.text('Apply'))).pop();
    await tester.pumpAndSettle();
    await gesture.up();
    expect(tester.takeException(), isNull);
  });
}
