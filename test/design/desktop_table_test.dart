import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/design/widgets/desktop_table.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// C-24 desktop table (TAS-1166): a column that does not fit disappears from
/// the header and the lines together, also when the text grows.
void main() {
  const columns = [
    DesktopTableColumn('الاسم', flex: 3),
    DesktopTableColumn('المحرر', showFrom: 1000),
    DesktopTableColumn('إجراءات', width: 120),
  ];

  Future<void> pump(WidgetTester t, double width, {double scale = 1}) async {
    t.view.physicalSize = Size(width, 400);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Column(
              children: [
                const DesktopTableHeader(columns: columns),
                DesktopTableRow(
                  columns: columns,
                  last: true,
                  cells: const [
                    DesktopTableText('مخالفة', detail: 'تفاصيل'),
                    DesktopTableText('رانيا'),
                    Icon(Icons.phone_rounded),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('header and cells line up', (t) async {
    await pump(t, 1200);
    expect(
      t.getTopRight(find.text('المحرر')).dx,
      t.getTopRight(find.text('رانيا')).dx,
    );
  });

  for (final (width, scale) in const [(900.0, 1.0), (1200.0, 1.5)]) {
    testWidgets('the optional column goes at $width x$scale', (t) async {
      await pump(t, width, scale: scale);
      expect(find.text('المحرر'), findsNothing);
      expect(find.text('رانيا'), findsNothing);
      expect(find.text('إجراءات'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
