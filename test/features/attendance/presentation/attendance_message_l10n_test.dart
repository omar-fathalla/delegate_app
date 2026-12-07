import 'package:delegate_app/features/attendance/domain/attendance_action_messages.dart';
import 'package:delegate_app/features/attendance/presentation/l10n/attendance_message_l10n.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-729: attendance messages built in Arabic by the data layer and the
/// check-in callables read in English when the app is in English, and stay
/// exactly the same in Arabic.
void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final ar = lookupAppLocalizations(const Locale('ar'));

  test('data-layer constants translate to English', () {
    expect(
      localizeAttendanceMessage(kCheckInOfflineMessage, en),
      en.attMsgCheckInOffline,
    );
    expect(
      localizeAttendanceMessage(kAlreadyCheckedOutMessage, en),
      'You have already checked out.',
    );
    expect(
      localizeAttendanceMessage(offlineCheckInSavedMessage('9:05 AM'), en),
      contains('9:05 AM'),
    );
  });

  test('server refusals (functions MESSAGES) translate, with the distance', () {
    expect(
      localizeAttendanceMessage(
        'الفرع ده الحضور فيه بالـ QR. امسح الكود المطبوع في الفرع.',
        en,
      ),
      en.attSrvQrMissing,
    );
    expect(
      localizeAttendanceMessage(
        'إنت برّه نطاق الفرع (1234 متر). المسموح 200 متر.',
        en,
      ),
      "You're outside the work zone (1234 m away). Allowed: 200 m.",
    );
    expect(
      localizeAttendanceMessage(
        'أنت خارج نطاق الفرع (900 متر). النطاق المسموح: 150 متر لـتسجيل الانصراف.',
        en,
      ),
      "You're outside the work zone (900 m away). Allowed range for check-out: 150 m.",
    );
    expect(
      localizeAttendanceMessage(
        offlineRecordRejectedMessage(
          'الكود ده قديم، والمشرف عمل كود جديد للفرع. امسح الكود المطبوع في الفرع دلوقتي.',
        ),
        en,
      ),
      startsWith(
        'Attendance saved offline was not recorded: This code is out of date',
      ),
    );
  });

  test('Arabic is unchanged and unknown text passes through', () {
    for (final m in [
      kCheckInOfflineMessage,
      kCheckOutUnknownMessage,
      offlineCheckOutSavedMessage('٩:٠٥ م'),
      'إنت برّه نطاق الفرع (1234 متر). المسموح 200 متر.',
      'أنت خارج نطاق الفرع (900 متر). النطاق المسموح: 150 متر لـتسجيل الحضور.',
      'لديك تسجيل حضور نشط في فرع T3. يرجى تسجيل الانصراف أولاً.',
    ]) {
      expect(localizeAttendanceMessage(m, ar), m);
    }
    expect(localizeAttendanceMessage('رسالة جديدة', en), 'رسالة جديدة');
  });
}
