import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pins the sheet clear of Android's navigation bar. A 3-button bar is 48dp,
/// and a sheet floating 16dp off the screen edge put its bottom CTA under it;
/// on iOS the sheet keeps floating over the home indicator as before.
void main() {
  const screen = Size(400, 800);
  const navigationBar = 48.0;
  const homeIndicator = 34.0;
  const phone = Size(412, 915);
  const inset = 16.0;

  tearDown(BubblesDeviceCornerRadius.resetForTesting);

  void sizeView(WidgetTester tester, double bottom, {Size size = screen, double top = 0}) {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = size
      ..padding = FakeViewPadding(top: top, bottom: bottom)
      ..viewPadding = FakeViewPadding(top: top, bottom: bottom);
    addTearDown(tester.view.reset);
  }

  double lift(WidgetTester tester) => tester.widget<SheetViewport>(find.byType(SheetViewport)).padding.bottom;

  /// The painted surface, which the box of a sheet with a `fit` detent is wider than.
  Rect painted(WidgetTester tester) {
    final render = tester.renderObject<RenderClipRRect>(
      find.byWidgetPredicate((w) => w is ClipRRect && w.clipper.runtimeType.toString() == '_SurfaceClipper').first,
    );
    return render.clipper!.getClip(render.size).outerRect.shift(render.localToGlobal(Offset.zero));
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

  final android = TargetPlatformVariant.only(TargetPlatform.android);

  for (final nav in [24.0, 48.0]) {
    testWidgets(
      'on Android floating fit and medium sheets keep the body, CTA and footer above a ${nav}dp navigation bar',
      (tester) async {
        sizeView(tester, nav, size: phone, top: 52);
        for (final detent in [BubblesSheetDetent.fit, BubblesSheetDetent.medium]) {
          for (final withCta in [true, false]) {
            final key = UniqueKey();
            await open(
              tester,
              (context) => showBubblesSheet<void>(
                context,
                title: 'Pay',
                detents: [detent],
                builder: (_) => SizedBox(key: key, height: 100),
                primaryCta: withCta ? BubblesSheetCta(title: 'Confirm', onTap: () {}) : null,
                footer: withCta ? null : const Text('Footnote'),
              ),
            );
            final limit = phone.height - nav;
            expect(tester.getRect(find.byKey(key)).bottom, lessThanOrEqualTo(limit));
            expect(tester.getRect(find.text(withCta ? 'Confirm' : 'Footnote')).bottom, lessThanOrEqualTo(limit));
            expect(
              tester.getRect(find.byType(Sheet)).bottom,
              moreOrLessEquals(phone.height - inset - nav, epsilon: 0.5),
            );
            await tester.pumpWidget(const SizedBox());
          }
        }
      },
      variant: android,
    );

    testWidgets(
      'on Android a large sheet goes edge-to-edge with its CTA and footer above a ${nav}dp navigation bar',
      (tester) async {
        sizeView(tester, nav, size: phone, top: 52);
        for (final withCta in [true, false]) {
          final key = UniqueKey();
          await open(
            tester,
            (context) => showBubblesSheet<void>(
              context,
              title: 'Pay',
              detents: [BubblesSheetDetent.large],
              builder: (_) => SizedBox(key: key, height: 2000),
              primaryCta: withCta ? BubblesSheetCta(title: 'Confirm', onTap: () {}) : null,
              footer: withCta ? null : const Text('Footnote'),
            ),
          );
          final sheet = tester.getRect(find.byType(Sheet));
          expect(sheet.left, moreOrLessEquals(0, epsilon: 0.5));
          expect(sheet.right, moreOrLessEquals(phone.width, epsilon: 0.5));
          expect(sheet.bottom, moreOrLessEquals(phone.height, epsilon: 0.5));
          expect(tester.getRect(find.byKey(key)).left, moreOrLessEquals(0, epsilon: 0.5));
          expect(
            tester.getRect(find.text(withCta ? 'Confirm' : 'Footnote')).bottom,
            lessThanOrEqualTo(phone.height - nav),
          );
          await tester.pumpWidget(const SizedBox());
        }
      },
      variant: android,
    );

    testWidgets(
      'on Android a paged sheet tall enough to fill the screen goes edge-to-edge over a ${nav}dp navigation bar',
      (tester) async {
        sizeView(tester, nav, size: phone, top: 52);
        late BuildContext pageContext;
        await open(
          tester,
          (context) => showBubblesPagedSheet<void>(
            context,
            builder: (_) => Material(
              color: Colors.transparent,
              child: Builder(
                builder: (context) {
                  pageContext = context;
                  return const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [SizedBox(height: 830, width: double.infinity)],
                  );
                },
              ),
            ),
          ),
        );
        final surface = tester.getRect(find.byType(BubblesPagedSheetSurface));
        expect(surface.left, moreOrLessEquals(0, epsilon: 0.5));
        expect(surface.right, moreOrLessEquals(phone.width, epsilon: 0.5));
        expect(surface.bottom, moreOrLessEquals(phone.height, epsilon: 0.5));
        expect(MediaQuery.viewPaddingOf(pageContext).bottom, moreOrLessEquals(nav, epsilon: 0.5));
      },
      variant: android,
    );
  }

  testWidgets(
    'on Android with the keyboard open over a navigation bar the sheet lifts by the keyboard alone',
    (tester) async {
      sizeView(tester, 48, size: phone, top: 52);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await open(
        tester,
        (context) => showBubblesSheet<void>(context, title: 'Pay', builder: (_) => const SizedBox(height: 100)),
      );
      await tester.pumpAndSettle();
      expect(lift(tester), moreOrLessEquals(300, epsilon: 0.5));
      expect(tester.getRect(find.byType(Sheet)).bottom, moreOrLessEquals(phone.height - 300 - inset, epsilon: 0.5));
    },
    variant: android,
  );

  testWidgets(
    'on Android dragging toward large flushes monotonically while the sheet tracks the finger',
    (tester) async {
      sizeView(tester, 48, size: phone, top: 52);
      await open(
        tester,
        (context) => showBubblesSheet<void>(
          context,
          title: 'Pay',
          builder: (_) => const SizedBox(height: 200),
          primaryCta: BubblesSheetCta(title: 'Confirm', onTap: () {}),
        ),
      );
      final largeTop = 52 + const BubblesSheetMetrics().topInset;
      final gesture = await tester.startGesture(tester.getCenter(find.text('Pay')));
      await gesture.moveBy(const Offset(0, -20));
      await tester.pump();
      var prev = painted(tester);
      expect(prev.left, inset);
      var prevLift = lift(tester);
      for (var i = 0; i < 40; i++) {
        await gesture.moveBy(const Offset(0, -15));
        await tester.pump();
        final rect = painted(tester);
        final l = lift(tester);
        expect(rect.top, lessThanOrEqualTo(prev.top + 0.01), reason: 'step $i top');
        expect(rect.left, lessThanOrEqualTo(prev.left + 0.01), reason: 'step $i left');
        expect(l, lessThanOrEqualTo(prevLift + 0.01), reason: 'step $i lift');
        if (rect.top > largeTop + 1) {
          expect(rect.top - prev.top, inInclusiveRange(-15.5, -13.5), reason: 'step $i delta');
        }
        prev = rect;
        prevLift = l;
      }
      await gesture.up();
      await tester.pumpAndSettle();
      final sheet = painted(tester);
      expect(sheet.left, moreOrLessEquals(0, epsilon: 0.5));
      expect(sheet.bottom, moreOrLessEquals(phone.height, epsilon: 0.5));
      expect(tester.getRect(find.text('Confirm')).bottom, lessThanOrEqualTo(phone.height - 48));
    },
    variant: android,
  );

  testWidgets(
    'on Android a tall fit sheet in the flush band settles without oscillating',
    (tester) async {
      sizeView(tester, 48, size: phone, top: 52);
      final key = UniqueKey();
      await open(
        tester,
        (context) => showBubblesSheet<void>(
          context,
          title: 'Pay',
          detents: [BubblesSheetDetent.fit],
          builder: (_) => SizedBox(key: key, height: 600),
        ),
      );
      final settled = painted(tester);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(painted(tester), settled);
      }
      expect(tester.getRect(find.byKey(key)).bottom, lessThanOrEqualTo(phone.height - 48));
    },
    variant: android,
  );
}
