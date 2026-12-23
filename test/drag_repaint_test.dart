import 'package:bubbles_sheet/bubbles_sheet.dart';
// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A drag repaints the sheet's surface, not the body inside it.
void main() {
  testWidgets('the body is not repainted while the sheet is dragged', (tester) async {
    // Tall, so the drag stays under the flush threshold: past it the inset
    // re-lays the whole sheet out by design.
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = const Size(400, 1000);
    addTearDown(
      () => tester.view
        ..resetPhysicalSize()
        ..resetDevicePixelRatio(),
    );
    final painter = _CountingPainter();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showBubblesSheet<void>(
                context,
                title: 'Sheet',
                detents: [BubblesSheetDetent.medium, BubblesSheetDetent.large],
                builder: (_) => CustomPaint(painter: painter, size: const Size(100, 100)),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(tester.getCenter(find.text('Sheet')));
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump();
    final from = tester.getTopLeft(find.text('Sheet')).dy;
    final painted = painter.paints;
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(0, -6));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.getTopLeft(find.text('Sheet')).dy, lessThan(from - 15));
    expect(painter.paints, painted);
    await gesture.up();
    await tester.pumpAndSettle();
  });
}

class _CountingPainter extends CustomPainter {
  int paints = 0;

  @override
  void paint(Canvas canvas, Size size) => paints++;

  @override
  bool shouldRepaint(_CountingPainter oldDelegate) => false;
}
