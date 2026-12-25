// TAS-1122 / TAS-1124: the screens read a window of attendance_logs. The
// window must be at least as wide as what each screen keeps, so nothing shown
// or paid changes.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:delegate_app/core/time/company_clock.dart';
import 'package:delegate_app/features/attendance/data/attendance_read_window.dart';
import 'package:delegate_app/features/attendance/domain/attendance_day_logs.dart';
import 'package:delegate_app/features/attendance/domain/attendance_session_pairing.dart';
import 'package:delegate_app/features/attendance/domain/missing_check_out_rule.dart';
import 'package:delegate_app/features/hr/domain/entities/company_payroll_config.dart';
import 'package:delegate_app/features/hr/domain/services/delegate_payroll_calculator.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../hr/domain/services/payroll_fixtures.dart';

Map<String, dynamic> _log(String id, String type, DateTime at) => {
  kAttendanceDocIdKey: id,
  'type': type,
  'delegateId': 'd1',
  'companyId': 'c1',
  'timestamp': Timestamp.fromDate(at),
};

void main() {
  late FakeFirebaseFirestore db;

  setUpAll(CairoClock.ensureInitialized);

  setUp(() {
    db = FakeFirebaseFirestore();
    MissingCheckOutRule.debugSet(DateTime(2026, 1, 1));
  });
  tearDown(MissingCheckOutRule.debugReset);

  Future<void> save(Iterable<Map<String, dynamic>> logs) async {
    for (final l in logs) {
      await db
          .collection('attendance_logs')
          .doc(l[kAttendanceDocIdKey] as String)
          .set({...l}..remove(kAttendanceDocIdKey));
    }
  }

  Future<List<Map<String, dynamic>>> read(AttendanceReadWindow w) async => [
    for (final d
        in (await w
                .applyTo(
                  db
                      .collection('attendance_logs')
                      .where('companyId', isEqualTo: 'c1'),
                )
                .get())
            .docs)
      {...d.data(), kAttendanceDocIdKey: d.id},
  ];

  Set<String> ids(Iterable<Map<String, dynamic>> logs) => {
    for (final l in logs) l[kAttendanceDocIdKey] as String,
  };

  test('another company is never read', () async {
    await save([
      _log('mine', 'check_in', DateTime(2026, 12, 10, 9)),
      {
        ..._log('other', 'check_in', DateTime(2026, 12, 10, 9)),
        'companyId': 'c2',
      },
    ]);
    expect(ids(await read(AttendanceReadWindow.day(DateTime(2026, 12, 10)))), {
      'mine',
    });
  });

  group('today', () {
    test('covers the whole calendar day of every company zone', () {
      // Every half hour of a year, so both clock changes in Cairo are in.
      for (
        var now = DateTime.utc(2026);
        now.year == 2026;
        now = now.add(const Duration(minutes: 30))
      ) {
        final justBefore = AttendanceReadWindow.today(
          now,
        ).from.subtract(const Duration(milliseconds: 1));
        for (final zone in [CompanyClock.cairoZone, CompanyClock.dubaiZone]) {
          expect(
            CompanyClock.isSameCalendarDay(justBefore, now, zone),
            isFalse,
            reason: '$zone at $now: a record of today is outside the window',
          );
        }
      }
    });

    test('old history is not read', () async {
      final now = DateTime.now();
      await save([
        _log('old', 'check_in', now.subtract(const Duration(days: 2))),
        _log('new', 'check_in', now.subtract(const Duration(hours: 1))),
      ]);
      expect(ids(await read(AttendanceReadWindow.today(now))), {'new'});
    });
  });

  group('day', () {
    test('logsForDay gives the same logs as with the whole history', () async {
      final all = [
        // Three weeks of normal days.
        for (var d = 1; d <= 21; d++) ...[
          _log('in$d', 'check_in', DateTime(2026, 12, d, 9)),
          _log('out$d', 'check_out', DateTime(2026, 12, d, 17)),
        ],
        // Night shifts over midnight, linked and not linked.
        _log('nightIn', 'check_in', DateTime(2026, 12, 10, 22)),
        {
          ..._log('nightOut', 'check_out', DateTime(2026, 12, 11, 6)),
          'relatedCheckInId': 'nightIn',
        },
        _log('lateIn', 'check_in', DateTime(2026, 12, 14, 23, 30)),
        _log('lateOut', 'check_out', DateTime(2026, 12, 15, 1)),
        // Still running at `now`.
        _log('running', 'check_in', DateTime(2026, 12, 21, 23)),
      ];
      await save(all);
      final now = DateTime(2026, 12, 22, 2);
      for (var d = 1; d <= 22; d++) {
        final day = DateTime(2026, 12, d);
        final window = await read(AttendanceReadWindow.day(day));
        expect(
          ids(logsForDay(window, day, now)),
          ids(logsForDay(all, day, now)),
          reason: 'day $d',
        );
        expect(window.length, lessThan(all.length));
      }
    });
  });

  group('payrollMonth', () {
    test('the month before the first week and the check-out after the last day '
        'are read', () {
      final w = AttendanceReadWindow.payrollMonth(DateTime(2026, 12));
      expect(w.from, DateTime(2026, 11, 25));
      expect(w.before, DateTime(2027, 1, 3));
    });

    for (final mode in ['fixed', 'flexible']) {
      test('$mode day off: same payroll as with the whole history', () async {
        final d = fakePayrollDelegate(uid: 'd1');
        final all = <Map<String, dynamic>>[];
        // Oct 1 to Dec 31, a different missing day every week, some nights.
        for (
          var day = DateTime(2026, 10, 1);
          day.isBefore(DateTime(2027));
          day = DateTime(day.year, day.month, day.day + 1)
        ) {
          if ((day.day + day.month) % 6 == 0) continue;
          final id = '${day.month}-${day.day}';
          final night = day.day % 5 == 0 || day.day >= 30;
          final start = DateTime(day.year, day.month, day.day, night ? 20 : 9);
          all.add(_log('in$id', 'check_in', start));
          all.add({
            ..._log(
              'out$id',
              'check_out',
              start.add(Duration(hours: 6 + day.day % 3)),
            ),
            if (day.day.isEven) 'relatedCheckInId': 'in$id',
          });
        }
        await save(all);

        for (final m in [10, 11, 12]) {
          final month = DateTime(2026, m);
          final window = await read(AttendanceReadWindow.payrollMonth(month));
          expect(window.length, lessThan(all.length));
          DelegatePayrollItem pay(List<Map<String, dynamic>> attendance) =>
              DelegatePayrollCalculator.compute(
                delegate: d,
                config: const CompanyPayrollConfig(
                  companyUID: kFakePayrollCompany,
                ),
                wallet: {'weeklyOffMode': mode},
                attendance: attendance,
                leaves: const [],
                penalties: const [],
                month: month,
                now: DateTime(2027, 1, 5),
              );
          final expected = pay(all);
          final actual = pay(window);
          expect(actual.netSalary, expected.netSalary, reason: 'month $m');
          expect(actual.attendedDays, expected.attendedDays);
          expect(actual.absentDays, expected.absentDays);
          expect(actual.totalWorkMinutes, expected.totalWorkMinutes);
          expect(actual.totalWorkMinutes, greaterThan(0));
        }
      });
    }
  });

  test('month keeps exactly the records stamped in it', () async {
    await save([
      _log('nov', 'check_in', DateTime(2026, 11, 30, 23, 59, 59)),
      _log('first', 'check_in', DateTime(2026, 12)),
      _log('last', 'check_out', DateTime(2026, 12, 31, 23, 59, 59)),
      _log('jan', 'check_in', DateTime(2027)),
    ]);
    expect(ids(await read(AttendanceReadWindow.month(DateTime(2026, 12)))), {
      'first',
      'last',
    });
  });
}
