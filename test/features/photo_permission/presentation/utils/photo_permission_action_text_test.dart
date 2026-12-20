import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/utils/photo_permission_action_text.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-990: every photo permission action result has a translated text,
/// and the Arabic text is the one the bloc used to send (Maestro flows and
/// staff who read Arabic see no change).
void main() {
  final ar = lookupAppLocalizations(const Locale('ar'));
  final en = lookupAppLocalizations(const Locale('en'));
  final arabic = RegExp(r'[؀-ۿ]');

  const oldArabic = {
    PhotoPermissionActionResult.approvedActive:
        'تمت الموافقة على إذن التصوير وتفعيله بنجاح.',
    PhotoPermissionActionResult.approvedWaitingSupervisor:
        'تمت الموافقة على إذن التصوير، وفي انتظار تفعيله من المشرف.',
    PhotoPermissionActionResult.rejected: 'تم رفض طلب إذن التصوير.',
    PhotoPermissionActionResult.enabled: 'تم تفعيل إذن التصوير بنجاح للمناديب.',
    PhotoPermissionActionResult.paused: 'تم إيقاف/تجميد إذن التصوير مؤقتاً.',
    PhotoPermissionActionResult.photoDeleted: 'تم حذف الصورة بنجاح',
    PhotoPermissionActionResult.permissionDeleted: 'تم حذف إذن التصوير بنجاح.',
    PhotoPermissionActionResult.branchesUpdated: 'تم تعديل الفروع بنجاح',
    PhotoPermissionActionResult.datesUpdated:
        'تم تعديل تاريخ صلاحية إذن التصوير بنجاح',
  };

  test('Arabic texts are the old bloc texts', () {
    for (final e in oldArabic.entries) {
      expect(photoPermissionActionText(ar, e.key), e.value, reason: e.key.name);
    }
    expect(
      photoPermissionActionText(ar, PhotoPermissionActionResult.requested),
      ar.photoReqSent,
    );
  });

  test('English texts have no Arabic and differ per result', () {
    final seen = <String>{};
    for (final r in PhotoPermissionActionResult.values) {
      final text = photoPermissionActionText(en, r);
      expect(text, isNotEmpty, reason: r.name);
      expect(arabic.hasMatch(text), isFalse, reason: '${r.name}: $text');
      expect(seen.add(text), isTrue, reason: 'duplicate text for ${r.name}');
    }
  });
}
