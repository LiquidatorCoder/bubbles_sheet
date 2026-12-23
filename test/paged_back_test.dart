import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A system back steps back one page of a paged sheet; the whole-sheet
/// dismissals still close it from any page.
void main() {
  Widget page(BuildContext context, {required bool first, bool blocked = false}) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BubblesPagedSheetHeader(title: first ? 'One' : 'Two', showClose: first, showBack: !first),
        if (!first) const SizedBox(height: 100, child: Text('second body')),
        if (first)
          TextButton(
            onPressed: () => Navigator.of(
              context,
            ).push(PagedSheetRoute<void>(builder: (context) => page(context, first: false, blocked: blocked))),
            child: const Text('next'),
          ),
      ],
    );
    return !first && blocked ? PopScope(canPop: false, child: content) : content;
  }

  Widget secondWithClose(BuildContext context) => const Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      BubblesPagedSheetHeader(title: 'Two', showClose: true),
      SizedBox(height: 100),
    ],
  );

  Future<void> open(WidgetTester tester, WidgetBuilder builder) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showBubblesPagedSheet<void>(context, builder: builder),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> openSecond(WidgetTester tester, {bool blocked = false}) async {
    await open(tester, (context) => page(context, first: true, blocked: blocked));
    await tester.tap(find.text('next'));
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets('back pops one page, and back on the first page closes the sheet', (tester) async {
    await openSecond(tester);

    await back(tester);
    expect(find.text('second body'), findsNothing);
    expect(find.byType(PagedSheet), findsOneWidget);

    await back(tester);
    expect(find.byType(PagedSheet), findsNothing);
  });

  testWidgets('the barrier closes the whole sheet from the second page', (tester) async {
    await openSecond(tester);
    await tester.tapAt(const Offset(400, 10));
    await tester.pumpAndSettle();
    expect(find.byType(PagedSheet), findsNothing);
  });

  testWidgets('a swipe closes the whole sheet from the second page', (tester) async {
    await openSecond(tester);
    await tester.fling(find.text('Two'), const Offset(0, 300), 2000);
    await tester.pumpAndSettle();
    expect(find.byType(PagedSheet), findsNothing);
  });

  testWidgets('the header close button closes the whole sheet from the second page', (tester) async {
    await open(tester, (context) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            onPressed: () => Navigator.of(context).push(PagedSheetRoute<void>(builder: secondWithClose)),
            child: const Text('next'),
          ),
        ],
      );
    });
    await tester.tap(find.text('next'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(PagedSheet), findsNothing);
  });

  testWidgets('an inner page that cannot pop blocks back', (tester) async {
    await openSecond(tester, blocked: true);
    await back(tester);
    expect(find.text('second body'), findsOneWidget);
  });

  testWidgets('a first page that cannot pop blocks back', (tester) async {
    await open(tester, (_) => const PopScope(canPop: false, child: SizedBox(height: 100, child: Text('locked'))));
    await back(tester);
    expect(find.text('locked'), findsOneWidget);
  });

  testWidgets('a first page narrower than the sheet lays out', (tester) async {
    await open(tester, (_) => TextButton(onPressed: () {}, child: const Text('only')));
    expect(tester.takeException(), isNull);
    expect(find.text('only'), findsOneWidget);
  });
}
