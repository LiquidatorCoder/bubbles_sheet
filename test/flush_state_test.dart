import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:bubbles_sheet/bubbles_sheet.dart';
import 'package:bubbles_sheet/src/flush_offset.dart';
import 'package:bubbles_sheet/src/sheet_physics.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pins [BubblesFlush] state management: no stale pins across page transitions,
/// same-frame shrinks, AnimatedSize, rotation/resize, keyboard lift, Android
/// navigation-bar lift, or downward drags; safe lifecycle on controller dispose
/// or swap; surface corners matching the viewport flush; and parity at detents
/// for non-oscillating sheets.
void main() {
  const screen = Size(400, 800);
  const inset = 16.0;

  tearDown(BubblesDeviceCornerRadius.resetForTesting);

  void sizeView(WidgetTester tester, {Size size = screen, double top = 0, double bottom = 0}) {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = size
      ..padding = FakeViewPadding(top: top, bottom: bottom)
      ..viewPadding = FakeViewPadding(top: top, bottom: bottom);
    addTearDown(tester.view.reset);
  }

  RRect surfaceClip(WidgetTester tester, Finder scope) {
    final clip = find.descendant(
      of: scope,
      matching: find.byWidgetPredicate(
        (w) => w is ClipRRect && w.clipper.runtimeType.toString() == '_SurfaceClipper',
      ),
    );
    final render = tester.renderObject<RenderClipRRect>(clip.first);
    final local = render.clipper!.getClip(render.size);
    return local.shift(render.localToGlobal(Offset.zero));
  }

  testWidgets('paged sheet moving from a tall page to a short page returns to the floating inset', (tester) async {
    sizeView(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showBubblesPagedSheet<void>(
                context,
                builder: (pageCtx) => Material(
                  color: Colors.transparent,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const BubblesPagedSheetHeader(title: 'Tall', showClose: true),
                      ElevatedButton(
                        onPressed: () => Navigator.of(pageCtx).push(
                          PagedSheetRoute<void>(
                            builder: (_) => const Material(
                              color: Colors.transparent,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  BubblesPagedSheetHeader(title: 'Short', showBack: true),
                                  SizedBox(height: 150, width: double.infinity),
                                ],
                              ),
                            ),
                          ),
                        ),
                        child: const Text('next'),
                      ),
                      const SizedBox(height: 550, width: double.infinity),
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
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(BubblesPagedSheetSurface)).width, greaterThan(390));

    await tester.tap(find.text('next'));
    await tester.pumpAndSettle();
    final shortRect = tester.getRect(find.byType(BubblesPagedSheetSurface));
    expect(shortRect.left, moreOrLessEquals(inset, epsilon: 0.5));
    expect(shortRect.width, moreOrLessEquals(screen.width - 2 * inset, epsilon: 0.5));

    // Popping back to the tall page restores the wider flush width.
    await tester.tap(find.byIcon(const BubblesSheetThemeData().backIcon));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(BubblesPagedSheetSurface)).width, greaterThan(390));
  });

  testWidgets('paged sheet moving between a short page and a tall wrapping page holds still and returns floating', (
    tester,
  ) async {
    sizeView(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showBubblesPagedSheet<void>(
                context,
                builder: (pageCtx) => Material(
                  color: Colors.transparent,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const BubblesPagedSheetHeader(title: 'Short', showClose: true),
                      ElevatedButton(
                        onPressed: () => Navigator.of(pageCtx).push(
                          PagedSheetRoute<void>(
                            builder: (_) => Material(
                              color: Colors.transparent,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const BubblesPagedSheetHeader(title: 'TallWrap', showBack: true),
                                  LayoutBuilder(
                                    builder: (_, c) => SizedBox(
                                      key: const Key('tall-body'),
                                      width: double.infinity,
                                      height: c.maxWidth < 375 ? 520 : 480,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        child: const Text('next'),
                      ),
                      const SizedBox(height: 150, width: double.infinity),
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
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(BubblesPagedSheetSurface)).left, moreOrLessEquals(inset, epsilon: 0.5));

    await tester.tap(find.text('next'));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final sizes = <Size>{};
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      sizes.add(tester.getSize(find.byKey(const Key('tall-body'))));
    }
    expect(sizes.length, 1);

    await tester.tap(find.byIcon(const BubblesSheetThemeData().backIcon));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(BubblesPagedSheetSurface)).left, moreOrLessEquals(inset, epsilon: 0.5));
  });

  testWidgets('content that shrinks in the same frame as a width increase returns to the floating inset', (
    tester,
  ) async {
    sizeView(tester);
    final height = ValueNotifier<double>(200);
    addTearDown(height.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showBubblesSheet<void>(
                context,
                title: 'SameFrame',
                builder: (_) => ValueListenableBuilder<double>(
                  valueListenable: height,
                  builder: (_, h, _) => SizedBox(key: const Key('body'), width: double.infinity, height: h),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(surfaceClip(tester, find.byType(Sheet)).left, inset);

    // Grow to 600: layout runs and updates flush (> 0) for the next frame.
    height.value = 600;
    await tester.pump();
    // Shrink back to 200 in the exact same frame that the wider inset applies.
    height.value = 200;
    await tester.pumpAndSettle();

    expect(surfaceClip(tester, find.byType(Sheet)).left, moreOrLessEquals(inset, epsilon: 0.5));
  });

  testWidgets('AnimatedSize shrinking updates smoothly without stalling or leaving a stale inset', (tester) async {
    sizeView(tester);
    final height = ValueNotifier<double>(600);
    addTearDown(height.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showBubblesSheet<void>(
                context,
                title: 'Anim',
                builder: (_) => ValueListenableBuilder<double>(
                  valueListenable: height,
                  builder: (_, h, _) => AnimatedSize(
                    duration: const Duration(milliseconds: 160),
                    child: SizedBox(key: const Key('body'), width: double.infinity, height: h),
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
    await tester.pumpAndSettle();

    // Shrink across the flush band (600 -> 500) and verify the sheet width
    // steps smoothly on each frame rather than stalling on alternate frames.
    height.value = 500;
    await tester.pump();
    final widths = <double>[];
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      widths.add(surfaceClip(tester, find.byType(Sheet)).width);
    }
    var changes = 0;
    for (var i = 1; i < widths.length; i++) {
      expect(widths[i], lessThanOrEqualTo(widths[i - 1] + 0.01));
      if (widths[i] < widths[i - 1] - 0.05) changes++;
    }
    expect(changes, greaterThanOrEqualTo(7), reason: 'sheet width should step smoothly each frame: $widths');

    // Grow then reverse mid-flight to 350 (350 + 74 header = 424 < begin 470.4):
    // must return cleanly to the full floating inset with no stale pin.
    height.value = 600;
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    height.value = 350;
    await tester.pumpAndSettle();
    expect(
      surfaceClip(tester, find.byType(Sheet)).width,
      moreOrLessEquals(screen.width - 2 * inset, epsilon: 0.01),
    );
  });

  testWidgets('rotating or resizing the window updates the inset even when content height is unchanged', (
    tester,
  ) async {
    // Landscape (800 x 400): 354px sheet fills ~90% -> flush.
    sizeView(tester, size: const Size(800, 400));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showBubblesSheet<void>(
                context,
                title: 'Rotate',
                detents: const [BubblesSheetDetent.fit],
                builder: (_) => const SizedBox(key: Key('body'), width: double.infinity, height: 280),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(surfaceClip(tester, find.byType(Sheet)).left, moreOrLessEquals(0, epsilon: 0.5));

    // Rotate to portrait (400 x 800): 354px is below begin -> floats.
    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpAndSettle();
    expect(surfaceClip(tester, find.byType(Sheet)).left, moreOrLessEquals(inset, epsilon: 0.5));

    // Rotate back to landscape (800 x 400): flushes again.
    tester.view.physicalSize = const Size(800, 400);
    await tester.pumpAndSettle();
    expect(surfaceClip(tester, find.byType(Sheet)).left, moreOrLessEquals(0, epsilon: 0.5));

    // Exact 2:1 aspect-ratio resize (+400w, +200h): 354px on 600h is 59% -> floats.
    tester.view.physicalSize = const Size(1200, 600);
    await tester.pumpAndSettle();
    expect(surfaceClip(tester, find.byType(Sheet)).left, moreOrLessEquals(inset, epsilon: 0.5));
  });

  testWidgets(
    'on Android, dragging a floating fit sheet to large and back returns to the full floating inset',
    (tester) async {
      const phone = Size(412, 915);
      sizeView(tester, size: phone, top: 52, bottom: 48);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showBubblesSheet<void>(
                  context,
                  title: 'Android',
                  swipeDismissible: false,
                  detents: const [BubblesSheetDetent.fit, BubblesSheetDetent.large],
                  builder: (_) => const SizedBox(key: Key('body'), width: double.infinity, height: 440),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(surfaceClip(tester, find.byType(Sheet)).left, moreOrLessEquals(inset, epsilon: 0.5));

      await tester.fling(find.text('Android'), const Offset(0, -400), 1500);
      await tester.pumpAndSettle();
      expect(surfaceClip(tester, find.byType(Sheet)).left, moreOrLessEquals(0, epsilon: 0.5));

      await tester.fling(find.text('Android'), const Offset(0, 400), 1500);
      await tester.pumpAndSettle();
      expect(surfaceClip(tester, find.byType(Sheet)).left, moreOrLessEquals(inset, epsilon: 0.5));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('a long scrolling fit list floats above an animating keyboard and returns flush when it closes', (
    tester,
  ) async {
    sizeView(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showBubblesSheet<void>(
                context,
                title: 'List',
                detents: const [BubblesSheetDetent.fit, BubblesSheetDetent.large],
                builder: (_) => ListView.builder(
                  itemCount: 40,
                  itemBuilder: (_, i) => ListTile(title: Text('Row $i')),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(surfaceClip(tester, find.byType(Sheet)).left, moreOrLessEquals(0, epsilon: 0.5));

    for (var kb = 60.0; kb <= 360.0; kb += 60.0) {
      tester.view.viewInsets = FakeViewPadding(bottom: kb);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
    expect(surfaceClip(tester, find.byType(Sheet)).left, moreOrLessEquals(inset, epsilon: 0.5));

    for (var kb = 300.0; kb >= 0.0; kb -= 60.0) {
      tester.view.viewInsets = FakeViewPadding(bottom: kb);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
    expect(surfaceClip(tester, find.byType(Sheet)).left, moreOrLessEquals(0, epsilon: 0.5));
  });

  testWidgets('a fit sheet whose unwrapped height drops below flush begin floats cleanly at medium', (tester) async {
    sizeView(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showBubblesSheet<void>(
                context,
                title: 'WrapBelowBegin',
                swipeDismissible: false,
                detents: const [BubblesSheetDetent.medium, BubblesSheetDetent.fit, BubblesSheetDetent.large],
                initialDetent: BubblesSheetDetent.fit,
                builder: (_) => LayoutBuilder(
                  builder: (_, c) => SizedBox(
                    key: const Key('body'),
                    width: double.infinity,
                    // Header is 74: narrow = 524 (> begin 470), wide = 464 (< begin 470).
                    height: c.maxWidth < 372 ? 450 : 390,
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
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(tester.getCenter(find.text('WrapBelowBegin')));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, 8));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(surfaceClip(tester, find.byType(Sheet)).left, moreOrLessEquals(inset, epsilon: 0.5));
  });

  testWidgets('swapping the controller on BubblesPagedSheetViewport and Surface follows the new controller', (
    tester,
  ) async {
    sizeView(tester);
    final c1 = SheetController();
    final c2 = SheetController();
    final c3 = SheetController();
    addTearDown(c1.dispose);
    addTearDown(c2.dispose);
    addTearDown(c3.dispose);
    final active = ValueNotifier<SheetController>(c1);
    addTearDown(active.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<SheetController>(
          valueListenable: active,
          builder: (_, controller, _) => BubblesPagedSheetViewport(
            controller: controller,
            child: Sheet(
              controller: controller,
              snapGrid: const SheetSnapGrid.single(snap: SheetOffset(1)),
              decoration: SheetDecorationBuilder(
                size: SheetSize.stretch,
                builder: (_, child) => BubblesPagedSheetSurface(controller: controller, child: child),
              ),
              child: SizedBox(
                key: const Key('body'),
                height: identical(controller, c1) ? 200 : 750,
                width: double.infinity,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const Key('body'))).width, moreOrLessEquals(screen.width - 2 * inset));

    // Swap controller with a height change (200 -> 750).
    active.value = c2;
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const Key('body'))).width, moreOrLessEquals(screen.width, epsilon: 0.5));

    // Swap controller WITHOUT an offset/height change (750 -> 750): scheduleSync still picks up metrics.
    active.value = c3;
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const Key('body'))).width, moreOrLessEquals(screen.width, epsilon: 0.5));
    expect(surfaceClip(tester, find.byType(BubblesPagedSheetSurface)).blRadiusX, moreOrLessEquals(0, epsilon: 0.5));
  });

  testWidgets('BubblesFlush handles controller disposed before or after viewport and callbacks after dispose', (
    tester,
  ) async {
    sizeView(tester);

    // 1. Disposing BubblesFlush while a post-frame callback is queued must not
    // touch the controller or notify listeners.
    final c1 = _CountingSheetController();
    addTearDown(c1.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: SheetViewport(
          child: Sheet(
            controller: c1,
            snapGrid: const SheetSnapGrid.single(snap: SheetOffset(1)),
            child: const SizedBox(height: 600, width: double.infinity),
          ),
        ),
      ),
    );
    await tester.pump();
    final flush = BubblesFlush(c1);
    var notifications = 0;
    flush
      ..addListener(() => notifications++)
      ..scheduleSync(resetPin: true)
      ..dispose();
    final readsAfterDispose = c1.metricsReads;
    await tester.pump();
    expect(c1.metricsReads, readsAfterDispose);
    expect(notifications, 0);
    expect(tester.takeException(), isNull);

    // 2. Controller disposed BEFORE viewport unmounts.
    final c2 = SheetController();
    await tester.pumpWidget(
      MaterialApp(
        home: BubblesPagedSheetViewport(
          controller: c2,
          child: Sheet(
            controller: c2,
            snapGrid: const SheetSnapGrid.single(snap: SheetOffset(1)),
            child: const SizedBox(height: 600, width: double.infinity),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    c2.dispose();
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.takeException(), isNull);

    // 3. Viewport unmounts BEFORE controller is disposed (including during resize).
    final c3 = SheetController();
    await tester.pumpWidget(
      MaterialApp(
        home: BubblesPagedSheetViewport(
          controller: c3,
          child: Sheet(
            controller: c3,
            snapGrid: const SheetSnapGrid.single(snap: SheetOffset(1)),
            child: const SizedBox(height: 600, width: double.infinity),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(800, 400);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    c3.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets('surface bottom corners stay locked to viewport flush when a wrapping sheet pins', (tester) async {
    sizeView(tester);

    // Square display on a paged sheet: narrow 724 (> end 720 -> flush 1, inset 0),
    // wide 664 (raw flush 0.77 < 0.99). Surface must still square off at inset 0.
    BubblesDeviceCornerRadius.setValueForTesting(0);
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
                      const BubblesPagedSheetHeader(title: 'FlushWrap', showClose: true),
                      LayoutBuilder(
                        builder: (_, c) => SizedBox(
                          width: double.infinity,
                          // Wrap cliff at 396 so raw wide flush (~0.77 -> w=392.5) rewraps
                          // and pins at flush = 1.0 (w=400, inset=0).
                          height: c.maxWidth < 396 ? 650 : 590,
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
    await tester.pumpAndSettle();

    final pagedRect = tester.getRect(find.byType(BubblesPagedSheetSurface));
    final pagedClip = surfaceClip(tester, find.byType(BubblesPagedSheetSurface));
    expect(pagedRect.left, moreOrLessEquals(0, epsilon: 0.5));
    expect(pagedClip.blRadiusX, moreOrLessEquals(0, epsilon: 0.5));

    // Curved display on a modal fit-only sheet: bottom radius must stay concentric
    // with the painted inset (bottomRadius + inset == deviceRadius).
    await tester.pumpWidget(const SizedBox());
    const deviceRadius = 55.0;
    BubblesDeviceCornerRadius.setValueForTesting(deviceRadius);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showBubblesSheet<void>(
                context,
                title: 'CurvedWrap',
                detents: const [BubblesSheetDetent.fit],
                builder: (_) => LayoutBuilder(
                  builder: (_, c) => SizedBox(
                    width: double.infinity,
                    // Header 74: the content stays at 368 wide, so 624 tall (flush
                    // ~0.64 -> inset ~5.8), and never crosses the cliff at 385.
                    height: c.maxWidth < 385 ? 550 : 470,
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
    await tester.pumpAndSettle();

    final modalClip = surfaceClip(tester, find.byType(Sheet));
    final currentInset = modalClip.left;
    expect(currentInset, greaterThan(1));
    expect(currentInset, lessThan(inset - 1));
    final expectedBottomRadius = math.max(deviceRadius - currentInset, const BubblesSheetMetrics().topRadius);
    expect(modalClip.blRadiusX, moreOrLessEquals(expectedBottomRadius, epsilon: 0.5));
  });

  testWidgets('ticker (animateTo) and drag notifications interleaved with layout do not leave stale pins', (
    tester,
  ) async {
    sizeView(tester);
    final controller = SheetController();
    addTearDown(controller.dispose);
    final height = ValueNotifier<double>(600);
    addTearDown(height.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: BubblesPagedSheetViewport(
          controller: controller,
          child: Sheet(
            controller: controller,
            snapGrid: const SheetSnapGrid(
              snaps: [SheetOffset(1), SheetOffset.proportionalToViewport(0.95)],
            ),
            child: ValueListenableBuilder<double>(
              valueListenable: height,
              builder: (_, h, _) => SizedBox(key: const Key('body'), height: h, width: double.infinity),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Ticker-driven animation (transientCallbacks) upward while content shrinks mid-flight.
    unawaited(
      controller.animateTo(
        const SheetOffset.proportionalToViewport(0.95),
        duration: const Duration(milliseconds: 160),
      ),
    );
    await tester.pump(const Duration(milliseconds: 32));
    height.value = 200;
    await tester.pumpAndSettle();
    // At 0.95 viewport height the sheet is flush.
    expect(tester.getSize(find.byKey(const Key('body'))).width, moreOrLessEquals(screen.width, epsilon: 0.5));

    // Ticker-driven animation back down to fit (200px): must float at full inset.
    unawaited(controller.animateTo(const SheetOffset(1), duration: const Duration(milliseconds: 160)));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const Key('body'))).width,
      moreOrLessEquals(screen.width - 2 * inset, epsilon: 0.5),
    );
  });

  testWidgets('non-oscillating sheets match raw offset-driven flush at fit, medium, and large detents', (tester) async {
    sizeView(tester);
    BubblesDeviceCornerRadius.setValueForTesting(55);

    Future<({double left, double bottomRadius})> measure({
      required List<BubblesSheetDetent> detents,
      required double bodyHeight,
      BubblesSheetDetent? initialDetent,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showBubblesSheet<void>(
                  context,
                  title: 'Parity',
                  detents: detents,
                  initialDetent: initialDetent,
                  builder: (_) => SizedBox(width: double.infinity, height: bodyHeight),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final clip = surfaceClip(tester, find.byType(Sheet));
      await tester.pumpWidget(const SizedBox());
      return (left: clip.left, bottomRadius: clip.blRadiusX);
    }

    // Short fit (below begin): flush = 0, inset = 16, bottomRadius = 55 - 16 = 39.
    final shortFit = await measure(detents: const [BubblesSheetDetent.fit, BubblesSheetDetent.large], bodyHeight: 200);
    expect(shortFit.left, moreOrLessEquals(inset, epsilon: 0.5));
    expect(shortFit.bottomRadius, moreOrLessEquals(39, epsilon: 0.5));

    // Mid-band fit (body 500 + header 74 = 574 on viewport 784 -> flush = (574 - 470.4) / 235.2 = 0.4405).
    final midFit = await measure(detents: const [BubblesSheetDetent.fit, BubblesSheetDetent.large], bodyHeight: 500);
    const expectedFlush = (574.0 - 784.0 * kBubblesFlushBegin) / (784.0 * (kBubblesFlushEnd - kBubblesFlushBegin));
    final expectedInset = lerpDouble(inset, 0, expectedFlush)!;
    expect(midFit.left, moreOrLessEquals(expectedInset, epsilon: 0.5));
    expect(midFit.bottomRadius, moreOrLessEquals(55 - expectedInset, epsilon: 0.5));

    // Medium detent (0.55 < 0.6): flush = 0, inset = 16, bottomRadius = 39.
    final medium = await measure(
      detents: const [BubblesSheetDetent.medium, BubblesSheetDetent.large],
      bodyHeight: 900,
    );
    expect(medium.left, moreOrLessEquals(inset, epsilon: 0.5));
    expect(medium.bottomRadius, moreOrLessEquals(39, epsilon: 0.5));

    // Large detent: flush = 1, inset = 0, bottomRadius = 0 (parked at max with hasLarge).
    final large = await measure(
      detents: const [BubblesSheetDetent.medium, BubblesSheetDetent.large],
      initialDetent: BubblesSheetDetent.large,
      bodyHeight: 900,
    );
    expect(large.left, moreOrLessEquals(0, epsilon: 0.5));
    expect(large.bottomRadius, moreOrLessEquals(0, epsilon: 0.5));
  });

  Future<void> pumpOpener(
    WidgetTester tester,
    void Function(BuildContext) show, {
    Widget Function(Widget)? wrap,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: wrap == null ? null : (_, child) => wrap(child!),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(onPressed: () => show(context), child: const Text('open')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
  }

  const mediumOffset = SheetOffset.proportionalToViewport(kBubblesMediumFraction);
  const largeOffset = SheetOffset.proportionalToViewport(0.99);

  /// Shows [body] under a header as tall as the modal one, in the paged chrome
  /// around a sheet with the modal's physics that rests at each of [snaps] and
  /// starts at the height of its content.
  ///
  /// The content of a modal `fit` sheet keeps one width, so the paged chrome is
  /// where content still rewraps with the inset, and pins it.
  Future<void> pumpPaged(
    WidgetTester tester,
    String title,
    Widget body, {
    List<SheetOffset> snaps = const [SheetOffset(1)],
  }) async {
    final controller = SheetController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: BubblesPagedSheetViewport(
          controller: controller,
          child: Sheet(
            controller: controller,
            snapGrid: BubblesMomentumSnapGrid(snaps: snaps),
            physics: const BubblesSheetPhysics(),
            decoration: SheetDecorationBuilder(
              size: SheetSize.stretch,
              builder: (_, child) => BubblesPagedSheetSurface(controller: controller, child: child),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(height: 74, child: Center(child: Text(title))),
                  Flexible(child: body),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Finder surfaceOf({required bool paged}) => paged ? find.byType(BubblesPagedSheetSurface) : find.byType(Sheet);

  Widget wrappingBody(double narrow, double wide) => LayoutBuilder(
    builder: (_, c) => SizedBox(
      key: const Key('body'),
      width: double.infinity,
      height: c.maxWidth < 385 ? narrow : wide,
    ),
  );

  testWidgets('a wrapping placeholder replaced by short content returns to the floating inset', (tester) async {
    sizeView(tester);
    final loaded = ValueNotifier<bool>(false);
    addTearDown(loaded.dispose);
    await pumpOpener(
      tester,
      (context) => showBubblesSheet<void>(
        context,
        title: 'Loading',
        builder: (_) => ValueListenableBuilder<bool>(
          valueListenable: loaded,
          builder: (_, done, _) => done ? const SizedBox(width: double.infinity, height: 150) : wrappingBody(550, 470),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    loaded.value = true;
    await tester.pumpAndSettle();
    expect(surfaceClip(tester, find.byType(Sheet)).left, moreOrLessEquals(inset, epsilon: 0.5));
  });

  testWidgets('content shrinking mid-drag on a wrapping sheet returns to the floating inset', (tester) async {
    sizeView(tester);
    final loaded = ValueNotifier<bool>(false);
    addTearDown(loaded.dispose);
    await pumpOpener(
      tester,
      (context) => showBubblesSheet<void>(
        context,
        title: 'Drag',
        swipeDismissible: false,
        detents: const [BubblesSheetDetent.medium, BubblesSheetDetent.fit, BubblesSheetDetent.large],
        initialDetent: BubblesSheetDetent.fit,
        builder: (_) => ValueListenableBuilder<bool>(
          valueListenable: loaded,
          builder: (_, done, _) =>
              done ? const SizedBox(key: Key('body'), width: double.infinity, height: 150) : wrappingBody(550, 470),
        ),
      ),
    );
    await tester.pumpAndSettle();
    double bodyHeight() => tester.getSize(find.byKey(const Key('body'))).height;
    expect(bodyHeight(), 550);

    final gesture = await tester.startGesture(tester.getCenter(find.text('Drag')));
    // Down, back up while the body shrinks to 150, then down to below the height
    // where a sheet starts to go flush.
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(const Offset(0, 8));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(bodyHeight(), 550);
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(0, -10));
      loaded.value = true;
      await tester.pump(const Duration(milliseconds: 16));
    }
    for (var i = 0; i < 14; i++) {
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(surfaceClip(tester, find.byType(Sheet)).left, moreOrLessEquals(inset, epsilon: 0.5));
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('content shrinking mid-drag on a wrapping paged sheet returns to the floating inset', (tester) async {
    sizeView(tester);
    final loaded = ValueNotifier<bool>(false);
    addTearDown(loaded.dispose);
    await pumpPaged(
      tester,
      'Drag',
      ValueListenableBuilder<bool>(
        valueListenable: loaded,
        builder: (_, done, _) =>
            done ? const SizedBox(key: Key('body'), width: double.infinity, height: 150) : wrappingBody(550, 470),
      ),
      snaps: const [mediumOffset, SheetOffset(1), largeOffset],
    );
    await tester.pumpAndSettle();
    double bodyHeight() => tester.getSize(find.byKey(const Key('body'))).height;
    expect(bodyHeight(), 470);

    final gesture = await tester.startGesture(tester.getCenter(find.text('Drag')));
    // Down until the body rewraps, back up while it shrinks to 150, then down to
    // below the height where a sheet starts to go flush.
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(const Offset(0, 8));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(bodyHeight(), 550);
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(0, -10));
      loaded.value = true;
      await tester.pump(const Duration(milliseconds: 16));
    }
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(surfaceClip(tester, surfaceOf(paged: true)).left, moreOrLessEquals(inset, epsilon: 0.5));
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a wrapping medium-large sheet dragged again from medium moves its inset smoothly', (tester) async {
    sizeView(tester);
    await pumpOpener(
      tester,
      (context) => showBubblesSheet<void>(
        context,
        title: 'Medium',
        swipeDismissible: false,
        detents: const [BubblesSheetDetent.medium, BubblesSheetDetent.large],
        builder: (_) => wrappingBody(546, 466),
      ),
    );
    await tester.pumpAndSettle();

    var gesture = await tester.startGesture(tester.getCenter(find.text('Medium')));
    for (var i = 0; i < 28; i++) {
      await gesture.moveBy(Offset(0, i < 18 ? -10 : 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await tester.pumpAndSettle();

    gesture = await tester.startGesture(tester.getCenter(find.text('Medium')));
    var left = surfaceClip(tester, find.byType(Sheet)).left;
    var largest = 0.0;
    for (var i = 0; i < 60; i++) {
      await gesture.moveBy(const Offset(0, -5));
      await tester.pump(const Duration(milliseconds: 16));
      final next = surfaceClip(tester, find.byType(Sheet)).left;
      largest = math.max(largest, (next - left).abs());
      left = next;
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(largest, lessThan(2));
  });

  for (final paged in [false, true]) {
    testWidgets('changing the theme inset on an open ${paged ? 'paged' : 'modal'} sheet updates the inset', (
      tester,
    ) async {
      sizeView(tester);
      final themeInset = ValueNotifier<double>(inset);
      addTearDown(themeInset.dispose);
      void show(BuildContext context) {
        const body = SizedBox(width: double.infinity, height: 500);
        if (paged) {
          unawaited(showBubblesPagedSheet<void>(context, builder: (_) => body));
        } else {
          unawaited(showBubblesSheet<void>(context, title: 'Theme', builder: (_) => body));
        }
      }

      Widget themed(Widget child) => ValueListenableBuilder<double>(
        valueListenable: themeInset,
        builder: (context, value, _) => Theme(
          data: Theme.of(context).copyWith(
            extensions: [BubblesSheetThemeData(metrics: BubblesSheetMetrics(inset: value))],
          ),
          child: child,
        ),
      );
      final surface = paged ? find.byType(BubblesPagedSheetSurface) : find.byType(Sheet);

      await pumpOpener(tester, show, wrap: themed);
      await tester.pumpAndSettle();
      // The modal header adds 74 to the 500px body.
      final content = paged ? 500.0 : 574.0;
      double flushOn(double viewport) =>
          ((content - viewport * kBubblesFlushBegin) / (viewport * (kBubblesFlushEnd - kBubblesFlushBegin))).clamp(
            0,
            1,
          );
      final before = flushOn(800 - inset);
      themeInset.value = 48;
      await tester.pumpAndSettle();
      // One re-evaluation, on the viewport the new inset leaves at the old flush.
      final after = flushOn(800 - 48 * (1 - before));
      expect(surfaceClip(tester, surface).left, moreOrLessEquals(48 * (1 - after), epsilon: 0.5));
    });
  }

  Future<void> frames(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  /// A fit body whose height steps up as it narrows below each width.
  Widget steps(List<(double, double)> below, double widest) => LayoutBuilder(
    builder: (_, c) => SizedBox(
      key: const Key('body'),
      width: double.infinity,
      height: below.where((s) => c.maxWidth < s.$1).firstOrNull?.$2 ?? widest,
    ),
  );

  for (final (paged, pattern) in [
    (false, [false, true, false]),
    (true, [true, false, true, false]),
  ]) {
    for (final period in [0, 1, 2, 3, 4, 10, 30]) {
      final pace = period == 0 ? 'settling between' : 'every $period frames';
      testWidgets('a non-wrapping ${paged ? 'paged' : 'modal'} sheet toggled $pace ends floating', (tester) async {
        sizeView(tester);
        final expanded = ValueNotifier<bool>(!pattern.first);
        addTearDown(expanded.dispose);
        final body = ValueListenableBuilder<bool>(
          valueListenable: expanded,
          builder: (_, open, _) => SizedBox(width: double.infinity, height: open ? (period == 0 ? 700 : 600) : 200),
        );
        await pumpOpener(
          tester,
          (context) => unawaited(
            paged
                ? showBubblesPagedSheet<void>(context, builder: (_) => body)
                : showBubblesSheet<void>(context, title: 'Toggle', builder: (_) => body),
          ),
        );
        await tester.pumpAndSettle();
        final toggles = period == 0 ? pattern : [for (var i = 0; i < 12; i++) i.isEven, false];
        for (final open in toggles) {
          expanded.value = open;
          period == 0 ? await tester.pumpAndSettle() : await frames(tester, period);
        }
        await tester.pumpAndSettle();
        final surface = paged ? find.byType(BubblesPagedSheetSurface) : find.byType(Sheet);
        expect(surfaceClip(tester, surface).left, moreOrLessEquals(inset, epsilon: 0.5));
      });
    }
  }

  testWidgets('a pinned wrapping paged sheet does not alternate while the keyboard slides', (tester) async {
    sizeView(tester);
    await pumpPaged(tester, 'Keyboard', wrappingBody(550, 470));
    await tester.pumpAndSettle();
    for (final slide in [
      [for (var kb = 20.0; kb <= 300; kb += 20) kb],
      [for (var kb = 280.0; kb >= 0; kb -= 20) kb],
    ]) {
      final widths = <double>[tester.getSize(find.byKey(const Key('body'))).width];
      for (final kb in slide) {
        tester.view.viewInsets = FakeViewPadding(bottom: kb);
        await frames(tester, 1);
        widths.add(tester.getSize(find.byKey(const Key('body'))).width);
      }
      await frames(tester, 10);
      widths.add(tester.getSize(find.byKey(const Key('body'))).width);
      var reversals = 0;
      var heading = 0.0;
      for (var i = 1; i < widths.length; i++) {
        final step = widths[i] - widths[i - 1];
        if (step.abs() < 0.5) continue;
        if (heading != 0 && step.sign != heading) reversals++;
        heading = step.sign;
      }
      expect(reversals, lessThanOrEqualTo(1), reason: '$widths');
    }
    tester.view.resetViewInsets();
  });

  testWidgets('a wrap point a hair under the full width still settles', (tester) async {
    sizeView(tester);
    await pumpPaged(tester, 'Hair', steps([(400, 665.98)], 645.98));
    await frames(tester, 90);
    final sizes = <Size>{};
    for (var i = 0; i < 10; i++) {
      await frames(tester, 1);
      sizes.add(tester.getSize(find.byKey(const Key('body'))));
    }
    expect(sizes, hasLength(1));
  });

  /// Drags the sheet and returns its left edge on every frame, starting at rest:
  /// the painted edge, or the box's for a sheet with no painted surface.
  Future<List<double>> dragged(WidgetTester tester, Finder surface, Offset at, double step, int count) async {
    double left() => find.descendant(of: surface, matching: find.byType(ClipRRect)).evaluate().isEmpty
        ? tester.getRect(surface).left
        : surfaceClip(tester, surface).left;
    final gesture = await tester.startGesture(at);
    final lefts = [left()];
    for (var i = 0; i < count; i++) {
      await gesture.moveBy(Offset(0, step));
      await frames(tester, 1);
      lefts.add(left());
    }
    await gesture.up();
    await tester.pumpAndSettle();
    return lefts;
  }

  double largestJump(List<double> lefts) =>
      [for (var i = 1; i < lefts.length; i++) (lefts[i] - lefts[i - 1]).abs()].reduce(math.max);

  const medium = BubblesSheetDetent.medium;
  const fit = BubblesSheetDetent.fit;
  const large = BubblesSheetDetent.large;

  const offsets = {medium: mediumOffset, fit: SheetOffset(1), large: largeOffset};

  /// Opens a wrapping [body] at its own height, as a paged or a modal sheet.
  Future<void> pumpWrapping(
    WidgetTester tester,
    String? title,
    Widget body, {
    required bool paged,
    required List<BubblesSheetDetent> detents,
  }) => paged
      ? pumpPaged(tester, title ?? '', body, snaps: [for (final detent in detents) offsets[detent]!])
      : pumpOpener(
          tester,
          (context) => showBubblesSheet<void>(
            context,
            title: title,
            swipeDismissible: false,
            detents: detents,
            initialDetent: fit,
            builder: (_) => body,
          ),
        );

  for (final (paged, label, size, detents, body, reaches) in [
    for (final paged in [false, true]) ...[
      (paged, 'shorter than medium', screen, [medium, fit, large], [(385.0, 550.0), (0.0, 350.0)], inset),
      (
        paged,
        'shorter than medium in landscape',
        const Size(800, 400),
        [fit, large],
        [(785.0, 240.0), (0.0, 140.0)],
        7.0,
      ),
      (paged, 'just above medium', screen, [medium, fit, large], [(385.0, 550.0), (0.0, 365.0)], inset),
    ],
  ]) {
    testWidgets(
      'dragging down a ${paged ? 'pinned paged' : 'fit'} sheet $label moves the inset smoothly toward floating',
      (tester) async {
        sizeView(tester, size: size);
        await pumpWrapping(tester, 'Down', steps([body.first], body.last.$2), paged: paged, detents: detents);
        await tester.pumpAndSettle();
        final lefts = await dragged(tester, surfaceOf(paged: paged), tester.getCenter(find.text('Down')), 3, 120);
        expect(largestJump(lefts), lessThan(2), reason: '$lefts');
        // In landscape fit is the lowest detent and rises with the rewrapped body,
        // so the rubber band leaves the sheet too little travel to float fully.
        expect(lefts.reduce(math.max), greaterThan(reaches - 0.5));
      },
    );
  }

  for (final (paged, label, detents, below, widest, step) in [
    for (final paged in [false, true]) ...[
      (paged, 'down through three heights', [medium, fit, large], [(375.0, 590.0), (385.0, 550.0)], 470.0, 3.0),
      (paged, 'down fast through three heights', [medium, fit, large], [(375.0, 600.0), (387.0, 550.0)], 470.0, 5.0),
      (paged, 'up through three heights', [fit, large], [(385.0, 550.0), (394.0, 480.0)], 440.0, -10.0),
    ],
  ]) {
    testWidgets('dragging a ${paged ? 'paged' : 'fit'} sheet $label moves the inset smoothly and one way', (
      tester,
    ) async {
      sizeView(tester);
      await pumpWrapping(tester, 'Three', steps(below, widest), paged: paged, detents: detents);
      await tester.pumpAndSettle();
      final count = step < 0 ? 30 : 60;
      final lefts = await dragged(tester, surfaceOf(paged: paged), tester.getCenter(find.text('Three')), step, count);
      expect(largestJump(lefts), lessThan(step.abs() > 5 ? 4 : 2), reason: '$lefts');
      for (var i = 1; i < lefts.length; i++) {
        expect((lefts[i] - lefts[i - 1]) * step.sign, greaterThan(-0.2), reason: '$lefts');
      }
    });
  }

  testWidgets(
    'on Android, dragging a wrapping paged sheet whose content ignores the navigation bar is smooth',
    (tester) async {
      sizeView(tester, size: const Size(412, 915), top: 52, bottom: 48);
      final controller = SheetController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: BubblesPagedSheetViewport(
            controller: controller,
            child: Sheet(
              controller: controller,
              snapGrid: const SheetSnapGrid(snaps: [SheetOffset(1), SheetOffset.proportionalToViewport(0.95)]),
              child: steps([(385, 620)], 520),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final body = find.byKey(const Key('body'));
      final lefts = await dragged(tester, body, tester.getCenter(body), -10, 40);
      expect(largestJump(lefts), lessThan(4), reason: '$lefts');
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  Future<void> slideKeyboard(WidgetTester tester, double from, double to, {bool settle = true}) async {
    for (var i = 1; i <= (to - from).abs() / 20; i++) {
      tester.view.viewInsets = FakeViewPadding(bottom: from + (to - from).sign * 20 * i);
      await frames(tester, 1);
    }
    tester.view.viewInsets = FakeViewPadding(bottom: to);
    if (settle) await tester.pumpAndSettle();
  }

  for (final (label, platform, size, top, bar, up, dip, paged, scrollView) in [
    ('modal list', TargetPlatform.iOS, screen, 0.0, 0.0, 300.0, 200.0, false, false),
    ('paged list', TargetPlatform.iOS, screen, 0.0, 0.0, 300.0, 200.0, true, false),
    ('iPhone list', TargetPlatform.iOS, const Size(390, 844), 0.0, 0.0, 336.0, 240.0, false, false),
    ('Android list', TargetPlatform.android, const Size(412, 915), 52.0, 48.0, 300.0, 200.0, false, false),
    ('scroll view', TargetPlatform.iOS, screen, 0.0, 0.0, 300.0, 200.0, false, true),
  ]) {
    testWidgets(
      'a $label returns flush after the keyboard dips and closes',
      (tester) async {
        sizeView(tester, size: size, top: top, bottom: bar);
        final body = scrollView
            ? const SingleChildScrollView(child: SizedBox(width: double.infinity, height: 900))
            : ListView.builder(itemCount: 40, itemBuilder: (_, i) => ListTile(title: Text('Row $i')));
        await pumpOpener(
          tester,
          (context) => unawaited(
            paged
                ? showBubblesPagedSheet<void>(context, builder: (_) => Material(child: body))
                : showBubblesSheet<void>(context, title: 'List', builder: (_) => body),
          ),
        );
        await tester.pumpAndSettle();
        final surface = paged ? find.byType(BubblesPagedSheetSurface) : find.byType(Sheet);
        expect(surfaceClip(tester, surface).left, moreOrLessEquals(0, epsilon: 0.5));

        await slideKeyboard(tester, 0, up);
        await slideKeyboard(tester, up, dip, settle: false);
        await slideKeyboard(tester, dip, up);
        await slideKeyboard(tester, up, 0);
        expect(surfaceClip(tester, surface).left, moreOrLessEquals(0, epsilon: 0.5));
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  Widget paragraph() => const Padding(
    padding: EdgeInsets.all(16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(height: 160),
        Text(
          'aaaaaaa bbbbbbb c\naaaaaaa bbbbbbb c\naaaaaaa bbbbbbb c\naaaaaaa bbbbbbb c\naaaaaaa bbbbbbb c\n'
          'aaaaaaa bbbbbbb c\naaaaaaa bbbbbbb c\naaaaaaa bbbbbbb c\naaaaaaa bbbbbbb c\naaaaaaa bbbbbbb c',
          style: TextStyle(fontSize: 20, height: 1),
        ),
      ],
    ),
  );

  for (final (paged, label, body, drag, fling) in <(bool, String, Widget Function(), double, bool)>[
    for (final paged in [false, true]) ...[
      // A paged sheet opens wider, and so with the shorter body.
      (paged, 'shorter than medium, dragged a little', () => wrappingBody(550, 350), paged ? 60 : 120, false),
      (paged, 'shorter than medium, dragged far', () => wrappingBody(550, 350), 200, false),
      (paged, 'just above medium, dragged a little', () => wrappingBody(550, 365), paged ? 60 : 120, false),
      (paged, 'just above medium, dragged far', () => wrappingBody(550, 365), 200, false),
      (paged, 'of real text, flung', paragraph, 200, true),
    ],
    (true, 'unwrapping to below the flush begin', () => steps([(372, 450)], 390), 80, false),
  ]) {
    testWidgets('a wrapping ${paged ? 'paged' : 'modal'} sheet $label down onto medium rests floating', (tester) async {
      sizeView(tester);
      await pumpWrapping(
        tester,
        fling ? null : 'Medium',
        body(),
        paged: paged,
        detents: const [medium, fit, large],
      );
      await tester.pumpAndSettle();
      var last = surfaceClip(tester, surfaceOf(paged: paged)).left;
      var largest = 0.0;
      Future<void> step() async {
        await frames(tester, 1);
        final left = surfaceClip(tester, surfaceOf(paged: paged)).left;
        largest = math.max(largest, (left - last).abs());
        last = left;
      }

      if (fling) {
        await tester.fling(find.textContaining('aaaaaaa'), Offset(0, drag), 1000);
      } else {
        final gesture = await tester.startGesture(tester.getCenter(find.text('Medium')));
        for (var i = 0; i < drag / 4; i++) {
          await gesture.moveBy(const Offset(0, 4));
          await step();
        }
        await frames(tester, 10);
        await gesture.up();
      }
      for (var i = 0; i < 120; i++) {
        await step();
      }
      await tester.pumpAndSettle();
      expect(surfaceClip(tester, surfaceOf(paged: paged)).left, moreOrLessEquals(inset, epsilon: 0.5));
      if (!fling) expect(largest, lessThan(2));
    });
  }

  // Random event sequences from fixed seeds. At rest the inset must be the one
  // the sheet's height calls for, except where a paged sheet's wrapping content
  // rests on a pin (a modal `fit` sheet's content has one width and never does),
  // and the sheet must have stopped moving.
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    for (final wrapping in [false, true]) {
      testWidgets(
        'random ${wrapping ? 'wrapping' : 'non-wrapping'} sequences come to rest',
        (tester) async {
          final android = platform == TargetPlatform.android;
          for (var seed = 0; seed < 20; seed++) {
            final random = math.Random(seed);
            T any<T>(List<T> options) => options[random.nextInt(options.length)];
            await tester.pumpWidget(const SizedBox());
            sizeView(
              tester,
              size: android ? const Size(412, 915) : screen,
              top: android ? 52 : 0,
              bottom: android ? 48 : 0,
            );
            tester.view.viewInsets = FakeViewPadding.zero;
            const heights = [120.0, 300.0, 420.0, 480.0, 560.0, 900.0];
            final height = ValueNotifier<double>(any(heights));
            addTearDown(height.dispose);
            final kind = random.nextInt(3);
            final wrapAt = 1.0 + random.nextInt(30);
            final wrapBy = 20.0 + random.nextInt(160);
            Widget body(double value) => wrapping
                ? LayoutBuilder(
                    builder: (context, c) => SizedBox(
                      width: double.infinity,
                      height: value + (c.maxWidth < MediaQuery.sizeOf(context).width - wrapAt ? wrapBy : 0),
                    ),
                  )
                : switch (kind) {
                    0 => SizedBox(width: double.infinity, height: value),
                    1 => ListView.builder(
                      itemCount: value ~/ 40,
                      itemBuilder: (_, i) => SizedBox(height: 56, child: Text('Row $i')),
                    ),
                    _ => SingleChildScrollView(
                      child: SizedBox(width: double.infinity, height: value),
                    ),
                  };
            Widget content() =>
                ValueListenableBuilder<double>(valueListenable: height, builder: (_, value, _) => body(value));
            final paged = random.nextInt(3) == 0;
            final detents = any([
              [BubblesSheetDetent.fit],
              [BubblesSheetDetent.fit, BubblesSheetDetent.large],
              [BubblesSheetDetent.medium, BubblesSheetDetent.fit, BubblesSheetDetent.large],
            ]);
            await pumpOpener(
              tester,
              (context) => unawaited(
                paged
                    ? showBubblesPagedSheet<void>(
                        context,
                        swipeDismissible: false,
                        builder: (_) => Material(child: content()),
                      )
                    : showBubblesSheet<void>(
                        context,
                        title: 'Fuzz',
                        swipeDismissible: false,
                        detents: detents,
                        builder: (_) => content(),
                      ),
              ),
            );
            final surface = find.byType(paged ? BubblesPagedSheetSurface : Sheet);
            final log = <String>['seed $seed paged=$paged kind=$kind $detents'];

            Future<void> settle() async {
              await frames(tester, 1);
              // Bounded: smooth_sheets can leave a paged ballistic ticking in place.
              for (var i = 0; i < 150 && tester.binding.hasScheduledFrame; i++) {
                await frames(tester, 1);
              }
            }

            await settle();
            for (var step = 0; step < 6; step++) {
              switch (random.nextInt(4)) {
                case 0:
                  final to = any([0.0, 120.0, 200.0, 300.0]);
                  log.add('keyboard $to');
                  await slideKeyboard(tester, tester.view.viewInsets.bottom, to, settle: false);
                case 1:
                  height.value = any(heights);
                  log.add('content ${height.value}');
                case final event:
                  final rect = tester.getRect(surface);
                  final at = Offset(rect.center.dx, math.max(rect.top + 30, 5));
                  final by = (random.nextInt(600) - 300).toDouble();
                  log.add('${event == 2 ? 'drag' : 'fling'} $by');
                  if (event == 2) {
                    final gesture = await tester.startGesture(at);
                    for (var i = 0; i < by.abs() ~/ 12; i++) {
                      await gesture.moveBy(Offset(0, 12 * by.sign));
                      await frames(tester, 1);
                    }
                    await gesture.up();
                  } else {
                    await tester.flingFrom(at, Offset(0, by == 0 ? 50 : by), 1500);
                  }
              }
              await settle();

              final rect = surfaceClip(tester, surface).outerRect;
              await frames(tester, 4);
              expect(
                surfaceClip(tester, surface).outerRect,
                rectMoreOrLessEquals(rect, epsilon: 0.1),
                reason: '$log',
              );
              final metrics = tester.widget<BubblesFlushScope>(find.byType(BubblesFlushScope)).controller.metrics!;
              final surfaceHeight = metrics.offset - metrics.viewportPadding.bottom;
              if (wrapping && paged && (surfaceHeight - metrics.contentSize.height).abs() <= 0.5) continue;
              final viewport = metrics.viewportSize.height;
              final raw =
                  ((surfaceHeight - viewport * kBubblesFlushBegin) /
                          (viewport * (kBubblesFlushEnd - kBubblesFlushBegin)))
                      .clamp(0.0, 1.0);
              // Android's lift gives way with the flush, which follows the
              // offset and so can trail the height it leaves by one evaluation.
              expect(
                surfaceClip(tester, surface).left,
                moreOrLessEquals(inset * (1 - raw), epsilon: android ? 2 : 1),
                reason: '$log',
              );
            }
            tester.state<NavigatorState>(find.byType(Navigator).first).pop();
            await settle();
          }
        },
        variant: TargetPlatformVariant.only(platform),
      );
    }
  }
}

class _CountingSheetController extends SheetController {
  int metricsReads = 0;

  @override
  SheetMetrics? get metrics {
    metricsReads++;
    return super.metrics;
  }
}
