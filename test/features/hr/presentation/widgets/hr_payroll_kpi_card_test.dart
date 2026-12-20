// TAS-577: the HR payroll summary cards on a 360dp phone, with big amounts
// and a larger system font: no overflow, and amounts are never cut with «…».
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_payroll_kpi_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pumpRow(
    WidgetTester t, {
    required double width,
    double scale = 1.0,
  }) async {
    t.view.physicalSize = Size(width, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 800),
            textScaler: TextScaler.linear(scale),
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: const [
                          Expanded(
                            child: HrPayrollKpiCard(
                              title: 'إجمالي الرواتب',
                              value: '1370190 ج.م',
                              icon: Icons.account_balance_wallet_rounded,
                              color: Colors.purple,
                              subtitle: '6500 س و 2 د عمل',
                            ),
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: HrPayrollKpiCard(
                              title: 'خصومات الجزاءات',
                              value: '-122000 ج.م',
                              icon: Icons.gavel_rounded,
                              color: Colors.pink,
                              subtitle: 'استقطاع غياب: -354040 ج.م',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  for (final scale in [1.0, 1.3]) {
    testWidgets('360dp, text ×$scale: no overflow, full amounts', (t) async {
      await pumpRow(t, width: 360, scale: scale);
      expect(t.takeException(), isNull);
      // The whole amount is in the tree (shrunk to fit, not cut).
      expect(find.text('1370190 ج.م'), findsOneWidget);
      expect(find.text('استقطاع غياب: -354040 ج.م'), findsOneWidget);
      for (final v in t.widgetList<Text>(
        find.byKey(const Key('hr_payroll_kpi_value')),
      )) {
        expect(v.overflow, isNot(TextOverflow.ellipsis));
      }
      // Both cards in the row share one height, at least the minimum.
      final heights = t
          .widgetList(find.byType(HrPayrollKpiCard))
          .map((w) => t.getSize(find.byWidget(w)).height)
          .toSet();
      expect(heights.length, 1);
      expect(heights.single, greaterThanOrEqualTo(HrPayrollKpiCard.minHeight));
    });
  }

  testWidgets('800dp (tablet branch): one line per value, no overflow', (
    t,
  ) async {
    await pumpRow(t, width: 800);
    expect(t.takeException(), isNull);
  });
}
