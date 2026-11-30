// TAS-363: HR sees «بدون إنترنت» on offline records (a flag, not a pay rule).
import 'package:delegate_app/features/hr/presentation/pages/hr_delegate_attendance_detail_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('online record: no flag', () {
    expect(offlineAttendanceFlag({'type': 'check_in'}, null).any, isFalse);
  });

  test('offline check-in with trusted time', () {
    final f = offlineAttendanceFlag({
      'offlineCheckIn': true,
      'timeTrusted': true,
    }, null);
    expect(f.checkIn, isTrue);
    expect(f.checkOut, isFalse);
    expect(f.timeUntrusted, isFalse);
  });

  test('offline check-out with untrusted time (from either record)', () {
    final a = offlineAttendanceFlag({
      'offlineCheckOut': true,
      'checkOutTimeTrusted': false,
    }, null);
    expect(a.checkOut, isTrue);
    expect(a.timeUntrusted, isTrue);
    final b = offlineAttendanceFlag({}, {
      'offlineCheckOut': true,
      'timeTrusted': false,
    });
    expect(b.checkOut, isTrue);
    expect(b.timeUntrusted, isTrue);
  });

  group('TAS-445: reason per event', () {
    test('check-in reason from the check-in record (server-written)', () {
      final f = offlineAttendanceFlag({
        'source': 'server',
        'offlineCheckIn': true,
        'timeTrusted': false,
        'offlineTimeIssue': 'in_future',
      }, null);
      expect(f.checkInUntrusted, isTrue);
      expect(f.checkInIssue, 'in_future');
      expect(f.checkOutIssue, isNull);
      final tip = offlineAttendanceTooltip(f);
      expect(tip, contains('الحضور'));
      expect(tip, contains('وقت الهاتف كان في المستقبل'));
      expect(tip, isNot(contains('الانصراف')));
      expect(tip, isNot(contains('الساعات')));
    });

    test(
      'check-out reason: prefixed field on the check-in, else the linked check-out',
      () {
        final a = offlineAttendanceFlag({
          'source': 'server',
          'offlineCheckOut': true,
          'checkOutTimeTrusted': false,
          'checkOutOfflineTimeIssue': 'too_old',
          'offlineTimeIssue':
              'in_future', // the check-in's own reason, not used
        }, null);
        expect(a.checkOutIssue, 'too_old');
        expect(a.checkInIssue, isNull); // check-in itself was online
        final b = offlineAttendanceFlag(
          {'source': 'server'},
          {
            'source': 'server',
            'offlineCheckOut': true,
            'timeTrusted': false,
            'offlineTimeIssue': 'before_last_session',
          },
        );
        expect(b.checkOutIssue, 'before_last_session');
      },
    );

    test(
      'old app check-in (no source) with a server check-out: reason from the check-out record',
      () {
        // delegateCheckOut writes checkOutOfflineTimeIssue on the check-in but
        // never sets its source, so that copy is not verifiable; the linked
        // server-written check-out carries the reason.
        final f = offlineAttendanceFlag(
          {
            'offlineCheckOut': true,
            'checkOutTimeTrusted': false,
            'checkOutOfflineTimeIssue': 'in_future',
          },
          {
            'source': 'server',
            'offlineCheckOut': true,
            'timeTrusted': false,
            'offlineTimeIssue': 'too_old',
          },
        );
        expect(f.checkOutIssue, 'too_old');
      },
    );

    test('trusted check-in and untrusted check-out keep their own states', () {
      final f = offlineAttendanceFlag({
        'source': 'server',
        'offlineCheckIn': true,
        'timeTrusted': true,
        'offlineCheckOut': true,
        'checkOutTimeTrusted': false,
        'checkOutOfflineTimeIssue': 'device_untrusted',
      }, null);
      final lines = offlineAttendanceTooltip(f).split('\n');
      expect(lines[0], startsWith('الحضور'));
      expect(lines[0], contains('وقت التسجيل على الهاتف'));
      expect(lines[1], startsWith('الانصراف'));
      expect(lines[1], contains('ساعة الهاتف غير موثوقة'));
    });

    test(
      'no reason without source == server (old or client-written records)',
      () {
        final f = offlineAttendanceFlag({
          'offlineCheckIn': true,
          'timeTrusted': false,
          'offlineTimeIssue': 'in_future',
        }, null);
        expect(f.checkInUntrusted, isTrue);
        expect(f.checkInIssue, isNull);
        expect(offlineAttendanceTooltip(f), isNot(contains('السبب')));
      },
    );

    test('unknown reason shows no reason; HR adjustment is mentioned', () {
      final f = offlineAttendanceFlag({
        'source': 'server',
        'offlineCheckIn': true,
        'timeTrusted': false,
        'offlineTimeIssue': 'something_new',
        'isManuallyAdjusted': true,
      }, null);
      final tip = offlineAttendanceTooltip(f);
      expect(tip, isNot(contains('السبب')));
      expect(tip, contains('عدّل الـ HR الوقت'));
      expect(tip, contains('وكان الوقت المعتمد'));
      expect(tip, contains('الوقت المعتمد الآن هو تعديل الـ HR'));
    });

    test('every server reason has Arabic text', () {
      for (final k in const [
        'device_untrusted',
        'no_captured_time',
        'in_future',
        'too_old',
        'before_last_sync',
        'before_last_session',
      ]) {
        expect(kOfflineTimeIssueText[k], isNotNull, reason: k);
      }
    });
  });

  group('TAS-445: qrCheck note', () {
    test('normal values and a missing field give no note', () {
      for (final v in const ['signed', 'legacy', 'none']) {
        expect(qrReviewNote({'qrCheck': v}), isNull, reason: v);
      }
      expect(qrReviewNote({}), isNull);
      expect(qrReviewNote({'qrCheck': ''}), isNull);
      expect(qrReviewNote({'qrCheck': 3}), isNull);
      expect(qrReviewNote({'qrCheck': true}), isNull);
    });

    test('the five review values each have their own note', () {
      final notes = {
        for (final v in const [
          'none_on_qr_branch',
          'none_offline_qr_mode',
          'signed_stale',
          'qr_old_offline',
          'qr_invalid_offline',
        ])
          v: qrReviewNote({'qrCheck': v}),
      };
      expect(notes.values.every((n) => n != null), isTrue);
      expect(notes.values.toSet().length, 5);
      expect(
        notes['none_on_qr_branch'],
        'لا يحتوي السجل على قراءة QR، والفرع لديه QR.',
      );
    });

    test('an unknown text is shown as unknown, not as a failed QR', () {
      expect(qrReviewNote({'qrCheck': 'future_value'}), 'قيمة QR غير معروفة.');
    });
  });
}
