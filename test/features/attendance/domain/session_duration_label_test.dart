import 'package:delegate_app/features/attendance/domain/entities/attendance.dart';
import 'package:delegate_app/features/attendance/domain/missing_check_out_rule.dart';
import 'package:delegate_app/features/attendance/domain/session_duration_label.dart';
import 'package:flutter_test/flutter_test.dart';

// TAS-618: one duration rule for the home card and the attendance tab.
void main() {
  Attendance s(Duration ago, {Duration? worked, bool auto = false}) {
    final inT = DateTime.now().subtract(ago);
    return Attendance(
      id: 'a',
      userId: 'u',
      organizationId: 'o',
      checkInTime: inT,
      checkOutTime: worked == null ? null : inT.add(worked),
      isAutoCheckOut: auto,
    );
  }

  tearDown(MissingCheckOutRule.debugReset);

  test('closed: hh:mm', () {
    expect(
      sessionDurationLabel(
        s(
          const Duration(hours: 9),
          worked: const Duration(hours: 8, minutes: 5),
        ),
      ),
      '08:05',
    );
  });

  test('still open: --:--, never a word in the value', () {
    MissingCheckOutRule.debugSet(DateTime(2020));
    final open = s(const Duration(hours: 2));
    expect(open.isActive, isTrue);
    expect(sessionDurationLabel(open), '--:--');
  });

  test('forgotten (rule on): 00:00', () {
    MissingCheckOutRule.debugSet(DateTime(2020));
    expect(sessionDurationLabel(s(const Duration(hours: 13))), '00:00');
  });

  test('rule off: closed by itself after 11.5 h shows 11:30', () {
    MissingCheckOutRule.debugSet(null);
    expect(sessionDurationLabel(s(const Duration(hours: 13))), '11:30');
  });
}
