import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The parts of Home, one under the other, on one page.
///
/// The last one, the card of the day, is told how much of the page is left for
/// it. What it leaves goes to the space between them and to the [rows], so that
/// none stays empty below.
/// Where not even [least] is left, the page scrolls and the card is whole.
class HomeFlow extends MultiChildRenderObjectWidget {
  const HomeFlow({super.key, required this.page, required this.least,
    required this.gap, required this.rows, required super.children});

  /// The height of the page.
  final double page;

  /// The least height the last part can be read in.
  final double least;

  /// The least space under each part.
  final double gap;
  final Set<int> rows;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHomeFlow(page, least, gap, rows);

  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) =>
      (renderObject as _RenderHomeFlow).update(page, least, gap, rows);
}

class _FlowData extends ContainerBoxParentData<RenderBox> {}

class _RenderHomeFlow extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _FlowData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FlowData> {
  _RenderHomeFlow(this._page, this._least, this._gap, this._rows);

  /// How much taller than its words a row may grow.
  static const _growth = 36.0;

  /// How much wider the space under a part may grow.
  static const _spread = 6.0;

  double _page, _least, _gap;
  Set<int> _rows;

  void update(double page, double least, double gap, Set<int> rows) {
    if (page == _page && least == _least && gap == _gap && rows == _rows) return;
    _page = page;
    _least = least;
    _gap = gap;
    _rows = rows;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FlowData) child.parentData = _FlowData();
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final parts = getChildrenAsList();
    final natural = BoxConstraints.tightFor(width: width);
    var used = _gap * parts.length;
    for (final part in parts.take(parts.length - 1)) {
      part.layout(natural, parentUsesSize: true);
      used += part.size.height;
    }
    final room = _page - used;
    parts.last.layout(
        room < _least ? natural : natural.copyWith(maxHeight: room),
        parentUsesSize: true);
    var left = room - parts.last.size.height;
    var gap = _gap;
    if (left > 0) {
      final wider = math.min(left / parts.length, _spread);
      gap += wider;
      left -= wider * parts.length;
      final more = math.min(left / _rows.length, _growth);
      for (final row in _rows) {
        final part = parts[row];
        part.layout(natural.copyWith(minHeight: part.size.height + more), parentUsesSize: true);
      }
    }
    var y = 0.0;
    for (final part in parts) {
      (part.parentData! as _FlowData).offset = Offset(0, y);
      y += part.size.height + gap;
    }
    size = constraints.constrain(Size(width, y));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);
}
