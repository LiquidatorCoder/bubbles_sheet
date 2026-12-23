import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tapping the grabber's strip steps through the detents, and a drag does not
/// rebuild the grabber until what it offers changes.
void main() {
  Future<void> open(
    WidgetTester tester,
    List<BubblesSheetDetent> detents, {
    String? title = 'Sheet',
    bool showCloseButton = true,
    BubblesSheetAction? trailingAction,
    BubblesSheetMetrics metrics = const BubblesSheetMetrics(),
    Widget body = const SizedBox(height: 120),
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [BubblesSheetThemeData(metrics: metrics)]),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showBubblesSheet<void>(
                context,
                title: title,
                showCloseButton: showCloseButton,
                trailingAction: trailingAction,
                detents: detents,
                builder: (_) => body,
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

  /// What a finger exploring the screen finds: like the Android and iOS engines,
  /// the topmost node there that has something to say or do.
  String? touched(WidgetTester tester, Offset position) {
    SemanticsNode? search(SemanticsNode node, Offset point) {
      final transform = node.transform;
      final local = transform == null ? point : MatrixUtils.transformPoint(Matrix4.inverted(transform), point);
      if (!node.rect.contains(local)) return null;
      for (final child in node.debugListChildrenInOrder(DebugSemanticsDumpOrder.inverseHitTest).reversed) {
        final hit = search(child, local);
        if (hit != null) return hit;
      }
      return node.label.isEmpty ? null : node;
    }

    // The root node's transform is to physical pixels.
    final root = tester.binding.renderViews.single.owner!.semanticsOwner!.rootSemanticsNode!;
    return search(root, position * tester.view.devicePixelRatio)?.label;
  }

  List<String> readingOrder(WidgetTester tester) => [
    for (final node in tester.semantics.simulatedAccessibilityTraversal()) node.label,
  ];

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
      expect(grabber.rect.size, const Size(48, 48));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await tapStrip(tester);
    }
    expect(top(tester), moreOrLessEquals(title, epsilon: 0.5));
    handle.dispose();
  });

  testWidgets("the grabber's node covers a pill larger than a touch target", (tester) async {
    final handle = tester.ensureSemantics();
    await open(
      tester,
      [BubblesSheetDetent.fit, BubblesSheetDetent.large],
      metrics: const BubblesSheetMetrics(dragHandleSize: Size(120, 40)),
    );
    expect(tester.getSemantics(find.bySemanticsLabel('Sheet grabber')).rect.size, const Size(120, 50));
    handle.dispose();
  });

  testWidgets("the grabber's node leaves the buttons their touches, and is read before them", (tester) async {
    final handle = tester.ensureSemantics();
    // Narrow enough for the node to reach the close button.
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(170, 600);
    addTearDown(tester.view.reset);
    await open(
      tester,
      [BubblesSheetDetent.fit, BubblesSheetDetent.large],
      trailingAction: BubblesSheetAction(label: 'Save', onTap: () {}),
    );

    final grabber = tester.getRect(find.bySemanticsLabel('Sheet grabber'));
    final close = tester.getRect(find.bySemanticsLabel('Close'));
    expect(grabber.overlaps(close), isTrue);
    expect(touched(tester, grabber.intersect(close).center), 'Close');
    expect(touched(tester, grabber.topCenter + const Offset(0, 4)), 'Sheet grabber');
    // The title names the whole sheet's node.
    expect(touched(tester, grabber.bottomCenter + const Offset(0, 2)), 'Sheet');
    expect(readingOrder(tester), containsAllInOrder(['Sheet', 'Sheet grabber', 'Close', 'Save']));

    // With room between them the close button is ahead of the grabber's node.
    tester.view.physicalSize = const Size(400, 600);
    await tester.pumpAndSettle();
    expect(readingOrder(tester), containsAllInOrder(['Sheet', 'Sheet grabber', 'Close', 'Save']));
    handle.dispose();
  });

  testWidgets("without a header row the grabber's node leaves the body its touches", (tester) async {
    final handle = tester.ensureSemantics();
    Future<void> openBody(AlignmentGeometry alignment) => open(
      tester,
      [BubblesSheetDetent.fit, BubblesSheetDetent.large],
      title: null,
      showCloseButton: false,
      body: SizedBox(
        height: 120,
        child: Align(alignment: alignment, child: const Text('Body')),
      ),
    );

    await openBody(Alignment.topCenter);
    final body = tester.getRect(find.text('Body'));
    expect(tester.getRect(find.bySemanticsLabel('Sheet grabber')).contains(body.center), isTrue);
    expect(touched(tester, body.center), 'Body');
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

    await tester.pumpWidget(const SizedBox());
    await openBody(Alignment.topLeft);
    expect(readingOrder(tester), containsAllInOrder(['Sheet grabber', 'Body']));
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
