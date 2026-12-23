import 'dart:async';

import 'package:bubbles_sheet/bubbles_sheet.dart';
import 'package:bubbles_sheet/src/sheet_physics.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regression for a tall fit sheet that never settled. Between the flush
/// thresholds the floating inset follows the sheet's height, so a taller sheet
/// is a wider one. A line of text that wraps at the narrow width and not at the
/// wide one then made the sheet taller, wider, shorter and narrower again, one
/// step per frame, for as long as it was open.
///
/// The content of a modal `fit` sheet has since been given one width, so only
/// the paged chrome can still loop. The modal cases stay as a check on that.
void main() {
  const screen = Size(400, 800);

  tearDown(BubblesDeviceCornerRadius.resetForTesting);

  Future<void> open(WidgetTester tester, {required double wrapBelow, required ValueNotifier<double> height}) async {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = screen;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showBubblesSheet<void>(
                context,
                title: 'Tall',
                builder: (_) => ValueListenableBuilder<double>(
                  valueListenable: height,
                  builder: (_, height, _) => LayoutBuilder(
                    builder: (_, constraints) => SizedBox(
                      key: const Key('body'),
                      width: double.infinity,
                      height: constraints.maxWidth < wrapBelow ? height + 20 : height,
                    ),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 90; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  /// Shows the same body in the paged chrome, around a sheet that can be dragged
  /// off its content's height as the modal one can.
  Future<void> showPaged(WidgetTester tester, {required double wrapBelow, required double height}) async {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = screen;
    addTearDown(tester.view.reset);
    final controller = SheetController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: BubblesPagedSheetViewport(
          controller: controller,
          child: Sheet(
            controller: controller,
            physics: const BubblesSheetPhysics(),
            decoration: SheetDecorationBuilder(
              size: SheetSize.stretch,
              builder: (_, child) => BubblesPagedSheetSurface(controller: controller, child: child),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 74, child: Center(child: Text('Tall'))),
                LayoutBuilder(
                  builder: (_, constraints) => SizedBox(
                    key: const Key('body'),
                    width: double.infinity,
                    height: constraints.maxWidth < wrapBelow ? height + 20 : height,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<Set<Size>> sizesOver(WidgetTester tester, int frames) async {
    final sizes = <Size>{};
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      sizes.add(tester.getSize(find.byKey(const Key('body'))));
    }
    return sizes;
  }

  testWidgets('a tall fit sheet holds still wherever its text wraps', (tester) async {
    final height = ValueNotifier<double>(0);
    addTearDown(height.dispose);
    final restless = <String>[];
    for (var body = 400.0; body <= 660; body += 20) {
      for (var wrapBelow = 369.0; wrapBelow < 400; wrapBelow += 2) {
        height.value = body;
        await open(tester, wrapBelow: wrapBelow, height: height);
        final sizes = await sizesOver(tester, 12);
        if (sizes.length > 1) restless.add('body $body, wraps below $wrapBelow: $sizes');
        await tester.pumpWidget(const SizedBox());
      }
    }
    expect(restless, isEmpty);
  });

  for (final (paged, label, drag) in <(bool, String, double)>[
    (false, 'up', -60),
    (false, 'down', 60),
    (true, 'up', -60),
    (true, 'down', 60),
  ]) {
    testWidgets('a tall ${paged ? 'paged' : 'fit'} sheet settles after a drag $label', (tester) async {
      final height = ValueNotifier<double>(0);
      addTearDown(height.dispose);
      final restless = <String>[];
      for (var body = 400.0; body <= 640; body += 40) {
        for (var wrapBelow = 369.0; wrapBelow < 400; wrapBelow += 3) {
          height.value = body;
          paged
              ? await showPaged(tester, wrapBelow: wrapBelow, height: body)
              : await open(tester, wrapBelow: wrapBelow, height: height);
          final gesture = await tester.startGesture(tester.getCenter(find.text('Tall')));
          for (var i = 0; i < 6; i++) {
            await gesture.moveBy(Offset(0, drag / 6));
            await tester.pump(const Duration(milliseconds: 16));
          }
          final held = await sizesOver(tester, 6);
          await tester.pump(const Duration(milliseconds: 200));
          await gesture.up();
          for (var i = 0; i < 90; i++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          final settled = await sizesOver(tester, 8);
          if (held.length > 1) restless.add('held, body $body, wraps below $wrapBelow: $held');
          if (settled.length > 1) restless.add('settled, body $body, wraps below $wrapBelow: $settled');
          await tester.pumpWidget(const SizedBox());
        }
      }
      expect(restless, isEmpty);
    });
  }

  testWidgets('a tall paged sheet holds still wherever its text wraps', (tester) async {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = screen;
    addTearDown(tester.view.reset);

    final restless = <String>[];
    for (var body = 420.0; body <= 660; body += 40) {
      for (var wrapBelow = 369.0; wrapBelow < 400; wrapBelow += 3) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => showBubblesPagedSheet<void>(
                    context,
                    builder: (_) => Material(
                      color: Colors.transparent,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const BubblesPagedSheetHeader(title: 'Tall', showClose: true),
                          LayoutBuilder(
                            builder: (_, constraints) => SizedBox(
                              key: const Key('body'),
                              width: double.infinity,
                              height: constraints.maxWidth < wrapBelow ? body + 20 : body,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        final sizes = await sizesOver(tester, 10);
        if (sizes.length > 1) restless.add('paged body $body, wraps below $wrapBelow: $sizes');
        await tester.pumpWidget(const SizedBox());
      }
    }
    expect(restless, isEmpty);
  });

  testWidgets('a tall wrapping fit sheet settles across spring flings, keyboard open/close, and multi-line wraps', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = screen;
    addTearDown(tester.view.reset);

    final restless = <String>[];
    for (final wrapBelow in [371.0, 375.0, 381.0, 389.0, 395.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showBubblesSheet<void>(
                  context,
                  title: 'Tall',
                  swipeDismissible: false,
                  detents: const [BubblesSheetDetent.fit, BubblesSheetDetent.large],
                  builder: (_) => LayoutBuilder(
                    builder: (_, c) => SizedBox(
                      key: const Key('body'),
                      width: double.infinity,
                      // Two wrap thresholds: tests multi-breakpoint reflow too.
                      height: c.maxWidth < wrapBelow
                          ? 540
                          : c.maxWidth < wrapBelow + 6
                          ? 520
                          : 500,
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }

      // Fast spring fling up to large and back down to fit.
      await tester.fling(find.text('Tall'), const Offset(0, -300), 2000);
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final atLarge = await sizesOver(tester, 8);
      if (atLarge.length > 1) restless.add('large wrap=$wrapBelow: $atLarge');

      await tester.fling(find.text('Tall'), const Offset(0, 300), 2000);
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final backAtFit = await sizesOver(tester, 8);
      if (backAtFit.length > 1) restless.add('fit wrap=$wrapBelow: $backAtFit');

      // Keyboard animates open and closed across the wrapping sheet.
      for (var kb = 60.0; kb <= 300; kb += 60) {
        tester.view.viewInsets = FakeViewPadding(bottom: kb);
        await tester.pump(const Duration(milliseconds: 16));
      }
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final kbOpen = await sizesOver(tester, 8);
      if (kbOpen.length > 1) restless.add('kbOpen wrap=$wrapBelow: $kbOpen');

      for (var kb = 240.0; kb >= 0; kb -= 60) {
        tester.view.viewInsets = FakeViewPadding(bottom: kb);
        await tester.pump(const Duration(milliseconds: 16));
      }
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final kbClosed = await sizesOver(tester, 8);
      if (kbClosed.length > 1) restless.add('kbClosed wrap=$wrapBelow: $kbClosed');

      tester.view.resetViewInsets();
      await tester.pumpWidget(const SizedBox());
    }
    expect(restless, isEmpty);
  });

  testWidgets(
    'on Android a tall wrapping fit sheet holds still over the navigation bar',
    (tester) async {
      const phone = Size(412, 915);
      tester.view
        ..devicePixelRatio = 1.0
        ..physicalSize = phone
        ..padding = const FakeViewPadding(top: 52, bottom: 48)
        ..viewPadding = const FakeViewPadding(top: 52, bottom: 48);
      addTearDown(tester.view.reset);

      final restless = <String>[];
      for (var body = 480.0; body <= 680; body += 50) {
        for (var wrapBelow = 381.0; wrapBelow < 412; wrapBelow += 5) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () => showBubblesSheet<void>(
                      context,
                      title: 'Tall',
                      builder: (_) => LayoutBuilder(
                        builder: (_, c) => SizedBox(
                          key: const Key('body'),
                          width: double.infinity,
                          height: c.maxWidth < wrapBelow ? body + 20 : body,
                        ),
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('open'));
          for (var i = 0; i < 60; i++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          final sizes = await sizesOver(tester, 10);
          if (sizes.length > 1) restless.add('android body=$body wrap=$wrapBelow: $sizes');
          await tester.pumpWidget(const SizedBox());
        }
      }
      expect(restless, isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  for (final (label, wrapBelow, heights) in <(String, double, List<double>)>[
    ('after a wrap loop pinned it', 394, [580, 580, 580]),
    ('after a brief grow, shrink and grow', 0, [600, 500, 600]),
  ]) {
    testWidgets('content shrinking $label returns to the floating inset', (tester) async {
      final height = ValueNotifier<double>(200);
      addTearDown(height.dispose);
      await open(tester, wrapBelow: wrapBelow, height: height);
      for (final h in [...heights, 200.0, 200.0, 200.0, 200.0, 200.0, 200.0]) {
        height.value = h;
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();
      final surface = tester.renderObject<RenderClipRRect>(
        find.byWidgetPredicate((w) => w is ClipRRect && w.clipper.runtimeType.toString() == '_SurfaceClipper').first,
      );
      final painted = surface.clipper!.getClip(surface.size);
      expect(painted.width, moreOrLessEquals(screen.width - 32, epsilon: 0.01));
    });
  }

  for (final (paged, navigationBar) in <(bool, double)>[(false, 48), (false, 0), (true, 48), (true, 0)]) {
    testWidgets(
      'on Android a wrapping ${paged ? 'paged' : 'fit'} sheet holds still in landscape with a ${navigationBar.toInt()}px navigation bar',
      (tester) async {
        tester.view
          ..devicePixelRatio = 1.0
          ..physicalSize = const Size(800, 400)
          ..padding = FakeViewPadding(top: 52, bottom: navigationBar)
          ..viewPadding = FakeViewPadding(top: 52, bottom: navigationBar);
        addTearDown(tester.view.reset);

        final restless = <String>[];
        for (var body = 100.0; body <= 300; body += 20) {
          for (var wrapBelow = 770.0; wrapBelow <= 800; wrapBelow += 5) {
            for (final increment in [10.0, 40.0]) {
              await tester.pumpWidget(
                MaterialApp(
                  home: Scaffold(
                    body: Builder(
                      builder: (context) => ElevatedButton(
                        onPressed: () {
                          Widget content(BuildContext _) => LayoutBuilder(
                            builder: (_, c) => SizedBox(
                              key: const Key('body'),
                              width: double.infinity,
                              height: c.maxWidth < wrapBelow ? body + increment : body,
                            ),
                          );
                          unawaited(
                            paged
                                ? showBubblesPagedSheet<void>(context, builder: content)
                                : showBubblesSheet<void>(context, title: 'Tall', builder: content),
                          );
                        },
                        child: const Text('open'),
                      ),
                    ),
                  ),
                ),
              );
              await tester.tap(find.text('open'));
              for (var i = 0; i < 600; i++) {
                await tester.pump(const Duration(milliseconds: 16));
              }
              final sizes = await sizesOver(tester, 12);
              if (sizes.length > 1) restless.add('body=$body wrap=$wrapBelow +$increment: $sizes');
              await tester.pumpWidget(const SizedBox());
            }
          }
        }
        expect(restless, isEmpty);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }
}
