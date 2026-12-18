import 'package:intl/intl.dart';

/// Full-day date label shared by every screen (TAS-741).
///
/// Arabic keeps the exact label the app always showed:
/// «الاثنين، 7 ديسمبر 2026» (Arabic comma, Western digits).
/// Every other locale gets the British order with a Latin comma:
/// "Monday, 7 December 2026".
///
/// [locale] may be a language code (`ar`, `en`) or a full tag (`ar-EG`,
/// `ar_EG`); only the language decides the pattern.
/// [suffix] is appended to the pattern as-is (e.g. `' • h:mm a'`).
DateFormat fullDayDateFormat(
  String locale, {
  bool withYear = true,
  String suffix = '',
}) {
  final isArabic = locale.toLowerCase().startsWith('ar');
  final comma = isArabic ? '،' : ',';
  final pattern = 'EEEE$comma d MMMM${withYear ? ' yyyy' : ''}$suffix';
  return DateFormat(pattern, locale)..useNativeDigits = false;
}

/// [fullDayDateFormat] applied to [date].
String fullDayDate(DateTime date, String locale, {bool withYear = true}) =>
    fullDayDateFormat(locale, withYear: withYear).format(date);
