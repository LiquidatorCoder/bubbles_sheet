import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int taps = 0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => setState(() => taps++),
      child: SizedBox(
        height: 200,
        width: double.infinity,
        child: Text('taps $taps'),
      ),
    );
  }
}

void main() {
  tearDown(BubblesDeviceCornerRadius.resetForTesting);

  Future<void> openSheet(
    WidgetTester tester,
    BubblesSheetAction? action, {
    BubblesSheetThemeData? theme,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme == null ? null : ThemeData.light().copyWith(extensions: [theme]),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showBubblesSheet<void>(
                context,
                title: 'Balances',
                trailingAction: action,
                builder: (_) => const Text('body'),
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

  testWidgets(
    'an icon action draws a circular icon button the size of the close button',
    (tester) async {
      await openSheet(
        tester,
        BubblesSheetAction(
          label: 'Show people',
          icon: Icons.people,
          onTap: () {},
        ),
      );

      expect(find.byIcon(Icons.people), findsOneWidget);
      expect(find.text('Show people'), findsNothing);
      final circle = find
          .descendant(
            of: find.bySemanticsLabel('Show people'),
            matching: find.byType(Container),
          )
          .first;
      expect(tester.getSize(circle), const Size(36, 36));
      final close = find
          .descendant(
            of: find.bySemanticsLabel('Close'),
            matching: find.byType(Container),
          )
          .first;
      expect(tester.getSize(circle), tester.getSize(close));
    },
  );

  testWidgets('tapping an icon action fires onTap', (tester) async {
    var taps = 0;
    await openSheet(
      tester,
      BubblesSheetAction(
        label: 'Show people',
        icon: Icons.people,
        onTap: () => taps++,
      ),
    );

    await tester.tap(find.byIcon(Icons.people));

    expect(taps, 1);
  });

  testWidgets('a disabled icon action does not fire onTap', (tester) async {
    var taps = 0;
    await openSheet(
      tester,
      BubblesSheetAction(
        label: 'Show people',
        icon: Icons.people,
        enabled: false,
        onTap: () => taps++,
      ),
    );

    await tester.tap(find.byIcon(Icons.people));

    expect(taps, 0);
  });

  testWidgets('the semantics label is the action label', (tester) async {
    final handle = tester.ensureSemantics();
    await openSheet(
      tester,
      BubblesSheetAction(
        label: 'Show people',
        icon: Icons.people,
        onTap: () {},
      ),
    );

    expect(
      tester.getSemantics(find.bySemanticsLabel('Show people')),
      matchesSemantics(
        label: 'Show people',
        isButton: true,
        isEnabled: true,
        hasEnabledState: true,
        hasTapAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('a custom actionIconBuilder draws the button', (tester) async {
    BubblesSheetIconAction? seen;
    await openSheet(
      tester,
      BubblesSheetAction(
        label: 'Show people',
        icon: Icons.people,
        onTap: () {},
      ),
      theme: BubblesSheetThemeData(
        actionIconBuilder: (context, action) {
          seen = action;
          return const Text('custom action');
        },
      ),
    );

    expect(find.text('custom action'), findsOneWidget);
    expect(seen!.icon, Icons.people);
    expect(seen!.label, 'Show people');
    expect(seen!.onPressed, isNotNull);
    expect(seen!.size, 36);
  });

  testWidgets('a text action is unchanged', (tester) async {
    var taps = 0;
    await openSheet(
      tester,
      BubblesSheetAction(label: 'Clear', onTap: () => taps++),
    );

    expect(find.text('Clear'), findsOneWidget);
    await tester.tap(find.text('Clear'));
    expect(taps, 1);
  });

  testWidgets('the theme carries actionIconBuilder through copyWith and lerp', (
    tester,
  ) async {
    Widget builder(BuildContext context, BubblesSheetIconAction action) => const SizedBox();
    final custom = const BubblesSheetThemeData().copyWith(
      actionIconBuilder: builder,
    );

    expect(custom.actionIconBuilder, same(builder));
    expect(custom.copyWith().actionIconBuilder, same(builder));
    expect(custom == const BubblesSheetThemeData(), isFalse);
    expect(
      const BubblesSheetThemeData().lerp(custom, 0.6).actionIconBuilder,
      same(builder),
    );
    expect(
      const BubblesSheetThemeData().lerp(custom, 0.4).actionIconBuilder,
      same(buildDefaultActionIcon),
    );
  });

  testWidgets(
    'a page updated in place swaps title and icon without remounting the body',
    (tester) async {
      tester.view
        ..devicePixelRatio = 1.0
        ..physicalSize = const Size(400, 800);
      addTearDown(
        () => tester.view
          ..resetPhysicalSize()
          ..resetDevicePixelRatio(),
      );
      BubblesSheetPage<void> page(String title, IconData icon) => BubblesSheetPage<void>(
        key: const ValueKey('sheet'),
        title: title,
        trailingAction: BubblesSheetAction(
          label: title,
          icon: icon,
          onTap: () {},
        ),
        builder: (_) => const _Counter(),
      );
      var pages = <Page<Object?>>[
        const MaterialPage<void>(
          key: ValueKey('base'),
          child: Scaffold(body: Text('base')),
        ),
        page('Currencies', Icons.public),
      ];
      late StateSetter rebuild;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return Navigator(pages: List.of(pages), onDidRemovePage: (_) {});
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('taps 0'));
      await tester.pump();
      expect(find.text('taps 1'), findsOneWidget);
      expect(find.text('Currencies'), findsOneWidget);
      expect(find.byIcon(Icons.public), findsOneWidget);

      rebuild(() => pages = [pages.first, page('People', Icons.people)]);
      await tester.pump();

      expect(find.text('People'), findsOneWidget);
      expect(find.text('Currencies'), findsNothing);
      expect(find.byIcon(Icons.people), findsOneWidget);
      expect(find.byIcon(Icons.public), findsNothing);
      expect(find.text('taps 1'), findsOneWidget);
    },
  );
}
