import 'package:delegate_app/core/utils/day_label.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  testWidgets('the year shows when a day is not in this one', (tester) async {
    await initializeDateFormatting('en');
    await tester.pumpWidget(
      Localizations(
        locale: const Locale('en'),
        delegates: const [DefaultWidgetsLocalizations.delegate],
        child: const SizedBox(),
      ),
    );
    final context = tester.element(find.byType(SizedBox));
    String label(DateTime a, DateTime b) =>
        dayLabelFormat(context, [a, b], now: DateTime(2026, 6)).format(a);
    expect(label(DateTime(2026), DateTime(2026, 2)), '1 January');
    expect(label(DateTime(2026), DateTime(2027)), '1 January 2026');

    (String, String) range(DateTime a, DateTime b) =>
        dayRangeLabels(context, a, b, now: DateTime(2026, 6));
    expect(range(DateTime(2026, 3, 1), DateTime(2026, 3, 9)), (
      '1 March',
      '9 March',
    ));
    expect(range(DateTime(2026, 12, 28), DateTime(2027, 1, 11)), (
      '28 December',
      '11 January 2027',
    ));
    expect(range(DateTime(2026, 1, 5), DateTime(2027, 3, 1)), (
      '5 January 2026',
      '1 March 2027',
    ));
  });
}
