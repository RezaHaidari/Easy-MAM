import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Lays [children] out in [columns] equal columns, each child going into the
/// currently shortest column (in order), so cards of different heights pack
/// without gaps. Meant for a handful of cards inside a scroll view.
class MasonryColumns extends MultiChildRenderObjectWidget {
  const MasonryColumns({super.key, required this.columns, this.spacing = 0, this.runSpacing = 0, super.children});

  final int columns;
  final double spacing;
  final double runSpacing;

  /// Columns that fit [width]: one per [minColumnWidth], at most [max].
  static int columnsFor(double width, {double minColumnWidth = 480, int max = 3}) =>
      (width / minColumnWidth).floor().clamp(1, max);

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderMasonry(columns: columns, spacing: spacing, runSpacing: runSpacing);

  @override
  void updateRenderObject(BuildContext context, RenderMasonry renderObject) {
    renderObject
      ..columns = columns
      ..spacing = spacing
      ..runSpacing = runSpacing;
  }
}

/// Where [RenderMasonry] placed a child.
class MasonryParentData extends ContainerBoxParentData<RenderBox> {}

/// Render object of [MasonryColumns].
class RenderMasonry extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, MasonryParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, MasonryParentData> {
  RenderMasonry({required this._columns, required this._spacing, required this._runSpacing});

  int _columns;
  set columns(int v) {
    if (v == _columns) return;
    _columns = v;
    markNeedsLayout();
  }

  double _spacing;
  set spacing(double v) {
    if (v == _spacing) return;
    _spacing = v;
    markNeedsLayout();
  }

  double _runSpacing;
  set runSpacing(double v) {
    if (v == _runSpacing) return;
    _runSpacing = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! MasonryParentData) child.parentData = MasonryParentData();
  }

  @override
  void performLayout() {
    final cols = math.max(1, _columns);
    final width = constraints.maxWidth;
    final colWidth = math.max(0.0, (width - _spacing * (cols - 1)) / cols);
    final heights = List<double>.filled(cols, 0);
    final used = List<bool>.filled(cols, false);
    var child = firstChild;
    while (child != null) {
      var col = 0;
      for (var i = 1; i < cols; i++) {
        if (heights[i] < heights[col] - 0.5) col = i;
      }
      child.layout(BoxConstraints.tightFor(width: colWidth), parentUsesSize: true);
      final data = child.parentData! as MasonryParentData;
      if (child.size.height <= 0) {
        // Hidden (e.g. filtered out): takes no place and no spacing.
        data.offset = Offset(col * (colWidth + _spacing), heights[col]);
        child = data.nextSibling;
        continue;
      }
      final top = heights[col] + (used[col] ? _runSpacing : 0);
      data.offset = Offset(col * (colWidth + _spacing), top);
      heights[col] = top + child.size.height;
      used[col] = true;
      child = data.nextSibling;
    }
    size = constraints.constrain(Size(width, heights.reduce(math.max)));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);
}
