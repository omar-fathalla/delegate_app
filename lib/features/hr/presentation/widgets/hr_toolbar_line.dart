import 'dart:math' as math;

import 'package:delegate_app/core/design/tokens.dart';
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
///
/// With [filtersFill] the filters (e.g. one dropdown) always fill the room
/// they get, and their own intrinsic width is never asked for (a
/// `LayoutBuilder` inside them cannot answer it): they stay next to [lead]
/// while that leaves at least [minFiltersWidth], and take a full line of
/// their own when not (TAS-970, TAS-1013). An empty [trailing]
/// (`SizedBox.shrink()`) takes no spacing and no line.
class HrToolbarLine extends MultiChildRenderObjectWidget {
  HrToolbarLine({
    super.key,
    required Widget lead,
    required Widget filters,
    required Widget trailing,
    this.spacing = TashilSpacing.md,
    this.runSpacing = TashilSpacing.sm,
    this.minFiltersWidth = 160,
    this.filtersFill = false,
  }) : super(children: [lead, filters, trailing]);

  final double spacing;
  final double runSpacing;
  final double minFiltersWidth;
  final bool filtersFill;

  @override
  RenderHrToolbarLine createRenderObject(BuildContext context) =>
      RenderHrToolbarLine(
        textDirection: Directionality.of(context),
        spacing: spacing,
        runSpacing: runSpacing,
        minFiltersWidth: minFiltersWidth,
        filtersFill: filtersFill,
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
      ..minFiltersWidth = minFiltersWidth
      ..filtersFill = filtersFill;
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
    bool filtersFill = false,
  }) : _textDirection = textDirection,
       _spacing = spacing,
       _runSpacing = runSpacing,
       _minFiltersWidth = minFiltersWidth,
       _filtersFill = filtersFill;

  bool _filtersFill;
  set filtersFill(bool value) {
    if (value == _filtersFill) return;
    _filtersFill = value;
    markNeedsLayout();
  }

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
  double computeMinIntrinsicWidth(double height) =>
      _parts.map((c) => c.getMinIntrinsicWidth(height)).reduce(math.max);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _parts.fold<double>(0, (w, c) => w + c.getMaxIntrinsicWidth(height)) +
      2 * _spacing;

  @override
  double computeMinIntrinsicHeight(double width) =>
      _plan(BoxConstraints(maxWidth: width), _intrinsicSize).size.height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      _plan(constraints, (c, cs) => c.getDryLayout(cs)).size;

  /// Size of [child] under [constraints] from its intrinsics (no layout).
  static Size _intrinsicSize(RenderBox child, BoxConstraints constraints) {
    final w = math.min(
      child.getMaxIntrinsicWidth(double.infinity),
      constraints.maxWidth,
    );
    return Size(w, child.getMaxIntrinsicHeight(w));
  }

  @override
  void performLayout() {
    final plan = _plan(constraints, (child, cs) {
      child.layout(cs, parentUsesSize: true);
      return child.size;
    });
    _oneLine = plan.lines == 1;
    final p = _parts;
    for (var i = 0; i < 3; i++) {
      (p[i].parentData! as _HrToolbarLineParentData).offset = plan.offsets[i];
    }
    size = plan.size;
  }

  /// One, two or three lines: everything; lead + filters then trailing;
  /// or lead, filters and trailing each on their own line.
  _Plan _plan(
    BoxConstraints constraints,
    Size Function(RenderBox child, BoxConstraints constraints) sizeOf,
  ) {
    final p = _parts;
    final lead = p[0], filters = p[1], trailing = p[2];
    final maxWidth = constraints.maxWidth;
    final loose = BoxConstraints(maxWidth: maxWidth);
    final leadSize = sizeOf(lead, loose);
    final trailingSize = sizeOf(trailing, loose);
    final minFilters = _filtersFill
        ? _minFiltersWidth
        : math.min(
            filters.getMaxIntrinsicWidth(double.infinity),
            _minFiltersWidth,
          );
    final noTrailing = trailingSize.isEmpty;
    final fixed =
        leadSize.width +
        _spacing +
        (noTrailing ? 0 : trailingSize.width + _spacing);
    final lines = fixed + minFilters <= maxWidth
        ? 1
        : leadSize.width + _spacing + minFilters <= maxWidth
        ? 2
        : 3;

    final filtersRoom = switch (lines) {
      1 => maxWidth - fixed,
      2 => maxWidth - leadSize.width - _spacing,
      _ => maxWidth,
    };
    final room = math.max(0.0, filtersRoom);
    final filtersSize = sizeOf(
      filters,
      _filtersFill
          ? BoxConstraints.tightFor(width: room)
          : BoxConstraints(maxWidth: room),
    );

    final rtl = _textDirection == TextDirection.rtl;
    double start(double width, double offset) =>
        rtl ? maxWidth - offset - width : offset;
    double end(double width) => rtl ? 0 : maxWidth - width;
    double mid(double line, double h) => (line - h) / 2;

    final Offset leadAt, filtersAt, trailingAt;
    final double height;
    switch (lines) {
      case 1:
        height = [
          leadSize.height,
          filtersSize.height,
          trailingSize.height,
        ].reduce(math.max);
        leadAt = Offset(start(leadSize.width, 0), mid(height, leadSize.height));
        filtersAt = Offset(
          start(filtersSize.width, leadSize.width + _spacing),
          mid(height, filtersSize.height),
        );
        trailingAt = Offset(
          end(trailingSize.width),
          mid(height, trailingSize.height),
        );
      case 2:
        final line = math.max(leadSize.height, filtersSize.height);
        leadAt = Offset(start(leadSize.width, 0), mid(line, leadSize.height));
        filtersAt = Offset(
          start(filtersSize.width, leadSize.width + _spacing),
          mid(line, filtersSize.height),
        );
        trailingAt = Offset(end(trailingSize.width), line + _runSpacing);
        height = noTrailing ? line : line + _runSpacing + trailingSize.height;
      default:
        leadAt = Offset(start(leadSize.width, 0), 0);
        final filtersY = leadSize.height + _runSpacing;
        filtersAt = Offset(start(filtersSize.width, 0), filtersY);
        final trailingY = filtersY + filtersSize.height + _runSpacing;
        trailingAt = Offset(end(trailingSize.width), trailingY);
        height = noTrailing
            ? filtersY + filtersSize.height
            : trailingY + trailingSize.height;
    }
    return _Plan(
      lines: lines,
      size: constraints.constrain(Size(maxWidth, height)),
      offsets: [leadAt, filtersAt, trailingAt],
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}

class _Plan {
  const _Plan({required this.lines, required this.size, required this.offsets});

  final int lines;
  final Size size;
  final List<Offset> offsets;
}
