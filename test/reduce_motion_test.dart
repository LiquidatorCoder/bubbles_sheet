import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// With Reduce Motion a sheet cross-fades in place instead of sliding, except
/// after a finger has dragged it.
void main() {
  Future<void> pumpHost(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showBubblesSheet<void>(context, title: 'Sheet', builder: (_) => const SizedBox(height: 200)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
  }

  for (final (name, features) in const [
    ('reduceMotion', FakeAccessibilityFeatures(reduceMotion: true)),
    ('disableAnimations', FakeAccessibilityFeatures(disableAnimations: true)),
  ]) {
    testWidgets('$name opens and closes without sliding', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = features;
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await pumpHost(tester);

      await tester.pump(const Duration(milliseconds: 30));
      final opening = tester.getTopLeft(find.text('Sheet'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Sheet')), opening);

      await tester.tapAt(const Offset(400, 10));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.getTopLeft(find.text('Sheet')), opening);
      await tester.pumpAndSettle();
      expect(find.text('Sheet'), findsNothing);
    });
  }

  testWidgets('a dragged sheet keeps sliding when it is let go', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpHost(tester);
    await tester.pumpAndSettle();
    final rest = tester.getTopLeft(find.text('Sheet')).dy;

    await tester.fling(find.text('Sheet'), const Offset(0, 120), 1500);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.getTopLeft(find.text('Sheet')).dy, greaterThan(rest + 60));
    await tester.pumpAndSettle();
  });
}
