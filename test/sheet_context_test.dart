import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// What the caller hands a sheet: its local themes, the paged `dark` flag and
/// the route's settings.
void main() {
  const red = Color(0xFFFF0000);
  final local = ThemeData(
    extensions: [BubblesSheetThemeData(light: BubblesSheetPalette.cream.copyWith(title: red))],
  );

  Future<void> open(WidgetTester tester, void Function(BuildContext) show, {List<NavigatorObserver>? observers}) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: observers ?? const [],
        home: Scaffold(
          body: Theme(
            data: local,
            child: Builder(
              builder: (context) => TextButton(onPressed: () => show(context), child: const Text('open')),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Widget paged(BuildContext _) => const Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      BubblesPagedSheetHeader(title: 'Title'),
      SizedBox(height: 100),
    ],
  );

  Color? titleColor(WidgetTester tester) => tester.widget<Text>(find.text('Title')).style?.color;

  testWidgets('a modal sheet picks up a theme local to the caller', (tester) async {
    await open(tester, (c) => showBubblesSheet<void>(c, title: 'Title', builder: (_) => const SizedBox(height: 100)));
    expect(titleColor(tester), red);
  });

  testWidgets('a paged sheet picks up a theme local to the caller', (tester) async {
    await open(tester, (c) => showBubblesPagedSheet<void>(c, builder: paged));
    expect(titleColor(tester), red);
  });

  testWidgets('a dark paged sheet draws its chrome from the dark palette', (tester) async {
    await open(tester, (c) => showBubblesPagedSheet<void>(c, dark: true, builder: paged));
    expect(titleColor(tester), BubblesSheetPalette.charcoal.title);
    expect(
      find.byType(BubblesPagedSheetSurface),
      // The fill follows the three shadows.
      paints
        ..rrect()
        ..rrect()
        ..rrect()
        ..rrect(color: BubblesSheetPalette.charcoal.surface),
    );
  });

  testWidgets('route settings reach navigator observers', (tester) async {
    final observer = _Names();
    await open(tester, (c) {
      showBubblesSheet<void>(
        c,
        routeSettings: const RouteSettings(name: 'modal'),
        builder: (_) => const Text('a'),
      );
      showBubblesPagedSheet<void>(
        c,
        routeSettings: const RouteSettings(name: 'paged'),
        builder: (_) => const Text('b'),
      );
    }, observers: [observer]);
    expect(observer.names, containsAllInOrder(<String>['modal', 'paged']));
  });

  testWidgets('paged height changes move with the page slide', (tester) async {
    await open(tester, (c) => showBubblesPagedSheet<void>(c, builder: paged));
    expect(tester.widget<PagedSheet>(find.byType(PagedSheet)).transitionCurve, Curves.fastEaseInToSlowEaseOut);
    final route = ModalRoute.of(tester.element(find.text('Title')))! as PageRoute<Object?>;
    expect(route.transitionDuration, const Duration(milliseconds: 400));
  });

  testWidgets('an app route theme keeps its own page duration', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => PagedSheetRouteTheme(
          data: const PagedSheetRouteThemeData(transitionDuration: Duration(milliseconds: 90)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showBubblesPagedSheet<void>(context, builder: paged),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final route = ModalRoute.of(tester.element(find.text('Title')))! as PageRoute<Object?>;
    expect(route.transitionDuration, const Duration(milliseconds: 90));
  });
}

class _Names extends NavigatorObserver {
  final List<String?> names = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => names.add(route.settings.name);
}
