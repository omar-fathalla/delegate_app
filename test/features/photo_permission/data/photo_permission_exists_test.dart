// TAS-856 (PR 2): a second request while the company already has an active
// or pending photo permission is refused with a typed failure (a code, not
// Arabic text) all the way to the bloc, so each screen can show its own
// translated line.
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
  late PhotoPermissionRemoteDataSourceImpl remote;

  setUp(() async {
    db = FakeFirebaseFirestore();
    remote = PhotoPermissionRemoteDataSourceImpl(
      firestore: db,
      storage: _MockStorage(),
    );
  });

  Future<void> seed(String status) => db
      .doc(
        'organizations/seed-fake-t3/companies/seed-fake-serco/photo_permissions/p1',
      )
      .set({
        'organizationUID': 'seed-fake-t3',
        'companyUID': 'seed-fake-serco',
        'companyName': 'Serco',
        'status': status,
        'startDate': DateTime.now().toIso8601String(),
        'endDate': DateTime.now()
            .add(const Duration(days: 20))
            .toIso8601String(),
      });

  Future<void> request() => remote.requestPermission(
    organizationUID: 'seed-fake-t3',
    companyUID: 'seed-fake-serco',
    companyName: 'Serco',
    branchIds: const ['z1'],
    branchNames: const ['T3 Arrivals Hall'],
    startDate: DateTime.now(),
    endDate: DateTime.now().add(const Duration(days: 30)),
    requestedBy: 'seed-fake-tas758-sup',
  );

  for (final status in ['pending', 'approved']) {
    test('an existing $status permission throws the typed failure', () async {
      await seed(status);
      await expectLater(
        request(),
        throwsA(isA<PhotoPermissionExistsFailure>()),
      );
    });
  }

  test(
    'the repository passes it on as is (not a generic Arabic error)',
    () async {
      await seed('pending');
      final repo = PhotoPermissionRepositoryImpl(remoteDataSource: remote);
      final result = await repo.requestPermission(
        organizationUID: 'seed-fake-t3',
        companyUID: 'seed-fake-serco',
        companyName: 'Serco',
        branchIds: const ['z1'],
        branchNames: const ['T3 Arrivals Hall'],
        startDate: DateTime.now(),
        endDate: DateTime.now().add(const Duration(days: 30)),
        requestedBy: 'seed-fake-tas758-sup',
      );
      final failure = result.fold<Failure?>((f) => f, (_) => null);
      expect(failure, isA<PhotoPermissionExistsFailure>());
      expect(failure!.message, kPhotoPermissionExistsCode);
      expect(failure.message, isNot(matches(RegExp('[؀-ۿ]'))));
    },
  );
}
