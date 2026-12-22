import 'package:flutter/foundation.dart';

enum WeeklyDayOffMode {
  /// The same weekday every week.
  fixed('fixed'),

  /// Any one day a week: the first day the delegate does not attend.
  flexible('flexible');

  const WeeklyDayOffMode(this.code);

  final String code;
}

/// TAS-1116: a delegate's weekly day off, saved with the salary settings in
/// `user_wallets/{uid}` (`weeklyOffMode`, `weeklyOffDay`).
///
/// A wallet with no setting, or a wrong value, keeps the old rule: Friday.
@immutable
class WeeklyDayOff {
  const WeeklyDayOff.fixed(this.weekday) : mode = WeeklyDayOffMode.fixed;

  const WeeklyDayOff.flexible([this.weekday = DateTime.friday])
    : mode = WeeklyDayOffMode.flexible;

  factory WeeklyDayOff.fromWallet(Map<String, dynamic> wallet) {
    final raw = wallet['weeklyOffDay'];
    final day = raw is num && weekdays.contains(raw)
        ? raw.toInt()
        : DateTime.friday;
    return wallet['weeklyOffMode'] == WeeklyDayOffMode.flexible.code
        ? WeeklyDayOff.flexible(day)
        : WeeklyDayOff.fixed(day);
  }

  static const friday = WeeklyDayOff.fixed(DateTime.friday);

  /// The week runs from Saturday to Friday.
  static const weekdays = [
    DateTime.saturday,
    DateTime.sunday,
    DateTime.monday,
    DateTime.tuesday,
    DateTime.wednesday,
    DateTime.thursday,
    DateTime.friday,
  ];

  final WeeklyDayOffMode mode;

  /// `DateTime.weekday` of the fixed day. In flexible mode it only remembers
  /// the last fixed day chosen.
  final int weekday;

  bool get isFlexible => mode == WeeklyDayOffMode.flexible;

  Map<String, dynamic> toWallet() => {
    'weeklyOffMode': mode.code,
    'weeklyOffDay': weekday,
  };

  /// Days off from day 1 of [month] to [lastDay] (a day of that month).
  ///
  /// Flexible: each week has one day off, the first day not in
  /// [attendedDays] (local midnights, any month), and it belongs to the month
  /// it falls in. A week attended on all seven days takes its Friday, so it
  /// pays six days, as attending the fixed day off does. The days so far of a
  /// week still running, all attended, have none yet.
  int daysOffInMonth(
    DateTime month, {
    required int lastDay,
    Set<DateTime> attendedDays = const {},
  }) {
    var off = 0;
    if (!isFlexible) {
      for (var d = 1; d <= lastDay; d++) {
        if (DateTime(month.year, month.month, d).weekday == weekday) off++;
      }
      return off;
    }
    // Days since Saturday: Saturday 0 ... Friday 6.
    final lead = (DateTime(month.year, month.month).weekday + 1) % 7;
    for (var sat = 1 - lead; sat <= lastDay; sat += 7) {
      var d = sat;
      while (d < sat + 6 &&
          attendedDays.contains(DateTime(month.year, month.month, d))) {
        d++;
      }
      if (d >= 1 && d <= lastDay) off++;
    }
    return off;
  }

  @override
  bool operator ==(Object other) =>
      other is WeeklyDayOff && other.mode == mode && other.weekday == weekday;

  @override
  int get hashCode => Object.hash(mode, weekday);
}
