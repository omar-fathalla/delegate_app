import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/attendance/domain/attendance_session_pairing.dart';
import 'package:delegate_app/features/attendance/domain/missing_check_out_rule.dart';
import 'package:delegate_app/features/hr/presentation/pages/tabs/hr_attendance_tab.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

// TAS-576: which logs of a delegate belong to the selected day in the HR tab.
Map<String, dynamic> _log(
  String id,
  String type,
  DateTime at, {
  String? relatedTo,
}) => {
  kAttendanceDocIdKey: id,
  'type': type,
  'timestamp': Timestamp.fromDate(at),
  'relatedCheckInId': ?relatedTo,
};

List<String> _ids(List<Map<String, dynamic>> logs) =>
    logs.map((l) => l[kAttendanceDocIdKey].toString()).toList()..sort();

void main() {
  final today = DateTime(2026, 11, 29);
  final yesterday = DateTime(2026, 11, 28);
  final at2am = DateTime(2026, 11, 29, 2);

  setUpAll(() => initializeDateFormatting('ar'));
  setUp(() => MissingCheckOutRule.debugSet(DateTime(2026, 11, 1)));
  tearDown(MissingCheckOutRule.debugReset);

  test('(a) yesterday 20:00 still running at 02:00 counts today', () {
    final logs = [_log('in', 'check_in', DateTime(2026, 11, 28, 20))];
    expect(_ids(logsForHrDay(logs, today, at2am)), ['in']);
    // And yesterday still shows it too.
    expect(_ids(logsForHrDay(logs, yesterday, at2am)), ['in']);
  });

  test(
    '(b) yesterday 20:00 with a check-out at 01:00 is not present today',
    () {
      final logs = [
        _log('in', 'check_in', DateTime(2026, 11, 28, 20)),
        _log('out', 'check_out', DateTime(2026, 11, 29, 1), relatedTo: 'in'),
      ];
      expect(
        logsForHrDay(logs, today, at2am),
        isEmpty,
        reason: 'no lone check-out today',
      );
      // Yesterday keeps the after-midnight check-out (no wrong auto-close).
      expect(_ids(logsForHrDay(logs, yesterday, at2am)), ['in', 'out']);
    },
  );

  test('(c) yesterday 09:00-17:00 does not touch today', () {
    final logs = [
      _log('in', 'check_in', DateTime(2026, 11, 28, 9)),
      _log('out', 'check_out', DateTime(2026, 11, 28, 17), relatedTo: 'in'),
    ];
    expect(logsForHrDay(logs, today, at2am), isEmpty);
    expect(_ids(logsForHrDay(logs, yesterday, at2am)), ['in', 'out']);
  });

  test('(d) past 11.5 h it is no longer carried over', () {
    final logs = [_log('in', 'check_in', DateTime(2026, 11, 28, 14))];
    expect(logsForHrDay(logs, today, at2am), isEmpty);
  });

  test('(e) rule off or check-in before its date: old behaviour', () {
    final logs = [_log('in', 'check_in', DateTime(2026, 11, 28, 20))];
    MissingCheckOutRule.debugReset();
    expect(logsForHrDay(logs, today, at2am), isEmpty, reason: 'rule off');
    MissingCheckOutRule.debugSet(DateTime(2026, 11, 29));
    expect(
      logsForHrDay(logs, today, at2am),
      isEmpty,
      reason: 'before the rule date',
    );
  });

  test('(f) old logs with no relatedCheckInId (same-day fallback)', () {
    final logs = [
      _log('in', 'check_in', DateTime(2026, 11, 28, 20)),
      _log('out', 'check_out', DateTime(2026, 11, 28, 23)),
    ];
    // Closed the same day: nothing carried over to today.
    expect(logsForHrDay(logs, today, at2am), isEmpty);
    expect(_ids(logsForHrDay(logs, yesterday, at2am)), ['in', 'out']);
  });

  test(
    'today\'s own session and a carried-over one from another delegate stay apart',
    () {
      final logs = [
        _log('in1', 'check_in', DateTime(2026, 11, 29, 1)),
        _log('old', 'check_in', DateTime(2026, 11, 20, 20)),
      ];
      expect(_ids(logsForHrDay(logs, today, at2am)), ['in1']);
    },
  );

  test('check-in label says «من امبارح» only for another day', () {
    final t = DateTime(2026, 11, 28, 20);
    expect(hrCheckInLabel(t, yesterday), isNot(contains('امبارح')));
    expect(hrCheckInLabel(t, today), startsWith('من امبارح'));
  });
}
