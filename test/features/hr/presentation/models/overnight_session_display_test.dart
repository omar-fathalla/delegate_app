// TAS-530: a shift crossing midnight shows «حاضر الآن» to HR (not an auto
// check-out of 11.5 h, and not an incomplete-session error) until 11.5 h pass.
import 'package:delegate_app/features/attendance/domain/attendance_auto_close.dart';
import 'package:delegate_app/features/attendance/domain/missing_check_out_rule.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_delegate_attendance_detail_screen.dart';
import 'package:delegate_app/features/hr/presentation/pages/tabs/hr_attendance_tab.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_test/flutter_test.dart';

Delegate _delegate() => Delegate(
      uid: 'del1',
      firstName: 'Ahmed',
      middleName: 'Ali',
      lastName: 'Hassan',
      fullName: 'Ahmed Ali Hassan',
      nationalityID: '29501010101234',
      motherName: 'Mother',
      city: 'Cairo',
      phoneNumber: '01012345678',
      gender: DelegateGender.male,
      position: DelegatePosition.promoter,
      birthDate: DateTime(1995, 1, 1),
      organizationUID: 'org1',
      organizationName: 'Org',
      companyUID: 'comp1',
      companyName: 'Company',
      status: DelegateStatus.active,
      delegatePublicId: 'del_pub1',
      allReceiptCodes: const [],
      createdAt: DateTime(2024, 1, 1),
      createdBy: 'admin',
      hasPendingUpdate: false,
      isDeductedFromCompany: false,
      isPrinted: false,
      isProfileComplete: true,
      numberOfDocuments: 0,
      paymentAmount: 0,
      version: 1,
      documents: const [],
      role: UserRole.delegate,
    );

void main() {
  final ruleFrom = DateTime(2026, 11, 28);
  final checkIn = DateTime(2026, 12, 1, 20);
  final at2am = DateTime(2026, 12, 2, 2);

  tearDown(MissingCheckOutRule.debugReset);

  group('DelegateAttendanceSession (detail screen)', () {
    final session = DelegateAttendanceSession(id: 's1', checkInTime: checkIn, branchName: 'B');

    test('after the rule date: ongoing at 02:00', () {
      expect(session.isOngoingAt(at2am, ruleFrom: ruleFrom), isTrue);
    });

    test('rule off: the old same-day rule (not ongoing after midnight)', () {
      expect(session.isOngoingAt(at2am), isFalse);
    });

    test('an auto-closed or forgotten session is never ongoing', () {
      final auto = DelegateAttendanceSession(
        id: 's2',
        checkInTime: checkIn,
        branchName: 'B',
        isAutoCheckOut: true,
      );
      final forgotten = DelegateAttendanceSession(
        id: 's3',
        checkInTime: checkIn,
        branchName: 'B',
        isMissingCheckOut: true,
      );
      expect(auto.isOngoingAt(at2am, ruleFrom: ruleFrom), isFalse);
      expect(forgotten.isOngoingAt(at2am, ruleFrom: ruleFrom), isFalse);
    });

    test('the loaded rule date drives the screen getters', () {
      MissingCheckOutRule.debugSet(ruleFrom);
      final running = DelegateAttendanceSession(
        id: 's4',
        checkInTime: DateTime.now().subtract(const Duration(hours: 1)),
        branchName: 'B',
      );
      expect(running.isOngoing, isTrue);
      expect(running.formattedDuration, 'قيد العمل الآن');
    });
  });

  group('HRAttendanceRecord (attendance tab)', () {
    final record = HRAttendanceRecord(delegate: _delegate(), checkInTime: checkIn);

    test('after the rule date: present, 6 h so far, not 11.5 h', () {
      expect(record.isPresent, isTrue);
      expect(record.durationAt(at2am, ruleFrom: ruleFrom), const Duration(hours: 6));
      expect(record.durationAt(at2am, ruleFrom: ruleFrom), isNot(kAttendanceAutoCloseAfter));
      expect(record.formattedDurationAt(at2am, ruleFrom: ruleFrom), '6 س');
    });

    test('rule off: the old text after midnight', () {
      expect(record.durationAt(at2am), isNull);
      expect(record.formattedDurationAt(at2am), 'لم يسجل انصراف');
    });

    test('same day before midnight: unchanged', () {
      final at23 = DateTime(2026, 12, 1, 23, 15);
      expect(record.durationAt(at23), const Duration(hours: 3, minutes: 15));
      expect(record.formattedDurationAt(at23), '3 س و 15 د');
    });
  });
}
