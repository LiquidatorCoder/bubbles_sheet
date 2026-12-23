import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// A sheet parked at large with the keyboard up floats, so it keeps rounded
/// bottom corners.
void main() {
  tearDown(BubblesDeviceCornerRadius.resetForTesting);

  testWidgets('a floating sheet at large keeps its bottom corners', (tester) async {
    BubblesDeviceCornerRadius.setValueForTesting(62);
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = const Size(400, 800);
    addTearDown(
      () => tester.view
        ..resetViewInsets()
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
                detents: [BubblesSheetDetent.large],
                builder: (_) => const SizedBox.expand(),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    double bottomRadius() {
      final finder = find.byWidgetPredicate(
        (w) => w is ClipRRect && w.clipper.runtimeType.toString() == '_SurfaceClipper',
      );
      final render = tester.renderObject<RenderClipRRect>(finder);
      return render.clipper!.getClip(render.size).blRadiusX;
    }

    expect(bottomRadius(), 0);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(bottomRadius(), greaterThan(32));
  });
}
