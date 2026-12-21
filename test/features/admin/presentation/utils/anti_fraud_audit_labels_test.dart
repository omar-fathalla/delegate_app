// TAS-775: stored Arabic audit values map to l10n labels at display time;
// the stored data and the internal "unknown branch" sentinel stay Arabic.
import 'package:delegate_app/features/admin/presentation/utils/anti_fraud_audit_display.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final ar = lookupAppLocalizations(const Locale('ar'));

  /// Every Arabic value the app writes to `security_audit_logs`
  /// (`actionType`, plus the `branchName` placeholder of device_binding).
  const known = <String, String>{
    'تسجيل حضور/انصراف': 'Check-in/out',
    'تسجيل الحضور/الانصراف': 'Check-in/check-out',
    'تسجيل حضور': 'Check-in',
    'تسجيل انصراف': 'Check-out',
    'فحص النطاق الجغرافي': 'Geofence check',
    'تحديد الفرع تلقائياً': 'Automatic branch detection',
    'محاولة تسجيل دخول من جهاز غير مصرح به':
        'Sign-in attempt from an unauthorized device',
    'إنهاء جلسة مندوب (فردي)': 'Delegate session ended (single)',
    'إنهاء جلسات شركة كاملة (جماعي)': 'All company sessions ended (bulk)',
    'خروج طارئ عام لجميع المناديب (Global Reset)':
        'Emergency sign-out of all delegates (Global Reset)',
    'محاولة تبديل جهاز': 'Device switch attempt',
  };

  final arabicLetter = RegExp(r'[؀-ۿ]');

  group('auditActionLabel', () {
    test('known values are English in English, verbatim in Arabic', () {
      known.forEach((stored, english) {
        expect(auditActionLabel(stored, en), english, reason: stored);
        expect(arabicLetter.hasMatch(auditActionLabel(stored, en)), isFalse);
        expect(auditActionLabel(stored, ar), stored, reason: stored);
      });
    });

    test('unknown values are shown as stored in both languages', () {
      for (final v in ['legacy_check', 'إجراء جديد غير معروف', '']) {
        expect(auditActionLabel(v, en), v);
        expect(auditActionLabel(v, ar), v);
      }
    });
  });

  group('auditBranchLabel and the sentinel', () {
    test('the sentinel stays the stored Arabic value', () {
      expect(kUnknownAuditBranch, 'غير محدد');
    });

    test('the sentinel is translated only for display', () {
      expect(auditBranchLabel(kUnknownAuditBranch, en), 'Not specified');
      expect(auditBranchLabel(kUnknownAuditBranch, ar), 'غير محدد');
    });

    test('the device-switch placeholder is translated, real names are not', () {
      expect(
        auditBranchLabel('محاولة تبديل جهاز', en),
        'Device switch attempt',
      );
      expect(auditBranchLabel('محاولة تبديل جهاز', ar), 'محاولة تبديل جهاز');
      expect(auditBranchLabel('فرع المعادي', en), 'فرع المعادي');
      expect(auditBranchLabel('Maadi', ar), 'Maadi');
    });

    test('resolveAuditBranchName still compares with the sentinel', () {
      // A stored sentinel is not a branch name: the branch uid wins.
      final resolved = resolveAuditBranchName(
        {'branchName': kUnknownAuditBranch, 'branchUID': 'b1'},
        [
          {'id': 'b1', 'name': 'Maadi'},
        ],
      );
      expect(resolved, 'Maadi');

      // Nothing to resolve: the sentinel comes back unchanged (Arabic), so
      // the screen's `!= kUnknownAuditBranch` checks keep working in
      // English too.
      final unknown = resolveAuditBranchName({'branchName': ''}, const []);
      expect(unknown, kUnknownAuditBranch);
      expect(unknown == kUnknownAuditBranch, isTrue);
      expect(auditBranchLabel(unknown, en), 'Not specified');
    });
  });

  group('afDaysCount keeps the old Arabic output', () {
    test('Arabic', () {
      expect(ar.afDaysCount(1), 'يوم واحد (1)');
      expect(ar.afDaysCount(2), 'يومان (2)');
      for (final n in [0, 3, 5, 10, 11, 25, 100]) {
        expect(ar.afDaysCount(n), '$n أيام', reason: '$n');
      }
    });

    test('English', () {
      expect(en.afDaysCount(1), 'one day (1)');
      expect(en.afDaysCount(2), 'two days (2)');
      expect(en.afDaysCount(5), '5 days');
    });
  });
}
