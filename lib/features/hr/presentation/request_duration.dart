import 'package:delegate_app/l10n/app_localizations.dart';

/// TAS-756: a leave / excuse duration, the same on the delegate's card and
/// the supervisor's.
///
/// Arabic (user review 27 Nov): one and two read as the word alone
/// («ساعة» / «ساعتين» / «يوم» / «يومين»), more is the number + plural
/// («3 ساعات»). Every other language always shows the number: «1 hour»,
/// «2 hours», «1.5 hours», «2 days». Never «2.0».
class RequestDuration {
  /// Large value on the card (the number, or the Arabic word alone).
  final String amount;

  /// Small label under [amount] (the unit, or «المدة» for the word alone).
  final String unit;

  /// One line: «2 hours» / «ساعتين» / «3 ساعات».
  final String text;

  const RequestDuration._(this.amount, this.unit, this.text);

  factory RequestDuration.of(
    AppLocalizations l10n, {
    required bool isHourly,
    required double hours,
    required int days,
  }) {
    final whole = hours == hours.roundToDouble();
    final n = isHourly ? hours.round() : days;
    final number = isHourly ? formatRequestHours(hours) : '$days';
    // A fraction of an hour uses the plural word (as before): «1.5 ساعة».
    final plural = isHourly
        ? l10n.reqHoursWord(whole ? n : 3)
        : l10n.reqDaysWord(n);
    final wordAlone =
        l10n.localeName == 'ar' && (!isHourly || whole) && (n == 1 || n == 2);
    if (wordAlone) {
      final word = isHourly ? l10n.reqHoursWord(n) : l10n.reqDaysWord(n);
      return RequestDuration._(word, l10n.reqDurationLabel, word);
    }
    return RequestDuration._(number, plural, '$number $plural');
  }
}

/// `2.0` -> `2`, `1.5` -> `1.5`, `1.25` -> `1.3` (one decimal at most).
String formatRequestHours(double hours) => hours == hours.roundToDouble()
    ? '${hours.toInt()}'
    : hours.toStringAsFixed(1);

/// TAS-756: an hourly request's length from the picked times, in hours
/// (`09:00`–`10:30` -> 1.5). Null when [toMinutes] is not after
/// [fromMinutes]: the request is refused, never saved as a default.
double? hourlyRequestHours(int fromMinutes, int toMinutes) {
  if (toMinutes <= fromMinutes) return null;
  return (toMinutes - fromMinutes) / 60;
}

/// TAS-756: excuses (late arrival, early leave, excused absence, anything
/// hourly) are not leaves: the supervisor's approve button and messages
/// say «request», not «leave».
bool isExcuseRequest(Map<String, dynamic> request) =>
    request['isHourly'] == true ||
    const {'delay', 'early_leave', 'absence'}.contains(request['type']);
