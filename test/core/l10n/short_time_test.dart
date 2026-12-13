import 'package:delegate_app/core/l10n/short_time.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  // Fixed date so the test never depends on the clock (TAS-832).
  final morning = DateTime(2026, 12, 12, 9, 10, 5);
  final evening = DateTime(2026, 12, 12, 21, 10, 5);

  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
  });

  test('English uses AM/PM', () {
    expect(shortTimeFormat('en').format(morning), '09:10 AM');
    expect(shortTimeFormat('en').format(evening), '09:10 PM');
    expect(shortTimeFormat('en', seconds: true).format(morning), '9:10:05 AM');
  });

  test('Arabic keeps ص/م with Western digits', () {
    expect(shortTimeFormat('ar').format(morning), '09:10 ص');
    expect(shortTimeFormat('ar').format(evening), '09:10 م');
    expect(shortTimeFormat('ar', seconds: true).format(morning), '9:10:05 ص');
  });

  test('full locale tag keeps Western digits', () {
    expect(shortTimeFormat('ar_EG').format(morning), '09:10 ص');
  });
}
