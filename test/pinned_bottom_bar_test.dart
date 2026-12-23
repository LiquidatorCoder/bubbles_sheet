import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// The CTA and footer stay at the bottom of a sheet stretched past its content,
/// and work there.
void main() {
  const screen = Size(400, 800);
  var taps = 0;

  setUp(() => taps = 0);
  tearDown(BubblesDeviceCornerRadius.resetForTesting);

  final cta = BubblesSheetCta(title: 'Go', onTap: () => taps++);

  Future<void> open(
    WidgetTester tester, {
    BubblesSheetCta? primaryCta,
    Widget? footer,
    String? title = 'Sheet',
    Widget body = const SizedBox(height: 100, child: Text('body')),
  }) async {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = screen;
    addTearDown(
      () => tester.view
        ..resetViewInsets()
        ..resetViewPadding()
        ..resetPhysicalSize()
        ..resetDevicePixelRatio(),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showBubblesSheet<void>(
                context,
                title: title,
                primaryCta: primaryCta,
                footer: footer,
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

  Rect surface(WidgetTester tester) {
    final finder = find.byWidgetPredicate(
      (w) => w is ClipRRect && w.clipper.runtimeType.toString() == '_SurfaceClipper',
    );
    final render = tester.renderObject<RenderClipRRect>(finder);
    return render.clipper!.getClip(render.size).outerRect.shift(render.localToGlobal(Offset.zero));
  }

  Rect pill(WidgetTester tester) => tester.getRect(find.byType(AnimatedContainer));

  Future<void> dragToLarge(WidgetTester tester) async {
    await tester.drag(find.text('body'), const Offset(0, -600));
    await tester.pumpAndSettle();
  }

  final ctaGap = const BubblesSheetMetrics().ctaPadding.bottom;

  testWidgets('the CTA rides the bottom edge during the drag and takes taps at large', (tester) async {
    await open(tester, primaryCta: cta);
    expect(surface(tester).bottom - pill(tester).bottom, moreOrLessEquals(ctaGap, epsilon: 0.5));
    final natural = tester.getSize(find.byType(SheetContentScaffold)).height;

    final gesture = await tester.startGesture(tester.getCenter(find.text('body')));
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(0, -60));
      await tester.pump(const Duration(milliseconds: 16));
      expect(surface(tester).bottom - pill(tester).bottom, moreOrLessEquals(ctaGap, epsilon: 0.5));
    }
    await gesture.up();
    await dragToLarge(tester);

    expect(surface(tester).height, greaterThan(600));
    expect(surface(tester).bottom - pill(tester).bottom, moreOrLessEquals(ctaGap, epsilon: 0.5));
    expect(tester.getSize(find.byType(SheetContentScaffold)).height, natural);
    await tester.tap(find.text('Go'));
    expect(taps, 1);
  });

  testWidgets('the sheet can still be dragged down by the CTA at large', (tester) async {
    await open(tester, primaryCta: cta);
    await dragToLarge(tester);
    final top = surface(tester).top;

    await tester.fling(find.text('Go'), const Offset(0, 250), 1000);
    await tester.pumpAndSettle();

    expect(surface(tester).top, greaterThan(top + 100));
    expect(taps, 0);
  });

  testWidgets('a footer field sits at the bottom, takes focus and stays above the keyboard', (tester) async {
    await open(tester, footer: const TextField(key: Key('field')));
    await dragToLarge(tester);
    final field = find.byKey(const Key('field'));
    final gap = const BubblesSheetMetrics().footerPadding.bottom;
    expect(surface(tester).bottom - tester.getRect(field).bottom, moreOrLessEquals(gap, epsilon: 0.5));

    await tester.tap(field);
    await tester.pump();
    expect(tester.testTextInput.hasAnyClients, isTrue);

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tester.getRect(field).bottom, lessThanOrEqualTo(screen.height - 300));
    expect(surface(tester).bottom - tester.getRect(field).bottom, moreOrLessEquals(gap, epsilon: 0.5));
  });

  testWidgets('a scrolling body that fills the sheet leaves the CTA where it was', (tester) async {
    await open(
      tester,
      primaryCta: cta,
      body: ListView(children: [for (var i = 0; i < 40; i++) SizedBox(height: 40, child: Text('row $i'))]),
    );
    final content = tester.getRect(find.byType(SheetContentScaffold));
    expect(pill(tester).bottom, moreOrLessEquals(content.bottom - ctaGap, epsilon: 0.5));
    await tester.tap(find.text('Go'));
    expect(taps, 1);
  });

  testWidgets('at large the CTA clears the Android navigation bar', (tester) async {
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    await open(tester, primaryCta: cta);
    await dragToLarge(tester);

    expect(pill(tester).bottom, moreOrLessEquals(screen.height - 48 - ctaGap, epsilon: 0.5));
    await tester.tap(find.text('Go'));
    expect(taps, 1);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  // Untitled too: its route name node must not box the CTA out.
  for (final title in ['Sheet', null]) {
    testWidgets('semantics follow the painted CTA (title: $title)', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, primaryCta: cta, title: title);
      await dragToLarge(tester);

      Rect global(SemanticsNode node) {
        var rect = node.rect;
        for (SemanticsNode? n = node; n != null; n = n.parent) {
          if (n.transform != null) rect = MatrixUtils.transformRect(n.transform!, rect);
        }
        return rect;
      }

      final node = tester.getSemantics(find.text('Go'));
      expect(node.flagsCollection.isHidden, isFalse);
      expect(global(node), rectMoreOrLessEquals(pill(tester), epsilon: 0.5));
      // Touch exploration only descends into nodes that contain the point.
      for (var parent = node.parent; parent != null; parent = parent.parent) {
        expect(global(parent).contains(pill(tester).center), isTrue, reason: '$parent');
      }
      handle.dispose();
    });
  }
}
