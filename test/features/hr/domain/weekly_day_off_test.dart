// TAS-1116: the weekly day off of a delegate, a fixed weekday or any one day
// of the week (Saturday to Friday). October 2026 starts on a Thursday.
import 'package:delegate_app/core/constants.dart';
import 'package:delegate_app/features/attendance/domain/missing_check_out_rule.dart';
import 'package:delegate_app/features/hr/data/delegate_payroll_source.dart';
import 'package:delegate_app/features/hr/domain/entities/company_payroll_config.dart';
import 'package:delegate_app/features/hr/domain/services/delegate_payroll_calculator.dart';
import 'package:delegate_app/features/hr/domain/weekly_day_off.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'services/payroll_fixtures.dart';

const _flexible = {'weeklyOffMode': 'flexible', 'weeklyOffDay': 5};
final _october = DateTime(2026, 10);

/// One full shift on each of [days] of October 2026 (0 and below: September).
List<Map<String, dynamic>> _attend(Iterable<int> days) => [
  for (final d in days) ...[
    checkIn('fake-d1', DateTime(2026, 10, d, 8)),
    checkOut('fake-d1', DateTime(2026, 10, d, 17)),
  ],
];

Map<String, dynamic> _leave(String type, int day, int count) => {
  'status': 'approved',
  'type': type,
  'daysCount': count,
  'startDate': ts(2026, 10, day),
};

DelegatePayrollItem _item(
  Map<String, dynamic> dayOff, {
  Iterable<int> attended = const [],
  List<Map<String, dynamic>> leaves = const [],
  required DateTime now,
  int cap = 31,
  String mode = 'monthly_with_deductions',
}) => DelegatePayrollCalculator.compute(
  delegate: fakePayrollDelegate(annualLeaveQuota: 21),
  config: CompanyPayrollConfig(
    companyUID: kFakePayrollCompany,
    defaultMonthlyWorkingDays: cap,
  ),
  wallet: {
    'baseSalary': 6200,
    'dailyShiftHours': 9,
    'payrollCalculationMode': mode,
    ...dayOff,
  },
  attendance: _attend(attended),
  leaves: leaves,
  penalties: const [],
  month: _october,
  now: now,
);

Iterable<int> _days(int from, int to, {Set<int> except = const {}}) => [
  for (var d = from; d <= to; d++)
    if (!except.contains(d)) d,
];

void main() {
  setUp(() => MissingCheckOutRule.debugSet(null));
  tearDown(MissingCheckOutRule.debugReset);

  final november = DateTime(2026, 11, 2, 9);

  group('reading the wallet', () {
    test('no setting, or a wrong one, is Friday', () {
      for (final w in <Map<String, dynamic>>[
        {},
        {'weeklyOffDay': 0},
        {'weeklyOffDay': 8},
        {'weeklyOffDay': 2.5},
        {'weeklyOffDay': '7'},
        {'weeklyOffMode': 'other'},
      ]) {
        expect(WeeklyDayOff.fromWallet(w), WeeklyDayOff.friday, reason: '$w');
      }
    });

    test('a saved setting reads back the same', () {
      for (final o in const [
        WeeklyDayOff.fixed(DateTime.sunday),
        WeeklyDayOff.flexible(DateTime.monday),
      ]) {
        expect(WeeklyDayOff.fromWallet(o.toWallet()), o);
      }
    });
  });

  group('fixed day', () {
    test('a past month drops that weekday only', () {
      int elapsed(int day) => _item({
        'weeklyOffMode': 'fixed',
        'weeklyOffDay': day,
      }, now: november).elapsedWorkingDays;
      expect(elapsed(DateTime.friday), 26);
      expect(elapsed(DateTime.saturday), 26);
      expect(elapsed(DateTime.sunday), 27, reason: 'four Sundays');
    });

    test('the current month stops at today, and the cap still holds', () {
      const sunday = {'weeklyOffMode': 'fixed', 'weeklyOffDay': 7};
      final item = _item(
        sunday,
        attended: _days(1, 5, except: {4}),
        now: DateTime(2026, 10, 5, 20),
      );
      expect(item.elapsedWorkingDays, 4);
      expect(item.absentDays, 0);
      expect(_item(sunday, now: november, cap: 26).elapsedWorkingDays, 26);
    });

    test('attending the day off pays no extra day', () {
      final item = _item(
        const {'weeklyOffMode': 'fixed', 'weeklyOffDay': 7},
        attended: _days(1, 5),
        now: DateTime(2026, 10, 5, 20),
      );
      expect(item.attendedDays, 5);
      expect(item.payableDays, 4);
      expect(item.absentDays, 0);
    });
  });

  group('flexible day', () {
    // Friday 9 October, the end of the week 3-9.
    final weekEnd = DateTime(2026, 10, 9, 20);

    test('one missed day a week is the day off, the next are absences', () {
      for (final (missed, absent) in [
        (<int>{5}, 0),
        (<int>{9}, 0),
        (<int>{5, 6}, 1),
        (<int>{3, 6, 9}, 2),
      ]) {
        final item = _item(
          _flexible,
          attended: _days(1, 9, except: missed),
          now: weekEnd,
        );
        expect(item.elapsedWorkingDays, 8, reason: '$missed');
        expect(item.absentDays, absent, reason: '$missed');
      }
    });

    test('a week attended on seven days pays six', () {
      final item = _item(_flexible, attended: _days(1, 9), now: weekEnd);
      expect(item.attendedDays, 9);
      expect(item.payableDays, 8);
      expect(item.absentDays, 0);
    });

    test('a week still running: no day off before the first missed day', () {
      final tuesday = DateTime(2026, 10, 6, 9);
      final all = _item(_flexible, attended: _days(1, 6), now: tuesday);
      expect((all.elapsedWorkingDays, all.absentDays), (6, 0));
      final notToday = _item(_flexible, attended: _days(1, 5), now: tuesday);
      expect((notToday.elapsedWorkingDays, notToday.absentDays), (5, 0));
    });

    test('a week across two months has one day off, in one of them', () {
      // Week 26 Sep - 2 Oct: missed 26 Sep, so 1-2 Oct are both work days.
      final offBefore = _item(_flexible, now: november);
      expect(offBefore.elapsedWorkingDays, 26, reason: '5 weeks start in Oct');
      // Attended 26 Sep - 1 Oct: Friday 2 Oct is the day off.
      final offInside = _item(_flexible, attended: _days(-4, 1), now: november);
      expect(offInside.elapsedWorkingDays, 25);
      // Attended Saturday 31 Oct: that week's day off falls in November.
      final offAfter = _item(_flexible, attended: [31], now: november);
      expect(offAfter.elapsedWorkingDays, 27);
    });

    test('leaves keep their own count and never add a second day off', () {
      final item = _item(
        _flexible,
        attended: _days(1, 5),
        leaves: [
          _leave('sick', 6, 1),
          _leave('annual', 7, 1),
          _leave('annual', 20, 3), // not started yet (TAS-1114)
        ],
        now: weekEnd,
      );
      expect(item.elapsedWorkingDays, 8);
      expect(item.unpaidLeaveDays, 1);
      expect(item.approvedLeaveDays, 1);
      expect(item.absentDays, 1, reason: '8 and 9 missed, one is the day off');
    });

    test('hourly mode: the day off changes the days shown, not the pay', () {
      final attended = _days(1, 9, except: {5});
      final friday = _item(
        const {},
        attended: attended,
        now: weekEnd,
        mode: 'hourly_rate',
      );
      final flexible = _item(
        _flexible,
        attended: attended,
        now: weekEnd,
        mode: 'hourly_rate',
      );
      expect(flexible.netSalary, friday.netSalary);
      expect(flexible.elapsedWorkingDays, 8);
      expect(friday.elapsedWorkingDays, 7);
    });
  });

  test('«مرتبي» reads the week the previous month starts in', () async {
    final fs = FakeFirebaseFirestore();
    await fs.collection('user_wallets').doc('fake-d1').set({
      'companyUID': kFakePayrollCompany,
      'baseSalary': 2600,
      ..._flexible,
    });
    for (final log in _attend(_days(-4, 1))) {
      await fs.collection(kAttendanceCollection).add(log);
    }
    final est = await DelegatePayrollSource(
      fs,
    ).load(fakePayrollDelegate(), now: DateTime(2026, 11, 10, 9));
    expect(est.previous.elapsedWorkingDays, 25);
    expect(est.previous.attendedDays, 1);
  });
}
