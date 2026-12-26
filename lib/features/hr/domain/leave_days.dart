import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/time/company_clock.dart';

/// TAS-1114: how many days of a leave fall inside a period.
///
/// Payroll, the delegate's home and the attendance tab compare leaves with
/// the days elapsed so far, so a leave counts only the days it covers in that
/// period: an approved leave that has not started yet counts zero, and one
/// that crosses two months gives each month its own days. Calendar days, like
/// the stored `daysCount` (a Friday inside a leave counts).
abstract final class LeaveDays {
  /// First and last day of [leave] (a `leave_requests` document), or null
  /// when it has no start date or no full day.
  ///
  /// A missing `endDate`, or one before the start, falls back to `daysCount`.
  /// With [zone] the days are read in the company's zone, not the device's.
  static ({DateTime first, DateTime last})? range(
    Map<String, dynamic> leave, {
    String? zone,
  }) {
    final first = _day(leave['startDate'], zone);
    if (first == null) return null;
    final end = _day(leave['endDate'], zone);
    if (end != null && !end.isBefore(first)) return (first: first, last: end);
    final days = (leave['daysCount'] as num?)?.toInt() ?? 1;
    if (days < 1) return null;
    return (
      first: first,
      last: DateTime(first.year, first.month, first.day + days - 1),
    );
  }

  /// Days of [leave] from [from] to [to], both included.
  static int between(
    Map<String, dynamic> leave,
    DateTime from,
    DateTime to, {
    String? zone,
  }) {
    final r = range(leave, zone: zone);
    if (r == null) return 0;
    final first = r.first.isAfter(from) ? r.first : from;
    final last = r.last.isBefore(to) ? r.last : to;
    // In UTC, so a daylight saving change never drops a day.
    final days =
        DateTime.utc(
          last.year,
          last.month,
          last.day,
        ).difference(DateTime.utc(first.year, first.month, first.day)).inDays +
        1;
    return days < 0 ? 0 : days;
  }

  /// The last day of [month] that has come: today in the current month, the
  /// month's end in a past one, the day before it starts in a future one.
  static DateTime lastElapsedDay(DateTime month, DateTime now) {
    final monthEnd = DateTime(month.year, month.month + 1, 0);
    final today = DateTime(now.year, now.month, now.day);
    if (!monthEnd.isAfter(today)) return monthEnd;
    final beforeMonth = DateTime(month.year, month.month, 0);
    return today.isAfter(beforeMonth) ? today : beforeMonth;
  }

  /// Approved full-day leave days of [month] up to today, for the delegate's
  /// home and attendance tab. Hourly excuses are not days off.
  static int approvedInMonth(
    Iterable<Map<String, dynamic>> leaves, {
    required DateTime month,
    required DateTime now,
  }) {
    final from = DateTime(month.year, month.month);
    final to = lastElapsedDay(month, now);
    var days = 0;
    for (final leave in leaves) {
      if (leave['status'] != 'approved' || leave['isHourly'] == true) continue;
      days += between(leave, from, to);
    }
    return days;
  }

  /// The zone for leave dates from a company's payroll config. Null (the
  /// device's zone) when the config names neither a zone nor a currency:
  /// guessing Cairo would move a Dubai leave to the day before.
  static String? zoneOf(Map<String, dynamic>? config) {
    final timeZone = config?['timeZone'];
    final currency = config?['currency'];
    if (timeZone == null && currency == null) return null;
    return CompanyClock.zoneFor(timeZone: timeZone, currency: currency);
  }

  static DateTime? _day(Object? v, String? zone) {
    final DateTime? t = v is Timestamp
        ? v.toDate()
        : (v is DateTime ? v : null);
    if (t == null) return null;
    if (zone != null) return CompanyClock.today(t, zone);
    return DateTime(t.year, t.month, t.day);
  }
}
