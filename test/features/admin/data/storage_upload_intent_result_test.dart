// TAS-903: ensureStorageUploadIntentResult tells network failures (no
// problem number, nothing sent to Crashlytics) from unknown ones (sent once
// under `storageIntent:<where>`, with the number in the result), and the
// profile edit / subscription repositories return the reason, not Arabic.
import 'dart:async';
import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/constants/cloud_functions.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/data/datasources/storage_upload_intent.dart';
import 'package:delegate_app/features/admin/data/repositories/delegate_profile_edit_repository.dart';
import 'package:delegate_app/features/admin/data/repositories/delegate_subscription_repository_impl.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/profile/data/datasources/supervisor_delegate_doc_reupload_remote.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mocktail/mocktail.dart';

class _FakeFunctions extends Mock implements FirebaseFunctions {}

class _FakeCallable extends Mock implements HttpsCallable {}

class _FakeStorage extends Mock implements FirebaseStorage {}

class _Result extends Fake implements HttpsCallableResult<dynamic> {
  @override
  dynamic get data => <String, dynamic>{};
}

_FakeFunctions _intentThrows(Object error) {
  final functions = _FakeFunctions();
  final intent = _FakeCallable();
  final dup = _FakeCallable();
  when(
    () => functions.httpsCallable('ensureStorageUploadIntent'),
  ).thenReturn(intent);
  when(
    () => functions.httpsCallable(CloudCallableNames.checkDelegateDuplicate),
  ).thenReturn(dup);
  when(() => intent.call(any())).thenThrow(error);
  when(() => dup.call(any())).thenAnswer((_) async => _Result());
  return functions;
}

final _otherCompany = FirebaseFunctionsException(
  code: 'permission-denied',
  message: '',
  details: {'reason': 'folder_other_company'},
);

void main() {
  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  group('ensureStorageUploadIntentResult', () {
    Future<(StorageIntentResult, List<String>)> run(Object error) async {
      final reported = <String>[];
      final r = await ensureStorageUploadIntentResult(
        folderId: 'seed-fake-tas903-del',
        companyUID: 'seed-fake-tas903-co',
        functions: _intentThrows(error),
        where: 'profileEdit',
        report: (e, st, where) {
          reported.add(where);
          return 'ABC234';
        },
      );
      return (r, reported);
    }

    for (final (name, error) in <(String, Object)>[
      ('timeout', TimeoutException('slow')),
      ('socket', const SocketException('no route')),
      (
        'unavailable',
        FirebaseFunctionsException(code: 'unavailable', message: ''),
      ),
      (
        'deadline-exceeded',
        FirebaseFunctionsException(code: 'deadline-exceeded', message: ''),
      ),
      (
        'internal with an offline message',
        FirebaseFunctionsException(
          code: 'internal',
          message: 'The Internet connection appears to be offline.',
        ),
      ),
      (
        'a private SocketException subclass text',
        StateError('_ClientSocketException: Failed host lookup'),
      ),
    ]) {
      test('$name is a network reason with no problem number', () async {
        final (r, reported) = await run(error);
        expect(r.reason, kIntentNetwork);
        expect(r.problemCode, isNull);
        expect(reported, isEmpty);
      });
    }

    test('a known refusal is its reason, not reported', () async {
      final (r, reported) = await run(_otherCompany);
      expect(r.reason, kIntentOtherCompany);
      expect(r.problemCode, isNull);
      expect(reported, isEmpty);
    });

    for (final (name, error) in <(String, Object)>[
      (
        'unknown functions error',
        FirebaseFunctionsException(code: 'internal', message: 'boom'),
      ),
      ('unknown exception', StateError('odd')),
    ]) {
      test('$name is reported once with its caller', () async {
        final (r, reported) = await run(error);
        expect(r.reason, kIntentFailed);
        expect(r.problemCode, 'ABC234');
        expect(reported, ['storageIntent:profileEdit']);
      });
    }

    test('an expired session is «sign in», not «no permission»', () async {
      final (r, reported) = await run(
        FirebaseFunctionsException(
          code: 'unauthenticated',
          message: 'The function must be called while authenticated.',
        ),
      );
      expect(r.reason, kIntentSignIn);
      expect(reported, isEmpty);
    });

    test('the Reason wrapper keeps returning the code only', () async {
      expect(
        await ensureStorageUploadIntentReason(
          folderId: 'f',
          companyUID: 'c',
          functions: _intentThrows(TimeoutException('slow')),
        ),
        kIntentNetwork,
      );
    });
  });

  test('saveProfile returns the intent reason, not only Arabic text', () async {
    final repo = DelegateProfileEditRepository(
      functions: _intentThrows(_otherCompany),
      storage: _FakeStorage(),
    );
    final r = await repo.saveProfile(
      companyUID: 'seed-fake-tas903-co',
      delegateUid: 'seed-fake-tas903-del',
      personalPhoto: XFile('unused.jpg'),
    );
    expect(r.saved, isFalse);
    expect(r.intentReason, kIntentOtherCompany);
    expect(r.problemCode, isNull);
  });

  test('submitSubscriptionRequest returns a StorageIntentFailure', () async {
    final repo = DelegateSubscriptionRepositoryImpl(
      firestore: FakeFirebaseFirestore(),
      storage: _FakeStorage(),
      functions: _intentThrows(_otherCompany),
    );
    final r = await repo.submitSubscriptionRequest(
      supervisorUid: 'seed-fake-tas903-sup',
      supervisorName: 'Fake',
      supervisorPhone: '',
      companyUID: 'seed-fake-tas903-co',
      companyName: 'Fake Co',
      organizationUID: 'seed-fake-tas903-org',
      organizationName: 'Fake Org',
      firstName: 'A',
      secondName: 'B',
      thirdName: 'C',
      phoneNumber: '01000000903',
      nationalId: '29001010100903',
      profileImage: File('unused.jpg'),
      nationalIdFront: File('unused.jpg'),
      nationalIdBack: File('unused.jpg'),
      paymentMethod: SubscriptionPaymentMethod.companyDeduction,
    );
    final failure = r.fold<Failure?>((f) => f, (_) => null);
    expect(failure, isA<StorageIntentFailure>());
    expect((failure! as StorageIntentFailure).reason, kIntentOtherCompany);
    // Still a ServerFailure with the old Arabic text for other callers.
    expect(failure, isA<ServerFailure>());
    expect(failure.message, storageUploadIntentArabicText(kIntentOtherCompany));
    expect(r, isA<Left<Failure, String>>());
  });

  test(
    'document replace keeps the problem number of an unknown failure',
    () async {
      Object? thrown;
      try {
        await uploadDelegateDocumentFile(
          folderId: 'seed-fake-tas903-del',
          companyUID: 'seed-fake-tas903-co',
          storagePath: 'delegate_documents/seed-fake-tas903-del/p.jpg',
          file: File('unused.jpg'),
          functions: _intentThrows(
            FirebaseFunctionsException(code: 'internal', message: 'boom'),
          ),
          storage: _FakeStorage(),
          callerUid: 'someone-else',
        );
      } catch (e) {
        thrown = e;
      }
      expect(thrown, isA<SupervisorDocReuploadException>());
      final e = thrown! as SupervisorDocReuploadException;
      expect(e.reason, kIntentFailed);
      expect(e.problemCode, isNotNull);
    },
  );
}
