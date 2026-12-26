import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The parts of Home, one under the other, on one page.
///
/// The first one, the sky, takes what the others leave of the page, from [least]
/// to [most]. What is still left goes to the space between them. Only where not
/// even [least] is left does the page scroll.
class HomeFlow extends MultiChildRenderObjectWidget {
  const HomeFlow({super.key, required this.page, required this.least, required this.most,
    required this.gap, required super.children});

  /// The height of the page.
  final double page;

  /// The heights of the first part.
  final double least, most;

  /// The least space under each part.
  final double gap;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHomeFlow(page, least, most, gap);

  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) =>
      (renderObject as _RenderHomeFlow).update(page, least, most, gap);
}

class _FlowData extends ContainerBoxParentData<RenderBox> {}

class _RenderHomeFlow extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _FlowData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FlowData> {
  _RenderHomeFlow(this._page, this._least, this._most, this._gap);
  double _page, _least, _most, _gap;

  /// How much wider the space under each part may become.
  static const _spread = 14.0;

  void update(double page, double least, double most, double gap) {
    if (page == _page && least == _least && most == _most && gap == _gap) return;
    _page = page;
    _least = least;
    _most = most;
    _gap = gap;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FlowData) child.parentData = _FlowData();
  }

  @override
  void performLayout() {
    final parts = getChildrenAsList();
    final width = constraints.maxWidth;
    var left = _page - _gap * parts.length;
    for (final part in parts.skip(1)) {
      part.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
      left -= part.size.height;
    }
    final fits = left >= _least;
    final sky = left.clamp(_least, _most);
    parts.first.layout(BoxConstraints.tightFor(width: width, height: sky), parentUsesSize: true);
    final gap = _gap + math.min(math.max(0, left - sky) / parts.length, _spread);
    var y = 0.0;
    for (final part in parts) {
      (part.parentData! as _FlowData).offset = Offset(0, y);
      y += part.size.height + gap;
    }
    // Sums of fractions may pass the page by a hair, which would let it scroll.
    size = constraints.constrain(Size(width, fits ? math.min(y, _page) : y));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);
}
