import 'dart:math' as math;

import 'package:bubbles_sheet/src/sheet_surface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

// A stretched sheet (short content dragged to large) is taller than its
// content, which smooth_sheets lays out once at its natural height - the height
// the fit detent resolves from. So the bottom bar reaches the sheet's bottom
// edge by translation, not layout.
//
// Translated, it lies outside the boxes of its ancestors, which reject hits
// there. [BubblesPinnedBarHost] spans the whole surface and routes them.

/// Rides [child] down to the bottom of the visible sheet.
///
/// Internal: not exported from the package barrel.
@internal
class BubblesPinnedBar extends SingleChildRenderObjectWidget {
  const BubblesPinnedBar({required this.controller, required super.child, super.key});

  final SheetController controller;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPinnedBar(controller);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderPinnedBar).controller = controller;
  }
}

/// Lets hits below the content reach the [BubblesPinnedBar] inside it.
///
/// Internal: not exported from the package barrel.
@internal
class BubblesPinnedBarHost extends SingleChildRenderObjectWidget {
  const BubblesPinnedBarHost({required super.child, super.key});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPinnedBarHost();
}

class _RenderPinnedBar extends RenderProxyBox {
  _RenderPinnedBar(this._controller);

  SheetController _controller;
  // Write-only: the render object never reads it back, the widget owns it.
  // ignore: avoid_setters_without_getters
  set controller(SheetController value) {
    if (value == _controller) return;
    if (attached) _controller.removeListener(_onSheet);
    _controller = value;
    if (attached) _controller.addListener(_onSheet);
    markNeedsPaint();
  }

  _RenderPinnedBarHost? _host;
  double _shift = 0;

  /// How far below its laid-out place the bar is drawn: the part of the visible
  /// sheet that the content does not fill.
  double get shift {
    final metrics = _controller.metrics;
    if (metrics == null) return 0;
    final surface = math.min(bubblesVisibleHeight(metrics), _host?.size.height ?? double.infinity);
    return math.max(0, surface - metrics.contentSize.height);
  }

  void _onSheet() {
    if (shift == _shift) return;
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _controller.addListener(_onSheet);
    var node = parent;
    while (node != null && node is! _RenderPinnedBarHost) {
      node = node.parent;
    }
    _host = node as _RenderPinnedBarHost?;
    _host?.bar = this;
  }

  @override
  void detach() {
    _controller.removeListener(_onSheet);
    if (_host?.bar == this) _host!.bar = null;
    _host = null;
    super.detach();
  }

  // No bounds check: the bar is hit where it is drawn, not where it was laid out.
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) => hitTestChildren(result, position: position);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return result.addWithPaintOffset(
      offset: Offset(0, shift),
      position: position,
      hitTest: (result, position) => child?.hitTest(result, position: position) ?? false,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _shift = shift;
    if (child != null) context.paintChild(child!, offset + Offset(0, _shift));
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) => transform.translateByDouble(0, shift, 0, 1);
}

class _RenderPinnedBarHost extends RenderProxyBox {
  _RenderPinnedBar? bar;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) return false;
    return super.hitTest(result, position: position) || _hitTestBar(result, position);
  }

  bool _hitTestBar(BoxHitTestResult result, Offset position) {
    final bar = this.bar;
    final content = bar?.child;
    if (bar == null || content == null || bar.shift == 0) return false;
    final hit = result.addWithPaintTransform(
      transform: content.getTransformTo(this),
      position: position,
      hitTest: (result, position) => content.hitTest(result, position: position),
    );
    if (!hit) return false;
    // The boxes in between never saw this hit, and one of them is the sheet's
    // drag listener: without them the sheet could not be dragged by the bar.
    for (RenderObject? node = bar; node != null && node != this; node = node.parent) {
      if (node is RenderBox) result.add(BoxHitTestEntry(node, position));
    }
    result.add(BoxHitTestEntry(this, position));
    return true;
  }
}
