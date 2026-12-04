import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _constBody(BuildContext _) => const SizedBox(height: 200, width: double.infinity, child: Text('const body'));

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

  Future<void> pumpHost(
    WidgetTester tester, {
    bool withSheet = true,
    BubblesSheetPage<String> Function()? page,
    BubblesSheetThemeData? theme,
  }) async {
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
      if (withSheet) (page ?? sheetPage)(),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: theme == null ? null : ThemeData.light().copyWith(extensions: [theme]),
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

  const barrierPoint = Offset(200, 40);

  void replaceSheetPage(BubblesSheetPage<String> next) => rebuild(() => pages[pages.length - 1] = next);

  testWidgets('a const page builds and renders', (tester) async {
    await pumpHost(
      tester,
      page: () => const BubblesSheetPage<String>(key: ValueKey('const'), title: 'Const', builder: _constBody),
    );

    expect(find.text('Const'), findsOneWidget);
    expect(find.text('const body'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an empty detents list asserts for both entry points', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showBubblesSheet<void>(
              context,
              detents: const [],
              builder: (_) => const SizedBox(height: 100),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    expect(tester.takeException(), isA<AssertionError>());

    await pumpHost(
      tester,
      page: () => BubblesSheetPage<String>(
        key: const ValueKey('empty'),
        detents: const [],
        builder: (_) => const SizedBox(height: 100),
      ),
    );
    expect(tester.takeException(), isA<AssertionError>());
  });

  testWidgets('a matching keyed page updates the open sheet in place', (tester) async {
    await pumpHost(tester);
    final before = sheetRoute;
    expect(before, isNotNull);

    replaceSheetPage(
      BubblesSheetPage<String>(
        key: const ValueKey('sheet'),
        title: 'Renamed',
        primaryCta: BubblesSheetCta(title: 'Save', onTap: () {}),
        builder: (context) {
          sheetRoute = ModalRoute.of(context);
          return const SizedBox(height: 200, width: double.infinity, child: Text('v2'));
        },
      ),
    );
    await tester.pump();

    expect(find.text('Renamed'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('v2'), findsOneWidget);
    expect(find.text('Paged sheet'), findsNothing);
    expect(sheetRoute, same(before));
    expect(removed, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unkeyed page updates the open sheet in place', (tester) async {
    await pumpHost(
      tester,
      page: () => BubblesSheetPage<String>(
        title: 'Paged sheet',
        builder: (context) {
          sheetRoute = ModalRoute.of(context);
          return const SizedBox(height: 200, width: double.infinity);
        },
      ),
    );
    final before = sheetRoute;
    expect(before, isNotNull);

    replaceSheetPage(
      BubblesSheetPage<String>(
        title: 'Renamed',
        primaryCta: BubblesSheetCta(title: 'Save', onTap: () {}),
        builder: (context) {
          sheetRoute = ModalRoute.of(context);
          return const SizedBox(height: 200, width: double.infinity, child: Text('v2'));
        },
      ),
    );
    await tester.pump();

    expect(find.text('Renamed'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('v2'), findsOneWidget);
    expect(find.text('Paged sheet'), findsNothing);
    expect(sheetRoute, same(before));
    expect(removed, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets("detents stay fixed for the route's lifetime", (tester) async {
    await pumpHost(tester);
    final rectBefore = tester.getRect(find.byType(Sheet));

    replaceSheetPage(
      BubblesSheetPage<String>(
        key: const ValueKey('sheet'),
        title: 'Paged sheet',
        detents: const [BubblesSheetDetent.medium],
        builder: (context) {
          sheetRoute = ModalRoute.of(context);
          return const SizedBox(height: 200, width: double.infinity);
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.getRect(find.byType(Sheet)), rectBefore);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a barrier tap removes the page', (tester) async {
    await pumpHost(tester);

    await tester.tapAt(barrierPoint);
    await tester.pumpAndSettle();

    expect(removed.map((p) => p.key), [const ValueKey('sheet')]);
    expect(find.byType(Sheet), findsNothing);
  });

  testWidgets('barrierDismissible: false keeps the sheet open', (tester) async {
    await pumpHost(
      tester,
      page: () => BubblesSheetPage<String>(
        key: const ValueKey('sheet'),
        title: 'Paged sheet',
        barrierDismissible: false,
        builder: (_) => const SizedBox(height: 200, width: double.infinity),
      ),
    );

    await tester.tapAt(barrierPoint);
    await tester.pumpAndSettle();

    expect(find.byType(Sheet), findsOneWidget);
    expect(removed, isEmpty);
  });

  testWidgets('a live barrierDismissible update applies', (tester) async {
    await pumpHost(tester);

    replaceSheetPage(
      BubblesSheetPage<String>(
        key: const ValueKey('sheet'),
        title: 'Paged sheet',
        barrierDismissible: false,
        builder: (_) => const SizedBox(height: 200, width: double.infinity),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tapAt(barrierPoint);
    await tester.pumpAndSettle();

    expect(find.byType(Sheet), findsOneWidget);
    expect(removed, isEmpty);
  });

  testWidgets('canPop: false blocks swipe, barrier and close', (tester) async {
    final calls = <bool>[];
    await pumpHost(
      tester,
      page: () => BubblesSheetPage<String>(
        key: const ValueKey('sheet'),
        title: 'Paged sheet',
        canPop: false,
        onPopInvoked: (didPop, result) => calls.add(didPop),
        builder: (_) => const SizedBox(height: 200, width: double.infinity),
      ),
    );

    await tester.timedDrag(find.text('Paged sheet'), const Offset(0, 600), const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    await tester.tapAt(barrierPoint);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();

    expect(find.byType(Sheet), findsOneWidget);
    expect(removed, isEmpty);
    expect(calls.length, greaterThanOrEqualTo(3));
    expect(calls, everyElement(isFalse));
  });

  testWidgets('onPopInvoked receives the typed result', (tester) async {
    final calls = <(bool, String?)>[];
    await pumpHost(
      tester,
      page: () => BubblesSheetPage<String>(
        key: const ValueKey('sheet'),
        title: 'Paged sheet',
        onPopInvoked: (didPop, result) => calls.add((didPop, result)),
        builder: (_) => const SizedBox(height: 200, width: double.infinity),
      ),
    );

    Navigator.of(tester.element(find.byType(Sheet))).pop('picked');
    await tester.pumpAndSettle();

    expect(calls, [(true, 'picked')]);
  });

  testWidgets('name and arguments reach the route settings', (tester) async {
    RouteSettings? seen;
    await pumpHost(
      tester,
      page: () => BubblesSheetPage<String>(
        key: const ValueKey('sheet'),
        title: 'Paged sheet',
        name: '/share',
        arguments: const {'id': 7},
        builder: (context) {
          seen = ModalRoute.of(context)!.settings;
          return const SizedBox(height: 200, width: double.infinity);
        },
      ),
    );

    expect(seen, isA<BubblesSheetPage<String>>());
    expect(seen!.name, '/share');
    expect(seen!.arguments, const {'id': 7});
  });

  testWidgets('onPresent fires once when the page is pushed', (tester) async {
    var presents = 0;
    await pumpHost(
      tester,
      withSheet: false,
      theme: BubblesSheetThemeData(haptics: BubblesSheetHaptics(onPresent: () => presents++)),
    );
    expect(presents, 0);

    rebuild(() => pages.add(sheetPage()));
    await tester.pumpAndSettle();
    expect(presents, 1);

    replaceSheetPage(
      BubblesSheetPage<String>(
        key: const ValueKey('sheet'),
        title: 'Renamed',
        builder: (_) => const SizedBox(height: 200, width: double.infinity),
      ),
    );
    await tester.pumpAndSettle();
    expect(presents, 1);
  });

  testWidgets('onPresent does not fire for an initial page', (tester) async {
    var presents = 0;
    await pumpHost(
      tester,
      theme: BubblesSheetThemeData(haptics: BubblesSheetHaptics(onPresent: () => presents++)),
    );

    expect(find.byType(Sheet), findsOneWidget);
    expect(presents, 0);
  });
}
