import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:bubbles_sheet/bubbles_sheet.dart';
import 'package:bubbles_sheet/src/flush_offset.dart';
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
    expect(tester.getSize(find.byKey(const Key('body'))).width, moreOrLessEquals(screen.width - 2 * inset));

    // Grow to 600: layout runs and updates flush (> 0) for the next frame.
    height.value = 600;
    await tester.pump();
    // Shrink back to 200 in the exact same frame that the wider inset applies.
    height.value = 200;
    await tester.pumpAndSettle();

    expect(
      tester.getSize(find.byKey(const Key('body'))).width,
      moreOrLessEquals(screen.width - 2 * inset, epsilon: 0.5),
    );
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
                  // Align loosens the body's tight width constraints so
                  // RenderAnimatedSize animates height continuously instead of
                  // restarting whenever the sheet's side inset changes.
                  builder: (_, h, _) => Align(
                    alignment: Alignment.topCenter,
                    heightFactor: 1,
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 160),
                      child: SizedBox(key: const Key('body'), width: 200, height: h),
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
    await tester.pumpAndSettle();

    // Shrink across the flush band (600 -> 500) and verify the sheet width
    // steps smoothly on each frame rather than stalling on alternate frames.
    height.value = 500;
    await tester.pump();
    final widths = <double>[];
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      widths.add(tester.getSize(find.byType(Sheet)).width);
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
      tester.getSize(find.byType(Sheet)).width,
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
    expect(tester.getRect(find.byType(Sheet)).left, moreOrLessEquals(0, epsilon: 0.5));

    // Rotate to portrait (400 x 800): 354px is below begin -> floats.
    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(Sheet)).left, moreOrLessEquals(inset, epsilon: 0.5));

    // Rotate back to landscape (800 x 400): flushes again.
    tester.view.physicalSize = const Size(800, 400);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(Sheet)).left, moreOrLessEquals(0, epsilon: 0.5));

    // Exact 2:1 aspect-ratio resize (+400w, +200h): 354px on 600h is 59% -> floats.
    tester.view.physicalSize = const Size(1200, 600);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(Sheet)).left, moreOrLessEquals(inset, epsilon: 0.5));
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
      expect(tester.getRect(find.byType(Sheet)).left, moreOrLessEquals(inset, epsilon: 0.5));

      await tester.fling(find.text('Android'), const Offset(0, -400), 1500);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(Sheet)).left, moreOrLessEquals(0, epsilon: 0.5));

      await tester.fling(find.text('Android'), const Offset(0, 400), 1500);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(Sheet)).left, moreOrLessEquals(inset, epsilon: 0.5));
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
    expect(tester.getRect(find.byType(Sheet)).left, moreOrLessEquals(0, epsilon: 0.5));

    for (var kb = 60.0; kb <= 360.0; kb += 60.0) {
      tester.view.viewInsets = FakeViewPadding(bottom: kb);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(Sheet)).left, moreOrLessEquals(inset, epsilon: 0.5));

    for (var kb = 300.0; kb >= 0.0; kb -= 60.0) {
      tester.view.viewInsets = FakeViewPadding(bottom: kb);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(Sheet)).left, moreOrLessEquals(0, epsilon: 0.5));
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

    expect(tester.getRect(find.byType(Sheet)).left, moreOrLessEquals(inset, epsilon: 0.5));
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
    // with the pinned inset (bottomRadius + inset == deviceRadius).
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
                    // Header 74: narrow = 624 (flush ~0.64 -> w=388.5), wide = 544
                    // (raw flush ~0.30 -> w=377.6). Cliff at 385 pins at flush ~0.64.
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

    final modalRect = tester.getRect(find.byType(Sheet));
    final modalClip = surfaceClip(tester, find.byType(Sheet));
    final currentInset = modalRect.left;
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
      final rect = tester.getRect(find.byType(Sheet));
      final clip = surfaceClip(tester, find.byType(Sheet));
      await tester.pumpWidget(const SizedBox());
      return (left: rect.left, bottomRadius: clip.blRadiusX);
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
    expect(tester.getRect(find.byType(Sheet)).left, moreOrLessEquals(inset, epsilon: 0.5));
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
    expect(tester.getRect(find.byType(Sheet)).left, moreOrLessEquals(inset, epsilon: 0.5));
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
    var left = tester.getRect(find.byType(Sheet)).left;
    var largest = 0.0;
    for (var i = 0; i < 60; i++) {
      await gesture.moveBy(const Offset(0, -5));
      await tester.pump(const Duration(milliseconds: 16));
      final next = tester.getRect(find.byType(Sheet)).left;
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
      expect(tester.getRect(surface).left, moreOrLessEquals(48 * (1 - after), epsilon: 0.5));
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
        expect(tester.getRect(surface).left, moreOrLessEquals(inset, epsilon: 0.5));
      });
    }
  }

  testWidgets('a pinned wrapping sheet does not alternate while the keyboard slides', (tester) async {
    sizeView(tester);
    await pumpOpener(
      tester,
      (context) => showBubblesSheet<void>(context, title: 'Keyboard', builder: (_) => wrappingBody(550, 470)),
    );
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
    await pumpOpener(
      tester,
      (context) => showBubblesSheet<void>(context, title: 'Hair', builder: (_) => steps([(400, 665.98)], 645.98)),
    );
    await frames(tester, 90);
    final sizes = <Size>{};
    for (var i = 0; i < 10; i++) {
      await frames(tester, 1);
      sizes.add(tester.getSize(find.byKey(const Key('body'))));
    }
    expect(sizes, hasLength(1));
  });

  /// Drags the sheet and returns its left edge on every frame, starting at rest.
  Future<List<double>> dragged(WidgetTester tester, Finder surface, Offset at, double step, int count) async {
    final gesture = await tester.startGesture(at);
    final lefts = [tester.getRect(surface).left];
    for (var i = 0; i < count; i++) {
      await gesture.moveBy(Offset(0, step));
      await frames(tester, 1);
      lefts.add(tester.getRect(surface).left);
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

  for (final (label, size, detents, body, reaches) in [
    ('shorter than medium', screen, [medium, fit, large], [(385.0, 550.0), (0.0, 350.0)], inset),
    ('shorter than medium in landscape', const Size(800, 400), [fit, large], [(785.0, 240.0), (0.0, 140.0)], 7.0),
    ('just above medium', screen, [medium, fit, large], [(385.0, 550.0), (0.0, 365.0)], inset),
  ]) {
    testWidgets('dragging down a pinned fit sheet $label moves the inset smoothly toward floating', (tester) async {
      sizeView(tester, size: size);
      await pumpOpener(
        tester,
        (context) => showBubblesSheet<void>(
          context,
          title: 'Down',
          swipeDismissible: false,
          detents: detents,
          initialDetent: fit,
          builder: (_) => steps([body.first], body.last.$2),
        ),
      );
      await tester.pumpAndSettle();
      final lefts = await dragged(tester, find.byType(Sheet), tester.getCenter(find.text('Down')), 3, 120);
      expect(largestJump(lefts), lessThan(2), reason: '$lefts');
      // In landscape fit is the lowest detent and rises with the rewrapped body,
      // so the rubber band leaves the sheet too little travel to float fully.
      expect(lefts.reduce(math.max), greaterThan(reaches - 0.5));
    });
  }

  for (final (label, detents, below, widest, step) in [
    ('down through three heights', [medium, fit, large], [(375.0, 590.0), (385.0, 550.0)], 470.0, 3.0),
    ('down fast through three heights', [medium, fit, large], [(375.0, 600.0), (387.0, 550.0)], 470.0, 5.0),
    ('up through three heights', [fit, large], [(385.0, 550.0), (394.0, 480.0)], 440.0, -10.0),
  ]) {
    testWidgets('dragging $label moves the inset smoothly and one way', (tester) async {
      sizeView(tester);
      await pumpOpener(
        tester,
        (context) => showBubblesSheet<void>(
          context,
          title: 'Three',
          swipeDismissible: false,
          detents: detents,
          initialDetent: fit,
          builder: (_) => steps(below, widest),
        ),
      );
      await tester.pumpAndSettle();
      final count = step < 0 ? 30 : 60;
      final lefts = await dragged(tester, find.byType(Sheet), tester.getCenter(find.text('Three')), step, count);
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
}

class _CountingSheetController extends SheetController {
  int metricsReads = 0;

  @override
  SheetMetrics? get metrics {
    metricsReads++;
    return super.metrics;
  }
}
