// TAS-882: ensureStorageUploadIntentReason answers reason codes for the
// document replace path, and ensureStorageUploadIntent keeps returning the
// same Arabic texts for its other callers (profile edit, subscription
// requests, task images).
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/features/admin/data/datasources/storage_upload_intent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _FakeFunctions extends Mock implements FirebaseFunctions {}

class _FakeCallable extends Mock implements HttpsCallable {}

_FakeFunctions _throwing(Object error) {
  final functions = _FakeFunctions();
  final callable = _FakeCallable();
  when(
    () => functions.httpsCallable('ensureStorageUploadIntent'),
  ).thenReturn(callable);
  when(() => callable.call(any())).thenThrow(error);
  return functions;
}

FirebaseFunctionsException _fx(
  String code, {
  String? reason,
  String? message,
}) => FirebaseFunctionsException(
  code: code,
  message: message ?? '',
  details: reason == null ? null : {'reason': reason},
);

void main() {
  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  // Same table as before TAS-882: what the old callers show.
  final cases = <(String, Object?, String, String)>[
    ('empty folder', null, kIntentFolderRequired, 'تعذر تحديد مجلد المستندات.'),
    (
      'empty company',
      null,
      kIntentCompanyRequired,
      'اختر الشركة أولاً ثم أعد المحاولة.',
    ),
    (
      'folder_other_company',
      _fx('permission-denied', reason: 'folder_other_company'),
      kIntentOtherCompany,
      'لا يمكن رفع المستندات لمجلد يخص شركة أخرى.',
    ),
    (
      'company_mismatch',
      _fx('permission-denied', reason: 'company_mismatch'),
      kIntentOtherCompany,
      'لا يمكن رفع المستندات لمجلد يخص شركة أخرى.',
    ),
    (
      'sign_in_required',
      _fx('unauthenticated', reason: 'sign_in_required'),
      kIntentSignIn,
      'يجب تسجيل الدخول أولاً.',
    ),
    (
      'task_not_found',
      _fx('not-found', reason: 'task_not_found'),
      kIntentTaskNotAllowed,
      'لا يمكن إرفاق إثبات لهذه المهمة.',
    ),
    (
      'caller_not_staff',
      _fx('permission-denied', reason: 'caller_not_staff'),
      kIntentNoPermission,
      'ليس لديك صلاحية رفع مستندات لهذا المجلد.',
    ),
    (
      'company_required (message)',
      _fx('invalid-argument', message: 'company_required'),
      kIntentCompanyRequired,
      'اختر الشركة أولاً ثم أعد المحاولة.',
    ),
    (
      'folder_id_required',
      _fx('invalid-argument', reason: 'folder_id_required'),
      kIntentFolderRequired,
      'تعذر تحديد مجلد المستندات.',
    ),
    (
      'bare permission-denied',
      _fx('permission-denied', reason: 'something_new'),
      kIntentNoPermission,
      'ليس لديك صلاحية رفع مستندات لهذا المجلد.',
    ),
    (
      'other functions error',
      _fx('internal', reason: 'boom'),
      kIntentFailed,
      'تعذر تجهيز مجلد المستندات. أعد المحاولة.',
    ),
    (
      'non-functions error',
      StateError('offline'),
      kIntentFailed,
      'تعذر تجهيز مجلد المستندات. أعد المحاولة.',
    ),
  ];

  for (final (name, error, reason, arabic) in cases) {
    test('$name: reason $reason, old callers keep the Arabic text', () async {
      final folder = name == 'empty folder' ? '' : 'del_1';
      final company = name == 'empty company' ? ' ' : 'c1';
      final functions = error == null ? _FakeFunctions() : _throwing(error);
      expect(
        await ensureStorageUploadIntentReason(
          folderId: folder,
          companyUID: company,
          functions: functions,
        ),
        reason,
      );
      expect(
        await ensureStorageUploadIntent(
          folderId: folder,
          companyUID: company,
          functions: functions,
        ),
        arabic,
      );
    });
  }

  test('success is null for both', () async {
    final functions = _FakeFunctions();
    final callable = _FakeCallable();
    when(
      () => functions.httpsCallable('ensureStorageUploadIntent'),
    ).thenReturn(callable);
    when(() => callable.call(any())).thenAnswer((_) async => _Result());
    expect(
      await ensureStorageUploadIntentReason(
        folderId: 'del_1',
        companyUID: 'c1',
        functions: functions,
      ),
      isNull,
    );
    expect(
      await ensureStorageUploadIntent(
        folderId: 'del_1',
        companyUID: 'c1',
        functions: functions,
      ),
      isNull,
    );
  });
}

class _Result extends Fake implements HttpsCallableResult<dynamic> {
  @override
  dynamic get data => {'ok': true};
}
