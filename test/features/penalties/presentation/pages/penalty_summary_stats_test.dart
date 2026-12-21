// TAS-1085: the chain admin's «Fines summary by company» card at 360dp.
// The total «78,376.00 EGP» broke inside the number even at text x1.0, and
// at x2.0 «Companies» / «Deducted» broke mid-word. The values stay on one
// line now, and the stats stack when the columns are too narrow.
import 'package:delegate_app/features/penalties/presentation/pages/company_penalties_settings_page.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _stats = [
  PenaltySummaryStat(
    label: 'Total fines',
    value: '78,376.00 EGP',
    color: Colors.black,
  ),
  PenaltySummaryStat(label: 'Deducted', value: '0.00 EGP', color: Colors.grey),
  PenaltySummaryStat(label: 'Companies', value: '12', color: Colors.purple),
];

Future<void> _pump(
  WidgetTester t,
  double scale, {
  List<PenaltySummaryStat> stats = _stats,
}) async {
  t.view.physicalSize = const Size(360, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: Padding(
          // The card's page and card padding at 360dp.
          padding: const EdgeInsets.all(32),
          child: PenaltySummaryStats(stats: stats),
        ),
      ),
    ),
  );
}

int _lines(WidgetTester t, String text) {
  final p = t.renderObject<RenderParagraph>(find.text(text));
  return p
      .getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: text.length),
      )
      .map((b) => b.top.round())
      .toSet()
      .length;
}

void main() {
  for (final scale in const [1.0, 1.3, 2.0]) {
    testWidgets('360dp x$scale: no overflow, values and labels whole', (
      t,
    ) async {
      await _pump(t, scale);
      expect(t.takeException(), isNull);
      for (final s in _stats) {
        expect(_lines(t, s.value), 1, reason: '${s.value} on one line');
        // May wrap between words, never inside one.
        expect(
          _lines(t, s.label),
          lessThanOrEqualTo(s.label.split(' ').length),
          reason: '${s.label} not cut mid-word',
        );
      }
    });
  }

  // Short values fit side by side; the long total does not, whatever font.
  testWidgets('side by side when the values fit, stacked when not', (t) async {
    const short = [
      PenaltySummaryStat(label: 'Total', value: '1', color: Colors.black),
      PenaltySummaryStat(label: 'Paid', value: '0', color: Colors.grey),
      PenaltySummaryStat(label: 'Count', value: '2', color: Colors.purple),
    ];
    await _pump(t, 1.0, stats: short);
    expect(
      find.byKey(const Key('penalty_summary_stats_stacked')),
      findsNothing,
    );
    expect(t.takeException(), isNull);
    await _pump(t, 2.0);
    expect(
      find.byKey(const Key('penalty_summary_stats_stacked')),
      findsOneWidget,
    );
  });
}
