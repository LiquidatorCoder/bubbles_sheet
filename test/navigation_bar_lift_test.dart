import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pins the sheet clear of Android's navigation bar. A 3-button bar is 48dp,
/// and a sheet floating 16dp off the screen edge put its bottom CTA under it;
/// on iOS the sheet keeps floating over the home indicator as before.
void main() {
  const screen = Size(400, 800);
  const navigationBar = 48.0;
  const homeIndicator = 34.0;

  tearDown(BubblesDeviceCornerRadius.resetForTesting);

  void sizeView(WidgetTester tester, double bottom) {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = screen
      ..padding = FakeViewPadding(bottom: bottom)
      ..viewPadding = FakeViewPadding(bottom: bottom);
    addTearDown(tester.view.reset);
  }

  Widget marker(Key key) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const SizedBox(height: 120),
      Container(key: key, height: 48, width: double.infinity, color: Colors.red),
    ],
  );

  Future<void> open(WidgetTester tester, void Function(BuildContext context) show) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(onPressed: () => show(context), child: const Text('open')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'on Android a sheet sits above the navigation bar',
    (tester) async {
      sizeView(tester, navigationBar);
      final key = UniqueKey();
      await open(tester, (context) => showBubblesSheet<void>(context, title: 'Pay', builder: (_) => marker(key)));

      expect(tester.getRect(find.byKey(key)).bottom, lessThanOrEqualTo(screen.height - navigationBar));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'on Android a paged sheet sits above the navigation bar',
    (tester) async {
      sizeView(tester, navigationBar);
      final key = UniqueKey();
      await open(
        tester,
        (context) => showBubblesPagedSheet<void>(
          context,
          builder: (_) => Material(color: Colors.transparent, child: marker(key)),
        ),
      );

      expect(tester.getRect(find.byKey(key)).bottom, lessThanOrEqualTo(screen.height - navigationBar));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'on iOS a sheet still floats over the home indicator',
    (tester) async {
      sizeView(tester, homeIndicator);
      final key = UniqueKey();
      await open(tester, (context) => showBubblesSheet<void>(context, title: 'Pay', builder: (_) => marker(key)));

      expect(tester.getRect(find.byKey(key)).bottom, greaterThan(screen.height - homeIndicator));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
