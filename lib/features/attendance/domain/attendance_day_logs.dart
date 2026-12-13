import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/attendance/domain/attendance_auto_close.dart';
import 'package:delegate_app/features/attendance/domain/attendance_session_pairing.dart';
import 'package:delegate_app/features/attendance/domain/missing_check_out_rule.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:intl/intl.dart';

/// Which attendance logs belong to a day, shared by the HR attendance tab
/// and the admin home (TAS-576, moved here in TAS-585).

/// TAS-576: same calendar day.
bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// TAS-576: check-in time on an attendance card / table. A session carried over
/// from the day before says so, so "8:00 م" under today is not misread.
///
/// [l10n] gives the language (TAS-731); without it the label stays Arabic.
String checkInLabelForDay(
  DateTime checkIn,
  DateTime selectedDay, [
  AppLocalizations? l10n,
]) {
  final time = DateFormat('hh:mm a', l10n?.localeName ?? 'ar').format(checkIn);
  if (sameDay(checkIn, selectedDay)) return time;
  return l10n?.hrAttFromYesterday(time) ?? 'من الأمس $time';
}

/// TAS-576: the logs of one delegate that belong to [day], from all of the
/// delegate's logs (HR attendance tab, and since TAS-585 the admin home).
/// Each log should carry its doc id under [kAttendanceDocIdKey] (TAS-574).
///
/// * The day's own logs (timestamp inside the day; a log with no timestamp
///   stays, as before).
/// * A check-out after midnight paired with a check-in of [day] (by
///   `relatedCheckInId` / `checkOutDocId`, or the old same-day fallback):
///   kept, so the past day is not auto-closed by mistake.
/// * A check-out of [day] whose check-in is from the day before: dropped, so
///   it does not stand alone on the next day.
/// * A check-in from the day before with no check-out that is still running
///   (`MissingCheckOutRule.isRunning`): added, so the delegate shows present.
List<Map<String, dynamic>> logsForDay(
  Iterable<Map<String, dynamic>> logs,
  DateTime day,
  DateTime now,
) {
  final start = DateTime(day.year, day.month, day.day);
  final end = DateTime(day.year, day.month, day.day, 23, 59, 59);
  final prevStart = start.subtract(const Duration(days: 1));
  final lateEnd = end.add(kAttendanceAutoCloseAfter);

  DateTime? at(Map<String, dynamic> log) {
    final ts = log['timestamp'];
    return ts is Timestamp ? ts.toDate() : null;
  }

  bool inDay(DateTime t) => !t.isBefore(start) && !t.isAfter(end);

  final window = <Map<String, dynamic>>[];
  final out = <Map<String, dynamic>>[];
  for (final log in logs) {
    final t = at(log);
    if (t == null) {
      out.add(log);
      continue;
    }
    if (!t.isBefore(prevStart) && !t.isAfter(lateEnd)) window.add(log);
  }

  final add = <Map<String, dynamic>>{};
  final drop = <Map<String, dynamic>>{};
  for (final s in pairAttendanceSessions(window)) {
    final inT = s.checkInTime;
    final outLog = s.checkOut;
    final outT = s.checkOutTime;
    if (inDay(inT)) {
      if (outLog != null && outT != null && outT.isAfter(end)) add.add(outLog);
    } else if (inT.isBefore(start)) {
      if (outLog != null && outT != null && inDay(outT)) drop.add(outLog);
      if (outT == null &&
          MissingCheckOutRule.isRunning(checkIn: inT, now: now)) {
        add.add(s.checkIn);
      }
    }
  }

  for (final log in window) {
    final t = at(log)!;
    if (drop.contains(log)) continue;
    if (inDay(t) || add.contains(log)) out.add(log);
  }
  return out;
}

/// TAS-585: when a day's range query fails (its composite index is not
/// there yet), the fallback reads at most this many logs instead of the
/// whole history.
const int kAttendanceRangeFallbackLimit = 1000;
