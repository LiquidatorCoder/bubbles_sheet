import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// `BubblesSheetPage` is the `pages:` twin of `showBubblesSheet`: same chrome,
/// and a page removal (not a pushed future) tells the host the sheet is gone.
void main() {
  tearDown(BubblesDeviceCornerRadius.resetForTesting);

  const screen = Size(400, 800);

  late List<Page<Object?>> pages;
  late List<Page<Object?>> removed;
  late StateSetter rebuild;
  ModalRoute<Object?>? sheetRoute;

  BubblesSheetPage<String> sheetPage() => BubblesSheetPage<String>(
    key: const ValueKey('sheet'),
    title: 'Paged sheet',
    builder: (context) {
      sheetRoute = ModalRoute.of(context);
      return const SizedBox(height: 200, width: double.infinity);
    },
  );

  Future<void> pumpHost(WidgetTester tester, {bool withSheet = true}) async {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = screen;
    addTearDown(
      () => tester.view
        ..resetPhysicalSize()
        ..resetDevicePixelRatio(),
    );
    sheetRoute = null;
    removed = [];
    pages = [
      const MaterialPage<void>(
        key: ValueKey('base'),
        child: Scaffold(body: Text('base')),
      ),
      if (withSheet) sheetPage(),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return Navigator(
              pages: List.of(pages),
              onDidRemovePage: (page) {
                removed.add(page);
                rebuild(() => pages.remove(page));
              },
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('renders the same chrome as showBubblesSheet', (tester) async {
    await pumpHost(tester);

    expect(find.byType(Sheet), findsOneWidget);
    expect(find.text('Paged sheet'), findsOneWidget);
    expect(find.bySemanticsLabel('Close'), findsOneWidget);
    expect(find.bySemanticsLabel('Sheet grabber'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the close button removes the page', (tester) async {
    await pumpHost(tester);

    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();

    expect(find.byType(Sheet), findsNothing);
    expect(removed.map((p) => p.key), [const ValueKey('sheet')]);
    expect(find.text('base'), findsOneWidget);
  });

  testWidgets('popping with a result completes the route future with it', (tester) async {
    await pumpHost(tester);
    final result = sheetRoute!.popped;

    Navigator.of(tester.element(find.byType(Sheet))).pop('picked');
    await tester.pumpAndSettle();

    expect(await result, 'picked');
    expect(removed, hasLength(1));
    expect(find.byType(Sheet), findsNothing);
  });

  testWidgets('a downward swipe removes the page', (tester) async {
    await pumpHost(tester);

    await tester.timedDrag(find.text('Paged sheet'), const Offset(0, 600), const Duration(milliseconds: 200));
    await tester.pumpAndSettle();

    expect(find.byType(Sheet), findsNothing);
    expect(removed.map((p) => p.key), [const ValueKey('sheet')]);
  });

  testWidgets('removing the page from the list tears the sheet down cleanly', (tester) async {
    await pumpHost(tester);

    rebuild(() => pages.removeLast());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.byType(Sheet), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a second open and close cycle tears down cleanly too', (tester) async {
    await pumpHost(tester, withSheet: false);

    for (var cycle = 0; cycle < 2; cycle++) {
      rebuild(() => pages.add(sheetPage()));
      await tester.pumpAndSettle();
      expect(find.byType(Sheet), findsOneWidget, reason: 'cycle $cycle');

      await tester.tap(find.bySemanticsLabel('Close'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'cycle $cycle');
      expect(find.byType(Sheet), findsNothing, reason: 'cycle $cycle');
    }
  });
}
