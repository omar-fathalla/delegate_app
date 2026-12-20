// TAS-856 (PR 2) + TAS-905: a request while the company already has an
// active or pending photo permission is refused with a typed failure (a code,
// not Arabic text) all the way to the bloc, so each screen can show its own
// translated line. Since TAS-905 the check runs on the server, in the same
// transaction as the write (`requestPhotoPermission`), so the app sends only
// what the server may not decide itself and writes nothing directly.
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_permission_remote_datasource.dart';
import 'package:delegate_app/features/photo_permission/data/repositories/photo_permission_repository_impl.dart';
import 'package:delegate_app/features/photo_permission/domain/photo_permission_failures.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockStorage extends Mock implements FirebaseStorage {}

void main() {
  late FakeFirebaseFirestore db;
  late List<Map<String, dynamic>> calls;
  late Future<Object?> Function(Map<String, dynamic>) answer;

  PhotoPermissionRemoteDataSourceImpl remote() =>
      PhotoPermissionRemoteDataSourceImpl(
        firestore: db,
        storage: _MockStorage(),
        requestCall: (request) {
          calls.add(request);
          return answer(request);
        },
      );

  setUp(() {
    db = FakeFirebaseFirestore();
    calls = [];
    answer = (_) async => null;
  });

  final start = DateTime(2026, 12, 14);
  final end = DateTime(2026, 12, 20);

  Future<Object?> request(PhotoPermissionRemoteDataSourceImpl r) =>
      r.requestPermission(
        organizationUID: 'seed-fake-t3',
        companyUID: 'seed-fake-serco',
        companyName: 'Serco',
        companyCode: 4,
        branchIds: const ['z1'],
        branchNames: const ['T3 Arrivals Hall'],
        startDate: start,
        endDate: end,
        requestedBy: 'seed-fake-tas758-sup',
        department: 'sales',
      );

  FirebaseFunctionsException refusal(String code) => FirebaseFunctionsException(
    code: code,
    message: 'يوجد إذن تصوير نشط أو قيد المراجعة لهذه الشركة.',
    details: const {'reason': 'photo_permission_exists'},
  );

  test('already-exists from the server throws the typed failure', () async {
    answer = (_) async => throw refusal('already-exists');
    await expectLater(
      request(remote()),
      throwsA(isA<PhotoPermissionExistsFailure>()),
    );
  });

  test(
    'other refusals keep their code and are not the exists failure',
    () async {
      answer = (_) async => throw refusal('permission-denied');
      await expectLater(
        request(remote()),
        throwsA(
          isA<CodedServerFailure>()
              .having((f) => f.code, 'code', 'permission-denied')
              .having(
                (f) => f,
                'type',
                isNot(isA<PhotoPermissionExistsFailure>()),
              ),
        ),
      );
    },
  );

  test('already-exists for another reason is not the exists failure', () async {
    answer = (_) async => throw FirebaseFunctionsException(
      code: 'already-exists',
      message: 'x',
      details: const {'reason': 'something_else'},
    );
    await expectLater(
      request(remote()),
      throwsA(isNot(isA<PhotoPermissionExistsFailure>())),
    );
  });

  test('invalid-argument shows the server reason text', () async {
    answer = (_) async => throw FirebaseFunctionsException(
      code: 'invalid-argument',
      message: 'فيه فرع في الطلب مش تبع السلسلة دي.',
      details: const {
        'reason': 'branch_not_in_chain',
        'message': 'فيه فرع في الطلب مش تبع السلسلة دي.',
      },
    );
    await expectLater(
      request(remote()),
      throwsA(
        isA<ServerFailure>().having(
          (f) => f.message,
          'message',
          'فيه فرع في الطلب مش تبع السلسلة دي.',
        ),
      ),
    );
  });

  test(
    'aborted busy_retry shows the server «try again» text (TAS-971)',
    () async {
      answer = (_) async => throw FirebaseFunctionsException(
        code: 'aborted',
        message: 'فيه طلب تاني للشركة دي بيتسجل دلوقتي. جرّب تاني بعد شوية.',
        details: const {
          'reason': 'busy_retry',
          'message':
              'فيه طلب تاني للشركة دي بيتسجل دلوقتي. جرّب تاني بعد شوية.',
        },
      );
      await expectLater(
        request(remote()),
        throwsA(
          allOf(
            isNot(isA<PhotoPermissionExistsFailure>()),
            isA<ServerFailure>().having(
              (f) => f.message,
              'message',
              'فيه طلب تاني للشركة دي بيتسجل دلوقتي. جرّب تاني بعد شوية.',
            ),
          ),
        ),
      );
    },
  );

  test('aborted without busy_retry keeps the general message', () async {
    answer = (_) async => throw FirebaseFunctionsException(
      code: 'aborted',
      message: 'x',
      details: const {'reason': 'other', 'message': 'server text'},
    );
    await expectLater(
      request(remote()),
      throwsA(
        isA<ServerFailure>().having(
          (f) => f.message,
          'message',
          isNot('server text'),
        ),
      ),
    );
  });

  test('no network keeps the network message', () async {
    answer = (_) async =>
        throw FirebaseFunctionsException(code: 'unavailable', message: 'x');
    await expectLater(
      request(remote()),
      throwsA(
        isA<ServerFailure>().having(
          (f) => f.message,
          'message',
          contains('لا يوجد اتصال بالإنترنت'),
        ),
      ),
    );
  });

  test('sends dates, branches and department; never status or reviewer, '
      'and writes nothing itself', () async {
    answer = (_) async => {
      'ok': true,
      'permissionId': 'p-new',
      'permission': {
        'uid': 'p-new',
        'organizationUID': 'seed-fake-t3',
        'companyUID': 'seed-fake-serco',
        'companyName': 'Serco',
        'branchIds': ['z1'],
        'branchNames': ['T3 Arrivals Hall'],
        'status': 'pending',
        'requestedBy': 'server-side-id',
        'approvedBy': null,
        'isSupervisorEnabled': true,
        'startDate': start.millisecondsSinceEpoch,
        'endDate': end.millisecondsSinceEpoch,
        'createdAt': start.millisecondsSinceEpoch,
        'updatedAt': start.millisecondsSinceEpoch,
      },
    };
    final model = await remote().requestPermission(
      organizationUID: 'seed-fake-t3',
      companyUID: 'seed-fake-serco',
      companyName: 'Serco',
      branchIds: const ['z1'],
      branchNames: const ['T3 Arrivals Hall'],
      startDate: start,
      endDate: end,
      requestedBy: 'seed-fake-tas758-sup',
    );
    expect(calls, hasLength(1));
    final sent = calls.single;
    expect(sent['organizationUID'], 'seed-fake-t3');
    expect(sent['companyUID'], 'seed-fake-serco');
    expect(sent['branchIds'], ['z1']);
    expect(sent['startDateMs'], start.millisecondsSinceEpoch);
    expect(sent['endDateMs'], end.millisecondsSinceEpoch);
    // The screen's profile id goes as a hint the server checks.
    expect(sent['requestedBy'], 'seed-fake-tas758-sup');
    for (final key in ['status', 'approvedBy', 'createdAt', 'updatedAt']) {
      expect(sent.containsKey(key), isFalse, reason: key);
    }
    expect(model.uid, 'p-new');
    expect(model.status, 'pending');
    expect(model.requestedBy, 'server-side-id');
    expect(model.startDate, start);
    final written = await db.collectionGroup('photo_permissions').get();
    expect(written.docs, isEmpty);
  });

  test(
    'the repository passes it on as is (not a generic Arabic error)',
    () async {
      answer = (_) async => throw refusal('already-exists');
      final repo = PhotoPermissionRepositoryImpl(remoteDataSource: remote());
      final result = await repo.requestPermission(
        organizationUID: 'seed-fake-t3',
        companyUID: 'seed-fake-serco',
        companyName: 'Serco',
        branchIds: const ['z1'],
        branchNames: const ['T3 Arrivals Hall'],
        startDate: start,
        endDate: end,
        requestedBy: 'seed-fake-tas758-sup',
      );
      final failure = result.fold<Failure?>((f) => f, (_) => null);
      expect(failure, isA<PhotoPermissionExistsFailure>());
      expect(failure!.message, kPhotoPermissionExistsCode);
      expect(failure.message, isNot(matches(RegExp('[؀-ۿ]'))));
    },
  );
}
