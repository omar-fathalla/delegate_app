// TAS-950: HrToolbarLine with fixed-size parts, so the line count does not
// depend on the test font.
import 'package:delegate_app/features/hr/presentation/widgets/hr_toolbar_line.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _lead = ValueKey('lead');
const _filters = ValueKey('filters');
const _trailing = ValueKey('trailing');

Future<RenderHrToolbarLine> _pump(
  WidgetTester t,
  double width, {
  TextDirection direction = TextDirection.ltr,
  bool inWrap = false,
}) async {
  final bar = HrToolbarLine(
    key: const ValueKey('bar'),
    lead: const SizedBox(key: _lead, width: 200, height: 40),
    filters: const SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(key: _filters, width: 300, height: 40),
    ),
    trailing: const SizedBox(key: _trailing, width: 250, height: 40),
  );
  await t.pumpWidget(
    Directionality(
      textDirection: direction,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          // Wrap asks for a dry layout first.
          child: inWrap ? Wrap(children: [bar]) : bar,
        ),
      ),
    ),
  );
  return t.renderObject<RenderHrToolbarLine>(find.byKey(const ValueKey('bar')));
}

void main() {
  testWidgets('one line when lead + 160 of filters + trailing fit', (t) async {
    // 200 + 12 + 160 + 12 + 250 = 634.
    final r = await _pump(t, 640);
    expect(r.isOneLine, isTrue);
    expect(r.size, const Size(640, 40));
    expect(t.getTopLeft(find.byKey(_trailing)).dx, 390);
    expect(t.getSize(find.byKey(_lead).first).width, 200);
  });

  testWidgets('two lines: trailing drops to the end of line 2', (t) async {
    final r = await _pump(t, 600);
    expect(r.isOneLine, isFalse);
    expect(r.size, const Size(600, 88));
    expect(t.getTopLeft(find.byKey(_trailing)), const Offset(350, 48));
    // The filters keep the rest of line 1.
    expect(t.getTopLeft(find.byKey(_filters)).dx, 212);
  });

  testWidgets('RTL: lead at the right, trailing at the left', (t) async {
    await _pump(t, 600, direction: TextDirection.rtl);
    expect(t.getTopRight(find.byKey(_lead)).dx, 600);
    expect(t.getTopLeft(find.byKey(_trailing)), const Offset(0, 48));
  });

  testWidgets('three lines when the filters have no room next to lead', (
    t,
  ) async {
    // 200 + 12 + 160 = 372 > 360: filters get their own full line.
    final r = await _pump(t, 360);
    expect(r.size.height, 40 + 8 + 40 + 8 + 40);
    final filters = t.getRect(
      find.ancestor(
        of: find.byKey(_filters),
        matching: find.byType(SingleChildScrollView),
      ),
    );
    expect(filters.left, 0);
    expect(filters.width, 300);
    expect(filters.top, 48);
    expect(t.getTopLeft(find.byKey(_trailing)), const Offset(110, 96));
    expect(t.takeException(), isNull);
  });

  testWidgets('dry layout (inside a Wrap) matches the real one', (t) async {
    final r = await _pump(t, 600, inWrap: true);
    expect(t.takeException(), isNull);
    expect(r.size, const Size(600, 88));
    expect(r.getDryLayout(const BoxConstraints(maxWidth: 640)).height, 40);
    expect(r.getMinIntrinsicHeight(360), 136);
  });
}
