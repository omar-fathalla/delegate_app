// TAS-574: one pairing of check-in → check-out for payroll and the HR tabs.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/attendance/domain/attendance_session_pairing.dart';
import 'package:delegate_app/features/attendance/domain/missing_check_out_rule.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _in(String id, DateTime at, [Map<String, dynamic> extra = const {}]) => {
      kAttendanceDocIdKey: id,
      'type': 'check_in',
      'timestamp': Timestamp.fromDate(at),
      ...extra,
    };

Map<String, dynamic> _out(String id, DateTime at, [Map<String, dynamic> extra = const {}]) => {
      kAttendanceDocIdKey: id,
      'type': 'check_out',
      'timestamp': Timestamp.fromDate(at),
      ...extra,
    };

void main() {
  tearDown(MissingCheckOutRule.debugReset);

  test('relatedCheckInId wins over the time order', () {
    final sessions = pairAttendanceSessions([
      _in('a', DateTime(2026, 11, 28, 10, 57)),
      _in('b', DateTime(2026, 11, 28, 12, 57)),
      _out('o', DateTime(2026, 11, 28, 17), {'relatedCheckInId': 'b'}),
    ]);
    expect(sessions.map((s) => s.id), ['a', 'b']);
    expect(sessions[0].checkOutTime, isNull);
    expect(sessions[1].checkOutTime, DateTime(2026, 11, 28, 17));
  });

  test('checkOutDocId on the check-in, then the stamped checkOutTime', () {
    final sessions = pairAttendanceSessions([
      _in('a', DateTime(2026, 11, 20, 8), {'checkOutDocId': 'x'}),
      _out('x', DateTime(2026, 11, 20, 12)),
      _in('b', DateTime(2026, 11, 21, 8), {'checkOutTime': Timestamp.fromDate(DateTime(2026, 11, 21, 15))}),
    ]);
    expect(sessions[0].checkOutTime, DateTime(2026, 11, 20, 12));
    expect(sessions[1].checkOut, isNull);
    expect(sessions[1].checkOutTime, DateTime(2026, 11, 21, 15));
  });

  test('old data with no link: the earliest same-day check-out after it', () {
    final sessions = pairAttendanceSessions([
      _in('a', DateTime(2026, 11, 20, 8)),
      _out('x', DateTime(2026, 11, 20, 12)),
      _in('b', DateTime(2026, 11, 20, 13)),
      _out('y', DateTime(2026, 11, 20, 16)),
      _in('c', DateTime(2026, 11, 22, 8)),
      _out('z', DateTime(2026, 11, 23, 1)), // next day, no link: not paired
    ]);
    expect(sessions.map((s) => s.checkOut?[kAttendanceDocIdKey]), ['x', 'y', null]);
  });

  test('the flags are read per session', () {
    MissingCheckOutRule.debugSet(DateTime(2026, 11, 28));
    final now = DateTime(2026, 11, 29, 21);
    final sessions = pairAttendanceSessions([
      _in('a', DateTime(2026, 11, 28, 10, 57), {'missingCheckOut': true}),
      _in('b', DateTime(2026, 11, 28, 12, 57), {'isManuallyAdjusted': true}),
      _out('o', DateTime(2026, 11, 28, 17), {'relatedCheckInId': 'b', 'isManuallyAdjusted': true}),
    ]);
    expect(sessions[0].isUnpaid(now), isTrue);
    expect(sessions[1].isUnpaid(now), isFalse);
  });
}
