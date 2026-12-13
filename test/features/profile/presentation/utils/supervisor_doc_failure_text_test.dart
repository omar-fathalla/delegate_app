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
}
