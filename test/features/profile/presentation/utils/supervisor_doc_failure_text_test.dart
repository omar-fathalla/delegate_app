// TAS-882: the document replace / review failure on the delegate profile is
// shown in the app language. Every reason the replace path can throw has a
// text in both languages, the Arabic text is the one the app showed before,
// and no raw reason or code ever reaches the person.
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/features/admin/data/datasources/storage_upload_intent.dart';
import 'package:delegate_app/features/profile/data/datasources/supervisor_delegate_doc_reupload_remote.dart';
import 'package:delegate_app/features/profile/presentation/utils/supervisor_doc_failure_text.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _en = lookupAppLocalizations(const Locale('en'));
final _ar = lookupAppLocalizations(const Locale('ar'));
final _arabicLetters = RegExp(r'[؀-ۿ]');

SupervisorDocReuploadException _r(String reason) =>
    SupervisorDocReuploadException(reason);

void main() {
  // The Arabic texts the data layer built before TAS-882 (unchanged).
  final arabicBefore = <String, String>{
    'caller_not_staff': 'حسابك مش مسموحله يبدّل مستندات المناديب.',
    'out_of_scope': 'المندوب ده مش في نطاق شركتك، فمش هتقدر تبدّل مستنداته.',
    'delegate_not_found': 'المندوب ده مش موجود، أو اتمسح.',
    'sign_in_required': 'محتاج تسجّل دخول تاني.',
    'missing_fields': 'فيه بيانات ناقصة في الطلب. اقفل الشاشة وجرّب تاني.',
    'invalid_storage_path': 'الصورة اترفعت في مكان غلط. صوّرها وارفعها تاني.',
    'unknown_doc_type': 'نوع المستند ده مش معروف. حدّث التطبيق وجرّب تاني.',
    'caller_not_supervisor': 'حسابك مش مسموحله يبدّل مستندات المناديب.',
    'delegate_not_active':
        'المندوب ده مش شغال دلوقتي (مستني مراجعة أو موقوف)، فمش هتقدر تبدّل مستنداته.',
    'self': 'مش هتقدر تبدّل مستنداتك من هنا.',
    kDocReplaceServerUpdateFailed:
        'تعذر تحديث المستند على الخادم. حاول مرة أخرى.',
    kDocReplaceReviewUpdateFailed:
        'تعذر تحديث حالة المستند على الخادم. حاول مرة أخرى.',
    kDocReplaceStorageCanceled: 'تم إلغاء رفع المستند.',
    kDocReplaceStorageNetwork: 'الصورة ماترفعتش. اتأكد من النت وجرّب تاني',
    for (final r in [
      kIntentFolderRequired,
      kIntentCompanyRequired,
      kIntentOtherCompany,
      kIntentSignIn,
      kIntentTaskNotAllowed,
      kIntentNoPermission,
      kIntentFailed,
    ])
      r: storageUploadIntentArabicText(r),
  };

  test('every callable reason is covered', () {
    expect(arabicBefore.keys, containsAll(kSupervisorDocCallableReasons));
  });

  for (final MapEntry(key: reason, value: arabic) in arabicBefore.entries) {
    test('$reason: Arabic as before, English without Arabic or the code', () {
      expect(supervisorDocFailureText(_ar, _r(reason)), arabic);
      final en = supervisorDocFailureText(_en, _r(reason));
      expect(en, isNot(matches(_arabicLetters)));
      expect(en, isNot(contains(reason)));
      expect(en, isNotEmpty);
    });
  }

  test('English texts for the main reasons', () {
    expect(
      supervisorDocFailureText(_en, _r('out_of_scope')),
      "This delegate isn't in your company's scope, so you can't replace their documents.",
    );
    expect(
      supervisorDocFailureText(_en, _r(kDocReplaceStorageNetwork)),
      "The photo wasn't uploaded. Check your internet and try again",
    );
    expect(
      supervisorDocFailureText(_en, _r(kIntentOtherCompany)),
      "You can't upload documents to a folder that belongs to another company.",
    );
  });

  test('a problem number is shown in the app language', () {
    final e = SupervisorDocReuploadException(
      kDocReplaceUnexpected,
      problemCode: 'K7Q2',
    );
    expect(supervisorDocFailureText(_en, e), contains('K7Q2'));
    expect(
      supervisorDocFailureText(_en, e),
      startsWith('Something went wrong'),
    );
    expect(
      supervisorDocFailureText(_ar, e),
      'حصلت مشكلة. جرّب تاني، ولو فضلت كلّم الدعم وقولّه الرقم K7Q2',
    );
  });

  test('server Arabic sentence: as is in Arabic, general text in English', () {
    SupervisorDocReuploadException s(String code) =>
        supervisorDocCallableFailure(
          FirebaseFunctionsException(code: code, message: 'سبب الرفض مطلوب'),
        );
    expect(
      supervisorDocFailureText(_ar, s('invalid-argument')),
      'سبب الرفض مطلوب',
    );
    expect(
      supervisorDocFailureText(_en, s('invalid-argument')),
      _en.docReplaceErrInvalidInput,
    );
    expect(
      supervisorDocFailureText(_en, s('permission-denied')),
      _en.docReplaceErrServerDenied,
    );
    expect(
      supervisorDocFailureText(_en, s('not-found')),
      _en.docReplaceErrNotFound,
    );
    expect(
      supervisorDocFailureText(_en, s('unauthenticated')),
      _en.docReplaceErrSignInAgain,
    );
    // Two staff reviewing the same document: an ordinary outcome.
    expect(
      supervisorDocFailureText(_en, s('failed-precondition')),
      _en.docReplaceErrStateChanged,
    );
    final other = supervisorDocFailureText(_en, s('internal'));
    expect(other, startsWith('Something went wrong'));
    expect(other, isNot(matches(_arabicLetters)));
  });

  test('raw Storage / Functions / other errors are covered', () {
    final storage = FirebaseException(
      plugin: 'firebase_storage',
      code: 'unavailable',
    );
    expect(
      supervisorDocFailureText(_en, storage),
      _en.docReplaceErrUploadNetwork,
    );
    final unauthorized = supervisorDocFailureText(
      _en,
      FirebaseException(plugin: 'firebase_storage', code: 'unauthorized'),
    );
    expect(unauthorized, startsWith('Something went wrong'));
    expect(unauthorized, isNot(contains('unauthorized')));
    expect(
      supervisorDocFailureText(
        _en,
        FirebaseFunctionsException(code: 'permission-denied', message: 'self'),
      ),
      _en.docReplaceErrSelf,
    );
    final internal = supervisorDocFailureText(
      _en,
      FirebaseFunctionsException(code: 'internal', message: 'Internal error'),
    );
    expect(internal, isNot(contains('Internal')));
    expect(internal, startsWith('Something went wrong'));
    final boom = supervisorDocFailureText(_ar, Exception('boom'));
    expect(boom, startsWith('حصلت مشكلة'));
    expect(boom, isNot(contains('boom')));
  });

  test('a reason this version does not know gets a number, not the reason', () {
    final text = supervisorDocFailureText(_en, _r('brand_new_reason'));
    expect(text, startsWith('Something went wrong'));
    expect(text, isNot(contains('brand_new_reason')));
  });

  // The profile screen shows the helper's text in a snackbar with the
  // context's AppLocalizations (profile_screen.dart, both catch blocks).
  for (final (locale, expected) in [
    (
      const Locale('en'),
      "This delegate isn't in your company's scope, so you can't replace their documents.",
    ),
    (
      const Locale('ar'),
      'المندوب ده مش في نطاق شركتك، فمش هتقدر تبدّل مستنداته.',
    ),
  ]) {
    testWidgets('snackbar for out_of_scope in ${locale.languageCode}', (
      t,
    ) async {
      await t.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () {
                  try {
                    throw supervisorDocCallableFailure(
                      FirebaseFunctionsException(
                        code: 'permission-denied',
                        message: 'out_of_scope',
                      ),
                    );
                  } catch (e, st) {
                    showTashilSnackBar(
                      context,
                      supervisorDocFailureText(
                        AppLocalizations.of(context)!,
                        e,
                        st,
                      ),
                    );
                  }
                },
                child: const Text('go'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('go'));
      await t.pump();
      expect(find.text(expected), findsOneWidget);
    });
  }

  // TAS-902: privilegedReuploadDelegateDocument sends details.reason next to
  // its Arabic sentence; a known reason is the app's text in both languages.
  group('TAS-902 details.reason', () {
    SupervisorDocReuploadException callable(
      String code,
      String message, [
      Object? details,
    ]) => supervisorDocCallableFailure(
      FirebaseFunctionsException(
        code: code,
        message: message,
        details: details,
      ),
    );

    // reason -> (functions code, server sentence, ARB getter).
    final rows = <String, (String, String, String Function(AppLocalizations))>{
      'caller_not_found': (
        'permission-denied',
        'تعذر التحقق من صلاحيات المستخدم.',
        (l) => l.docReplaceErrNotAllowed,
      ),
      'object_not_found': (
        'failed-precondition',
        'الملف غير موجود في التخزين. أعد الرفع ثم حاول مرة أخرى.',
        (l) => l.docReplaceErrFileMissing,
      ),
      // TAS-913: Storage could not be checked -> "try again", no number.
      'storage_check_failed': (
        'unavailable',
        'تعذر التحقق من ملف المستند. حاول مرة أخرى.',
        (l) => l.docReplaceErrStorageCheckFailed,
      ),
      'sign_in_required': (
        'unauthenticated',
        'يجب تسجيل الدخول أولاً.',
        (l) => l.docReplaceErrSignInAgain,
      ),
      'missing_fields': (
        'invalid-argument',
        'بيانات الطلب غير مكتملة.',
        (l) => l.docReplaceErrMissingFields,
      ),
      'unknown_doc_type': (
        'invalid-argument',
        'نوع المستند غير مدعوم.',
        (l) => l.docReplaceErrUnknownDocType,
      ),
      'delegate_not_found': (
        'not-found',
        'لم يتم العثور على المندوب.',
        (l) => l.docReplaceErrDelegateNotFound,
      ),
      'caller_not_privileged_staff': (
        'permission-denied',
        'ليس لديك صلاحية استبدال مستندات المناديب.',
        (l) => l.docReplaceErrNotAllowed,
      ),
      'self': (
        'permission-denied',
        'لا يمكن تعديل مستندات هذا المندوب.',
        (l) => l.docReplaceErrSelf,
      ),
      'out_of_scope': (
        'permission-denied',
        'المندوب خارج نطاق الشركة أو المؤسسة المحددة.',
        (l) => l.docReplaceErrOutOfScope,
      ),
      'delegate_not_editable': (
        'permission-denied',
        'لا يمكن تعديل مستندات هذا المندوب.',
        (l) => l.docReplaceErrDelegateNotEditable,
      ),
      'rejection_reason_required': (
        'invalid-argument',
        'سبب الرفض مطلوب.',
        (l) => l.docReplaceErrRejectionReasonRequired,
      ),
      'doc_not_found': (
        'not-found',
        'لم يتم العثور على المستند.',
        (l) => l.docReplaceErrDocNotFound,
      ),
      'already_approved': (
        'failed-precondition',
        'هذا المستند معتمد مسبقاً.',
        (l) => l.docReplaceErrAlreadyApproved,
      ),
      'not_pending': (
        'failed-precondition',
        'لا يمكن مراجعة هذا المستند في حالته الحالية.',
        (l) => l.docReplaceErrStateChanged,
      ),
      'missing_url': (
        'invalid-argument',
        'تعذر التحقق من ملف المستند.',
        (l) => l.docReplaceErrInvalidLink,
      ),
      'invalid_image_url': (
        'invalid-argument',
        'رابط المستند غير صالح أو غير مسموح.',
        (l) => l.docReplaceErrInvalidLink,
      ),
      'invalid_storage_url': (
        'invalid-argument',
        'رابط المستند غير صالح أو غير مسموح.',
        (l) => l.docReplaceErrInvalidLink,
      ),
      'wrong_bucket': (
        'invalid-argument',
        'رابط المستند من خارج تخزين التطبيق.',
        (l) => l.docReplaceErrOtherBucket,
      ),
      'path_traversal': (
        'invalid-argument',
        'مسار الملف لا يخص هذا المندوب.',
        (l) => l.docReplaceErrInvalidPath,
      ),
      'wrong_delegate_folder': (
        'invalid-argument',
        'مسار الملف لا يخص هذا المندوب.',
        (l) => l.docReplaceErrInvalidPath,
      ),
      'invalid_storage_path': (
        'invalid-argument',
        'مسار الملف لا يخص هذا المندوب.',
        (l) => l.docReplaceErrInvalidPath,
      ),
      'url_path_mismatch': (
        'invalid-argument',
        'مسار الملف لا يخص هذا المندوب.',
        (l) => l.docReplaceErrInvalidPath,
      ),
    };

    test('every privileged reason has a row', () {
      expect(rows.keys, containsAll(kPrivilegedDocCallableReasons));
    });

    for (final MapEntry(key: reason, value: (code, sentence, text))
        in rows.entries) {
      test('$reason: the app text in English and Arabic', () {
        final f = callable(code, sentence, {'reason': reason});
        expect(f.reason, reason);
        expect(f.functionsCode, code);
        expect(supervisorDocFailureText(_en, f), text(_en));
        expect(supervisorDocFailureText(_ar, f), text(_ar));
        expect(
          supervisorDocFailureText(_en, f),
          isNot(matches(_arabicLetters)),
        );
        expect(supervisorDocFailureText(_en, f), isNot(contains(reason)));
      });
    }

    test('a missing file is not "already reviewed" (failed-precondition)', () {
      final f = callable(
        'failed-precondition',
        'الملف غير موجود في التخزين. أعد الرفع ثم حاول مرة أخرى.',
        {'reason': 'object_not_found'},
      );
      expect(
        supervisorDocFailureText(_en, f),
        isNot(_en.docReplaceErrStateChanged),
      );
      expect(
        supervisorDocFailureText(_ar, f),
        isNot(_ar.docReplaceErrStateChanged),
      );
      expect(supervisorDocFailureText(_en, f), _en.docReplaceErrFileMissing);
    });

    test('an unknown details.reason falls back to the code, not a number', () {
      final f = callable('failed-precondition', 'سبب جديد من السيرفر.', {
        'reason': 'brand_new_reason',
      });
      expect(f.reason, kDocReplaceServerText);
      expect(supervisorDocFailureText(_en, f), _en.docReplaceErrStateChanged);
      expect(supervisorDocFailureText(_ar, f), 'سبب جديد من السيرفر.');
    });

    test('no details (older server): same path as before', () {
      final f = callable('not-found', 'لم يتم العثور على المستند.');
      expect(f.reason, kDocReplaceServerText);
      expect(supervisorDocFailureText(_en, f), _en.docReplaceErrNotFound);
      expect(supervisorDocFailureText(_ar, f), 'لم يتم العثور على المستند.');
    });

    test('malformed details are ignored', () {
      for (final details in <Object?>[
        'object_not_found',
        {'reason': 7},
        ['x'],
      ]) {
        final f = callable(
          'invalid-argument',
          'بيانات الطلب غير مكتملة.',
          details,
        );
        expect(f.reason, kDocReplaceServerText, reason: '$details');
      }
    });

    test('the supervisor callable (reason as the message) is unchanged', () {
      final f = callable('permission-denied', 'out_of_scope');
      expect(f.reason, 'out_of_scope');
    });
  });
}
