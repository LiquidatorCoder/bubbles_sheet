import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tapping the grabber's strip steps through the detents, and a drag does not
/// rebuild the grabber until what it offers changes.
void main() {
  Future<void> open(WidgetTester tester, List<BubblesSheetDetent> detents) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showBubblesSheet<void>(
                context,
                title: 'Sheet',
                detents: detents,
                builder: (_) => const SizedBox(height: 120),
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

  double top(WidgetTester tester) => tester.getTopLeft(find.text('Sheet')).dy;

  // Far left of the strip above the header row, well away from the pill.
  Future<void> tapStrip(WidgetTester tester) async {
    final sheet = tester.getRect(find.byType(SheetContentScaffold));
    await tester.tapAt(Offset(sheet.left + 40, sheet.top + 7));
    await tester.pumpAndSettle();
  }

  testWidgets('a tap steps up through the detents and wraps to the smallest', (tester) async {
    await open(tester, [BubblesSheetDetent.fit, BubblesSheetDetent.medium, BubblesSheetDetent.large]);
    final fit = top(tester);

    await tapStrip(tester);
    final medium = top(tester);
    expect(medium, lessThan(fit - 20));

    await tapStrip(tester);
    expect(top(tester), lessThan(medium - 20));

    await tapStrip(tester);
    expect(top(tester), moreOrLessEquals(fit, epsilon: 0.5));
  });

  testWidgets('tap is exposed to semantics only when there is somewhere to go', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, [BubblesSheetDetent.fit]);
    final grabber = tester.getSemantics(find.bySemanticsLabel('Sheet grabber'));
    expect(grabber.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
    handle.dispose();
  });

  testWidgets('a screen reader gets a full touch target for the grabber', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, [BubblesSheetDetent.fit, BubblesSheetDetent.large]);
    final title = top(tester);

    for (var i = 0; i < 2; i++) {
      final grabber = tester.getSemantics(find.bySemanticsLabel('Sheet grabber'));
      expect(grabber.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      expect(grabber.rect.size, const Size(44, 44));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await tapStrip(tester);
    }
    expect(top(tester), moreOrLessEquals(title, epsilon: 0.5));
    handle.dispose();
  });

  testWidgets('dragging between detents does not rebuild the grabber', (tester) async {
    await open(tester, [BubblesSheetDetent.medium, BubblesSheetDetent.large]);
    final grabber = find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Sheet grabber');

    final gesture = await tester.startGesture(tester.getCenter(find.text('Sheet')));
    await gesture.moveBy(const Offset(0, -24));
    await tester.pump();
    final before = tester.widget(grabber);
    final from = top(tester);
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(0, -8));
      await tester.pump();
    }
    expect(top(tester), lessThan(from - 20));
    expect(tester.widget(grabber), same(before));
    await gesture.up();
    await tester.pumpAndSettle();
  });
}
