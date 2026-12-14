import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A web page toolbar: [lead] and [filters] at the start, [trailing] (the
/// page's buttons) at the end, all on one line when the toolbar's own width
/// has room for them (TAS-950). Otherwise [trailing] drops to a second line
/// at the end edge, and [filters] take what is left of the first line.
///
/// The decision uses the toolbar's width, not the window's, so a shell
/// sidebar next to the page counts. [filters] may be squeezed down to
/// [minFiltersWidth] on the single line; give them a horizontal scroll view
/// so they can shrink. [lead] and [trailing] keep their natural width (up to
/// the full toolbar width), so wrap them if they can get wider than that.
class HrToolbarLine extends MultiChildRenderObjectWidget {
  HrToolbarLine({
    super.key,
    required Widget lead,
    required Widget filters,
    required Widget trailing,
    this.spacing = 12,
    this.runSpacing = 8,
    this.minFiltersWidth = 160,
  }) : super(children: [lead, filters, trailing]);

  final double spacing;
  final double runSpacing;
  final double minFiltersWidth;

  @override
  RenderHrToolbarLine createRenderObject(BuildContext context) =>
      RenderHrToolbarLine(
        textDirection: Directionality.of(context),
        spacing: spacing,
        runSpacing: runSpacing,
        minFiltersWidth: minFiltersWidth,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderHrToolbarLine renderObject,
  ) {
    renderObject
      ..textDirection = Directionality.of(context)
      ..spacing = spacing
      ..runSpacing = runSpacing
      ..minFiltersWidth = minFiltersWidth;
  }
}

class _HrToolbarLineParentData extends ContainerBoxParentData<RenderBox> {}

class RenderHrToolbarLine extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _HrToolbarLineParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _HrToolbarLineParentData> {
  RenderHrToolbarLine({
    required TextDirection textDirection,
    required double spacing,
    required double runSpacing,
    required double minFiltersWidth,
  }) : _textDirection = textDirection,
       _spacing = spacing,
       _runSpacing = runSpacing,
       _minFiltersWidth = minFiltersWidth;

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsLayout();
  }

  double _spacing;
  set spacing(double value) {
    if (value == _spacing) return;
    _spacing = value;
    markNeedsLayout();
  }

  double _runSpacing;
  set runSpacing(double value) {
    if (value == _runSpacing) return;
    _runSpacing = value;
    markNeedsLayout();
  }

  double _minFiltersWidth;
  set minFiltersWidth(double value) {
    if (value == _minFiltersWidth) return;
    _minFiltersWidth = value;
    markNeedsLayout();
  }

  /// Whether the last layout put everything on one line (tests).
  bool get isOneLine => _oneLine;
  bool _oneLine = true;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _HrToolbarLineParentData) {
      child.parentData = _HrToolbarLineParentData();
    }
  }

  List<RenderBox> get _parts {
    final lead = firstChild!;
    final filters = childAfter(lead)!;
    return [lead, filters, childAfter(filters)!];
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    final p = _parts;
    return [for (final c in p) c.getMinIntrinsicWidth(height)].reduce(math.max);
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    final p = _parts;
    return p.fold<double>(0, (w, c) => w + c.getMaxIntrinsicWidth(height)) +
        2 * _spacing;
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      _parts.map((c) => c.getMinIntrinsicHeight(width)).reduce(math.max);

  @override
  double computeMaxIntrinsicHeight(double width) {
    final p = _parts;
    return math.max(
          p[0].getMaxIntrinsicHeight(width),
          p[1].getMaxIntrinsicHeight(width),
        ) +
        _runSpacing +
        p[2].getMaxIntrinsicHeight(width);
  }

  @override
  void performLayout() {
    final p = _parts;
    final lead = p[0], filters = p[1], trailing = p[2];
    final maxWidth = constraints.maxWidth;
    final loose = BoxConstraints(maxWidth: maxWidth);
    lead.layout(loose, parentUsesSize: true);
    trailing.layout(loose, parentUsesSize: true);
    final filtersNatural = filters.getMaxIntrinsicWidth(double.infinity);
    final fixed = lead.size.width + trailing.size.width + 2 * _spacing;
    _oneLine = fixed + math.min(filtersNatural, _minFiltersWidth) <= maxWidth;

    final rtl = _textDirection == TextDirection.rtl;
    double startX(double childWidth, double offset) =>
        rtl ? maxWidth - offset - childWidth : offset;
    void place(RenderBox child, double x, double y) =>
        (child.parentData! as _HrToolbarLineParentData).offset = Offset(x, y);

    final filtersRoom = _oneLine
        ? math.max(0.0, maxWidth - fixed)
        : math.max(0.0, maxWidth - lead.size.width - _spacing);
    filters.layout(BoxConstraints(maxWidth: filtersRoom), parentUsesSize: true);

    final lineHeight = math.max(lead.size.height, filters.size.height);
    if (_oneLine) {
      final height = math.max(lineHeight, trailing.size.height);
      place(lead, startX(lead.size.width, 0), (height - lead.size.height) / 2);
      place(
        filters,
        startX(filters.size.width, lead.size.width + _spacing),
        (height - filters.size.height) / 2,
      );
      place(
        trailing,
        rtl ? 0 : maxWidth - trailing.size.width,
        (height - trailing.size.height) / 2,
      );
      size = constraints.constrain(Size(maxWidth, height));
      return;
    }

    place(
      lead,
      startX(lead.size.width, 0),
      (lineHeight - lead.size.height) / 2,
    );
    place(
      filters,
      startX(filters.size.width, lead.size.width + _spacing),
      (lineHeight - filters.size.height) / 2,
    );
    place(
      trailing,
      rtl ? 0 : maxWidth - trailing.size.width,
      lineHeight + _runSpacing,
    );
    size = constraints.constrain(
      Size(maxWidth, lineHeight + _runSpacing + trailing.size.height),
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}
