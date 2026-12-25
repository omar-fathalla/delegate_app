import 'package:cloud_firestore/cloud_firestore.dart';

/// TAS-1122 / TAS-1124: how much of `attendance_logs` a screen reads.
///
/// The screens used to read every record a company (or chain) ever had and
/// keep one day or one month of it in Dart. The windows below are only a
/// pre-filter: each one is wider than what the screen keeps, so the local
/// filters and the results stay the same.
///
/// Every record carries a `timestamp` of type [Timestamp] (counted on prod on
/// 25 Dec 2026: 427,199 of 427,199), so the range drops nothing real. Indexes:
/// `attendance_logs (companyId, timestamp)` and `(organizationId, timestamp)`.
class AttendanceReadWindow {
  const AttendanceReadWindow({required this.from, this.before});

  /// Inclusive.
  final DateTime from;

  /// Exclusive; null = no upper bound.
  final DateTime? before;

  /// Everything that can fall on «today» in any company zone: a calendar day
  /// lasts at most 25 hours (the day the clocks go back), so it never started
  /// more than 25 hours before [now]. One hour more for a device clock that is
  /// a little ahead.
  factory AttendanceReadWindow.today(DateTime now) =>
      AttendanceReadWindow(from: now.subtract(const Duration(hours: 26)));

  /// What `logsForDay` looks at for [day] (device days): from the start of the
  /// day before (a session still running) to 11.5 hours after the day ends (a
  /// check-out after midnight).
  factory AttendanceReadWindow.day(DateTime day) => AttendanceReadWindow(
    from: DateTime(day.year, day.month, day.day - 1),
    before: DateTime(day.year, day.month, day.day + 2),
  );

  /// What `DelegatePayrollCalculator.compute` needs for [month]: six days
  /// before it (TAS-1116: a flexible day off reads the whole week the month
  /// starts in) and two days after it (the check-out of a session that began
  /// on the last evening).
  factory AttendanceReadWindow.payrollMonth(DateTime month) =>
      AttendanceReadWindow(
        from: DateTime(month.year, month.month, -5),
        before: DateTime(month.year, month.month + 1, 3),
      );

  /// The records stamped inside [month] only.
  factory AttendanceReadWindow.month(DateTime month) => AttendanceReadWindow(
    from: DateTime(month.year, month.month),
    before: DateTime(month.year, month.month + 1),
  );

  Query<Map<String, dynamic>> applyTo(Query<Map<String, dynamic>> query) {
    final lower = query.where(
      'timestamp',
      isGreaterThanOrEqualTo: Timestamp.fromDate(from),
    );
    final end = before;
    return end == null
        ? lower
        : lower.where('timestamp', isLessThan: Timestamp.fromDate(end));
  }
}
