import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The parts of Home, one under the other, on one page.
///
/// The last one, the card of the day, takes what is left of the page, up to
/// [most]. What is still left goes to the space between them and to the [rows].
/// None of it depends on the text of the day, so every part has the same size
/// every day.
/// Where not even [least] is left, everything is drawn a little smaller, down to
/// [smallest]. Only past that does the page scroll, with the whole card.
class HomeFlow extends MultiChildRenderObjectWidget {
  const HomeFlow({super.key, required this.page, required this.least, required this.most,
    required this.smallest, required this.gap, required this.rows, required super.children});

  /// The height of the page.
  final double page;

  /// The least height the last part can be read in.
  final double least;

  /// The greatest height it is given.
  final double most;

  /// How small the page may be drawn, 1 for not at all.
  final double smallest;

  /// The least space under each part.
  final double gap;
  final Set<int> rows;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHomeFlow(page, least, most, smallest, gap, rows);

  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) =>
      (renderObject as _RenderHomeFlow).update(page, least, most, smallest, gap, rows);
}

class _FlowData extends ContainerBoxParentData<RenderBox> {}

class _RenderHomeFlow extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _FlowData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FlowData> {
  _RenderHomeFlow(this._page, this._least, this._most, this._smallest, this._gap, this._rows);

  /// How much taller than its words a row may grow.
  static const _growth = 36.0;

  /// How much wider the space under a part may grow.
  static const _spread = 6.0;

  double _page, _least, _most, _smallest, _gap;

  /// What the parts are drawn at.
  double _scale = 1;
  Set<int> _rows;

  void update(double page, double least, double most, double smallest, double gap, Set<int> rows) {
    if (page == _page && least == _least && most == _most && smallest == _smallest && gap == _gap && rows == _rows) return;
    _page = page;
    _least = least;
    _most = most;
    _smallest = smallest;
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
    final parts = getChildrenAsList();
    var width = constraints.maxWidth, page = _page, room = 0.0;
    var natural = BoxConstraints.tightFor(width: width);
    void measure(double scale) {
      _scale = scale;
      width = constraints.maxWidth / scale;
      page = _page / scale;
      natural = BoxConstraints.tightFor(width: width);
      room = page - _gap * parts.length;
      for (final part in parts.take(parts.length - 1)) {
        part.layout(natural, parentUsesSize: true);
        room -= part.size.height;
      }
    }

    measure(1);
    for (var scale = .98; room < _least && scale >= _smallest; scale -= .02) {
      measure(scale);
    }
    if (room < _least && _scale != 1) measure(1);
    parts.last.layout(
        room < _least ? natural
            : BoxConstraints.tightFor(width: width, height: math.min(room, _most)),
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
    // Sums of fractions may pass the page by a hair, which would let it scroll.
    size = constraints.constrain(Size(constraints.maxWidth, room < _least ? y : math.min(y * _scale, _page)));
  }

  Matrix4 get _shrink => Matrix4.diagonal3Values(_scale, _scale, 1);

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(_shrink);
    super.applyPaintTransform(child, transform);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(
        transform: _shrink,
        position: position,
        hitTest: (result, position) => defaultHitTestChildren(result, position: position),
      );

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_scale == 1) {
      layer = null;
      defaultPaint(context, offset);
    } else {
      layer = context.pushTransform(needsCompositing, offset, _shrink, defaultPaint,
          oldLayer: layer as TransformLayer?);
    }
  }
}
