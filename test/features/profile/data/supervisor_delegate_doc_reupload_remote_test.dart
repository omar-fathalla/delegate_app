import 'package:firebase_core/firebase_core.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/features/profile/data/datasources/supervisor_delegate_doc_reupload_remote.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _FakeFunctions extends Mock implements FirebaseFunctions {}

class _FakeCallable extends Mock implements HttpsCallable {}

class _FakeResult extends Fake implements HttpsCallableResult<dynamic> {
  _FakeResult(this.data);
  @override
  final dynamic data;
}

void main() {
  setUpAll(() {
    registerFallbackValue(<String, dynamic>{});
    registerFallbackValue(File.fromRawPath(Uint8List.fromList([0, 1, 2, 3])));
  });

  test('delegateDocumentStoragePath matches profile_screen layout', () {
    expect(
      delegateDocumentStoragePath(
        delegateUid: 'd1',
        docType: 'nationalIdFront',
        timestampMs: 171000,
      ),
      'delegate_documents/d1/nationalIdFront_171000.jpg',
    );
  });

  test('replaceWithFile calls intent, upload, then supervisor callable', () async {
    final functions = _FakeFunctions();
    final intentCallable = _FakeCallable();
    final reuploadCallable = _FakeCallable();
    when(
      () => functions.httpsCallable('ensureStorageUploadIntent'),
    ).thenReturn(intentCallable);
    when(
      () => functions.httpsCallable('supervisorReuploadDelegateDocument'),
    ).thenReturn(reuploadCallable);

    Map? intentPayload;
    Map? reuploadPayload;
    when(() => intentCallable.call(any())).thenAnswer((inv) async {
      intentPayload = inv.positionalArguments.first as Map;
      return _FakeResult({'ok': true});
    });
    when(() => reuploadCallable.call(any())).thenAnswer((inv) async {
      reuploadPayload = inv.positionalArguments.first as Map;
      return _FakeResult({'status': 'pending'});
    });

    final file = File.fromRawPath(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]));
    var uploadPath = '';
    await SupervisorDelegateDocReuploadRemote(functions: functions).replaceWithFile(
      uid: 'd1',
      organizationUID: 'o1',
      companyUID: 'c1',
      docType: 'personalPhoto',
      file: file,
      ensureIntent: ({required folderId, required companyUID, functions}) async {
        expect(folderId, 'd1');
        expect(companyUID, 'c1');
        return null;
      },
      uploadFile: (path, f) async {
        uploadPath = path;
        expect(f.path, file.path);
        return 'https://cdn.example/new.jpg';
      },
    );

    expect(intentPayload, isNull);
    expect(uploadPath, startsWith('delegate_documents/d1/personalPhoto_'));
    expect(reuploadPayload!['uid'], 'd1');
    expect(reuploadPayload!['organizationUID'], 'o1');
    expect(reuploadPayload!['companyUID'], 'c1');
    expect(reuploadPayload!['docType'], 'personalPhoto');
    expect(reuploadPayload!['newUrl'], 'https://cdn.example/new.jpg');
    verify(() => reuploadCallable.call(any())).called(1);
  });

  test('replaceWithFile surfaces intent errors before upload', () async {
    final functions = _FakeFunctions();
    final reuploadCallable = _FakeCallable();
    when(
      () => functions.httpsCallable('supervisorReuploadDelegateDocument'),
    ).thenReturn(reuploadCallable);

    var uploadCalled = false;
    expect(
      () => SupervisorDelegateDocReuploadRemote(functions: functions).replaceWithFile(
        uid: 'd1',
        organizationUID: 'o1',
        companyUID: 'c1',
        docType: 'personalPhoto',
        file: File.fromRawPath(Uint8List.fromList([1])),
        ensureIntent: ({required folderId, required companyUID, functions}) async {
          return 'لا يمكن رفع المستندات لمجلد يخص شركة أخرى.';
        },
        uploadFile: (path, f) async {
          uploadCalled = true;
          return 'https://cdn.example/x.jpg';
        },
      ),
      throwsA(
        isA<SupervisorDocReuploadException>().having(
          (e) => e.message,
          'message',
          contains('شركة أخرى'),
        ),
      ),
    );
    expect(uploadCalled, isFalse);
    verifyNever(() => reuploadCallable.call(any()));
  });

  test('reviewDocument calls privilegedReuploadDelegateDocument with approve', () async {
    final functions = _FakeFunctions();
    final privilegedCallable = _FakeCallable();
    when(
      () => functions.httpsCallable('privilegedReuploadDelegateDocument'),
    ).thenReturn(privilegedCallable);

    Map? payload;
    when(() => privilegedCallable.call(any())).thenAnswer((inv) async {
      payload = inv.positionalArguments.first as Map;
      return _FakeResult({'documentStatus': 'approved'});
    });

    await PrivilegedDelegateDocReuploadRemote(functions: functions).reviewDocument(
      uid: 'd1',
      organizationUID: 'o1',
      companyUID: 'c1',
      docType: 'personalPhoto',
      approve: true,
    );

    expect(payload!['approve'], true);
    expect(payload!.containsKey('newUrl'), false);
    verify(() => privilegedCallable.call(any())).called(1);
  });

  test('privileged replaceWithFile calls privilegedReuploadDelegateDocument', () async {
    final functions = _FakeFunctions();
    final privilegedCallable = _FakeCallable();
    when(
      () => functions.httpsCallable('privilegedReuploadDelegateDocument'),
    ).thenReturn(privilegedCallable);

    Map? payload;
    when(() => privilegedCallable.call(any())).thenAnswer((inv) async {
      payload = inv.positionalArguments.first as Map;
      return _FakeResult({'documentStatus': 'approved'});
    });

    final file = File.fromRawPath(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]));
    await PrivilegedDelegateDocReuploadRemote(functions: functions).replaceWithFile(
      uid: 'd1',
      organizationUID: 'o1',
      companyUID: 'c1',
      docType: 'nationalIdFront',
      file: file,
      ensureIntent: ({required folderId, required companyUID, functions}) async => null,
      uploadFile: (path, f) async => 'https://cdn.example/id.jpg',
    );

    expect(payload!['uid'], 'd1');
    expect(payload!['docType'], 'nationalIdFront');
    expect(payload!['newUrl'], 'https://cdn.example/id.jpg');
    verify(() => privilegedCallable.call(any())).called(1);
  });

  group('callerOwnsDocumentFolder (TAS-72)', () {
    test('true only when the signed-in uid is the folder id', () {
      expect(callerOwnsDocumentFolder('del_1', callerUid: 'del_1'), isTrue);
      expect(callerOwnsDocumentFolder(' del_1 ', callerUid: 'del_1'), isTrue);
      expect(callerOwnsDocumentFolder('del_1', callerUid: 'sup_9'), isFalse);
      expect(callerOwnsDocumentFolder('del_1', callerUid: ''), isFalse);
    });

    test('a delegate uploading to its own folder skips the staff-only intent', () async {
      var intentCalls = 0;
      // Storage is not reachable in unit tests; the point is that the
      // staff-only intent (which answers caller_not_staff) is never called.
      await expectLater(
        uploadDelegateDocumentFile(
          folderId: 'del_1',
          companyUID: 'comp_1',
          storagePath: 'delegate_documents/del_1/x.jpg',
          file: File('missing.jpg'),
          callerUid: 'del_1',
          ensureIntent: ({required folderId, required companyUID, functions}) async {
            intentCalls++;
            return 'caller_not_staff';
          },
        ),
        throwsA(anything),
      );
      expect(intentCalls, 0);
    });

    test('a supervisor uploading for a delegate still asks for the intent', () async {
      var intentCalls = 0;
      await expectLater(
        uploadDelegateDocumentFile(
          folderId: 'del_1',
          companyUID: 'comp_1',
          storagePath: 'delegate_documents/del_1/x.jpg',
          file: File('missing.jpg'),
          callerUid: 'sup_9',
          ensureIntent: ({required folderId, required companyUID, functions}) async {
            intentCalls++;
            return 'تعذر تجهيز المجلد';
          },
        ),
        throwsA(isA<SupervisorDocReuploadException>()),
      );
      expect(intentCalls, 1);
    });
  });

  group('chooseDelegateDocumentFolder (TAS-72 a)', () {
    test('own profile keeps its folder', () {
      expect(
        chooseDelegateDocumentFolder(
          profileUid: 'dlg_1', callerUid: 'dlg_1', callerRole: 'delegate',
          callerDelegateIds: const ['dlg_1', 'dlg_2'],
        ),
        'dlg_1',
      );
    });

    test('a delegate editing its secondary profile uploads to its own folder', () {
      expect(
        chooseDelegateDocumentFolder(
          profileUid: 'dlg_2', callerUid: 'dlg_1', callerRole: 'delegate',
          callerDelegateIds: const ['dlg_1', 'dlg_2'],
        ),
        'dlg_1',
      );
    });

    test('a profile that is not in the token stays on the profile folder', () {
      expect(
        chooseDelegateDocumentFolder(
          profileUid: 'dlg_9', callerUid: 'dlg_1', callerRole: 'delegate',
          callerDelegateIds: const ['dlg_1', 'dlg_2'],
        ),
        'dlg_9',
      );
    });

    test('staff uploading for a delegate keep the profile folder', () {
      expect(
        chooseDelegateDocumentFolder(
          profileUid: 'dlg_2', callerUid: 'sup_1', callerRole: 'supervisor',
          callerDelegateIds: const ['dlg_2'],
        ),
        'dlg_2',
      );
    });

    test('no signed-in user keeps the profile folder', () {
      expect(
        chooseDelegateDocumentFolder(
          profileUid: 'dlg_2', callerUid: '', callerRole: '',
          callerDelegateIds: const [],
        ),
        'dlg_2',
      );
    });
  });

  test('supervisorDocReplaceErrorMessage maps storage unauthorized', () {
    expect(
      supervisorDocReplaceErrorMessage(
        SupervisorDocReuploadException('تعذر تجهيز المجلد'),
      ),
      'تعذر تجهيز المجلد',
    );
  });

  // TAS-451 review: no raw or English error reaches the screen.
  group('error messages', () {
    test('network storage codes say «check the internet»', () {
      for (final code in ['retry-limit-exceeded', 'unavailable']) {
        expect(
          storageUploadErrorMessage(FirebaseException(plugin: 'firebase_storage', code: code)),
          contains('اتأكد من النت'),
          reason: code,
        );
      }
    });
    test('other storage codes get a problem number, never the code', () {
      for (final code in ['unauthorized', 'quota-exceeded', 'object-not-found', 'unknown']) {
        final text = storageUploadErrorMessage(
          FirebaseException(plugin: 'firebase_storage', code: code),
        );
        expect(text, contains('حصلت مشكلة'), reason: code);
        expect(text, isNot(contains(code)), reason: code);
      }
    });
    test('server English text is not shown; server Arabic text is', () {
      final en = supervisorDocReplaceErrorMessage(
        FirebaseFunctionsException(code: 'internal', message: 'Internal error'),
      );
      expect(en, isNot(contains('Internal')));
      expect(en, contains('حصلت مشكلة'));
      expect(
        supervisorDocReplaceErrorMessage(
          FirebaseFunctionsException(code: 'failed-precondition', message: 'المستند اتراجع خلاص'),
        ),
        'المستند اتراجع خلاص',
      );
      final plain = supervisorDocReplaceErrorMessage(Exception('boom'));
      expect(plain, isNot(contains('boom')));
    });
  });

  // TAS-451 review (Grok 1 / Codex 3): the callables' reason codes.
  test('callable reason codes become Arabic, English text gets a number', () {
    String m(String? msg) => supervisorDocCallableMessage(
      FirebaseFunctionsException(code: 'permission-denied', message: msg ?? ''),
    );
    expect(m('out_of_scope'), contains('نطاق شركتك'));
    expect(m('caller_not_staff'), isNot(contains('caller_not_staff')));
    expect(m('delegate_not_found'), contains('مش موجود'));
    // TAS-451 review: decideSupervisorDocReupload reasons.
    expect(m('delegate_not_active'), contains('مش شغال'));
    expect(m('caller_not_supervisor'), isNot(contains('caller')));
    expect(m('self'), contains('مستنداتك'));
    expect(m('المستند اتراجع خلاص'), 'المستند اتراجع خلاص');
    final en = m('Something exploded');
    expect(en, contains('حصلت مشكلة'));
    expect(en, isNot(contains('Something')));
    expect(m(null), contains('حصلت مشكلة'));
  });
}
