import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/cupertino.dart is deprecated since Flutter 3.47, like material.
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart' show CupertinoApp;
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

/// What a screen reader hears: the sheet as a named route, a labelled barrier,
/// and labels the app can replace.
void main() {
  Widget opener(void Function(BuildContext) show) => Builder(
    builder: (context) => Center(
      child: GestureDetector(onTap: () => show(context), child: const Text('open')),
    ),
  );

  Future<void> open(WidgetTester tester, Widget app) async {
    await tester.pumpWidget(app);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Widget material(void Function(BuildContext) show, {BubblesSheetLabels labels = const BubblesSheetLabels()}) =>
      MaterialApp(
        theme: ThemeData(extensions: [BubblesSheetThemeData(labels: labels)]),
        home: Scaffold(body: opener(show)),
      );

  Widget body(BuildContext _) => const SizedBox(height: 100);

  bool Function(Widget) semantics(bool Function(SemanticsProperties) test) =>
      (widget) => widget is Semantics && test(widget.properties);

  testWidgets('the title heads and names the route', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, material((c) => showBubblesSheet<void>(c, title: 'Sort by', builder: body)));

    final title = tester.getSemantics(find.text('Sort by'));
    expect(title.flagsCollection.isHeader, isTrue);
    expect(title.flagsCollection.namesRoute, isTrue);
    expect(find.byWidgetPredicate(semantics((p) => p.scopesRoute ?? false)), findsWidgets);
    expect(find.bySemanticsLabel('Dialog'), findsNothing);
    handle.dispose();
  });

  testWidgets('an untitled sheet names its route as a dialog, and the barrier is labelled', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, material((c) => showBubblesSheet<void>(c, builder: body)));

    expect(tester.getSemantics(find.bySemanticsLabel('Dialog')).flagsCollection.namesRoute, isTrue);
    expect(tester.widgetList<ModalBarrier>(find.byType(ModalBarrier)).last.semanticsLabel, 'Dismiss');
    handle.dispose();
  });

  // Android's touch exploration reads the barrier only outside the sheet's node.
  for (final title in ['Sort by', null]) {
    testWidgets('the sheet node is as wide as the surface, not its side margins (title: $title)', (tester) async {
      tester.view
        ..devicePixelRatio = 1.0
        ..physicalSize = const Size(400, 800);
      addTearDown(tester.view.reset);
      final handle = tester.ensureSemantics();
      await open(tester, material((c) => showBubblesSheet<void>(c, title: title, builder: body)));

      final node = tester.getSemantics(find.bySemanticsLabel(title ?? 'Dialog'));
      expect(node.flagsCollection.namesRoute, isTrue);
      var rect = node.rect;
      for (SemanticsNode? n = node; n != null; n = n.parent) {
        if (n.transform != null) rect = MatrixUtils.transformRect(n.transform!, rect);
      }
      final inset = const BubblesSheetMetrics().inset;
      expect((rect.left, rect.right), (inset, 400 - inset));
      expect(rect.bottom, 800 - inset);
      handle.dispose();
    });
  }

  testWidgets('an app without Material localizations falls back to English', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, CupertinoApp(home: opener((c) => showBubblesSheet<void>(c, builder: body))));

    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('Close'), findsOneWidget);
    expect(tester.widgetList<ModalBarrier>(find.byType(ModalBarrier)).last.semanticsLabel, 'Dismiss');
    handle.dispose();
  });

  testWidgets('labels from the theme replace the modal chrome strings', (tester) async {
    final handle = tester.ensureSemantics();
    const labels = BubblesSheetLabels(grabber: 'Poignée', grabberHint: 'Glisser', close: 'Fermer');
    await open(tester, material((c) => showBubblesSheet<void>(c, builder: body), labels: labels));

    expect(find.bySemanticsLabel('Fermer'), findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('Poignée')).hint, 'Glisser');
    handle.dispose();
  });

  testWidgets('the paged back button and grabber are labelled, and the grabber dismisses', (tester) async {
    final handle = tester.ensureSemantics();
    await open(
      tester,
      material(
        (c) => showBubblesPagedSheet<void>(
          c,
          builder: (_) => const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BubblesPagedSheetHeader(title: 'Two', showBack: true),
              SizedBox(height: 100),
            ],
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Back'), findsOneWidget);
    final grabber = tester.getSemantics(find.bySemanticsLabel('Sheet grabber'));
    expect(grabber.getSemanticsData().hasAction(SemanticsAction.dismiss), isTrue);
    expect(tester.getSemantics(find.text('Two')).flagsCollection.namesRoute, isTrue);

    tester.semantics.performAction(find.semantics.byLabel('Sheet grabber'), SemanticsAction.dismiss);
    await tester.pumpAndSettle();
    expect(find.byType(PagedSheet), findsNothing);
    handle.dispose();
  });

  testWidgets('a locked paged sheet offers no dismiss on its grabber', (tester) async {
    final handle = tester.ensureSemantics();
    await open(
      tester,
      material(
        (c) => showBubblesPagedSheet<void>(
          c,
          swipeDismissible: false,
          builder: (_) => const BubblesPagedSheetHeader(title: 'One'),
        ),
      ),
    );
    final grabber = tester.getSemantics(find.bySemanticsLabel('Sheet grabber'));
    expect(grabber.getSemanticsData().hasAction(SemanticsAction.dismiss), isFalse);
    handle.dispose();
  });

  test('labels take part in equality, copyWith and lerp', () {
    const a = BubblesSheetThemeData(labels: BubblesSheetLabels(close: 'a'));
    const b = BubblesSheetThemeData(labels: BubblesSheetLabels(close: 'b'));
    expect(a, isNot(b));
    expect(a.copyWith(labels: b.labels), b);
    expect(a.lerp(b, 0.4).labels.close, 'a');
    expect(a.lerp(b, 0.6).labels.close, 'b');
  });

  test('haptics copyWith keeps what it is not given', () {
    void one() {}
    void two() {}
    final haptics = BubblesSheetHaptics(onPresent: one, onBack: one).copyWith(onBack: two);
    expect(haptics.onPresent, one);
    expect(haptics.onBack, two);
    expect(haptics.onDismiss, isNull);
  });
}
