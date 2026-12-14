import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/error/firestore_error_handler.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_remote_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

// TAS-895 review (Grok, note 3): the branch read before check-in turns
// "server not reached" Firestore codes and timeouts into
// BranchUnreachableFailure (saved offline by checkIn); any other code, such
// as permission-denied, stays a refusing failure.

class _MockFirestore extends Mock implements FirebaseFirestore {}

class _MockCollection extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

class _MockDoc extends Mock
    implements DocumentReference<Map<String, dynamic>> {}

void main() {
  late _MockFirestore firestore;
  late _MockDoc doc;
  late AttendanceRemoteDataSourceImpl dataSource;
  late bool Function() previousHasAuthUser;

  setUpAll(() => registerFallbackValue(const GetOptions()));

  setUp(() {
    previousHasAuthUser = firestoreHasAuthUser;
    firestoreHasAuthUser = () => true;
    firestore = _MockFirestore();
    final branches = _MockCollection();
    doc = _MockDoc();
    when(() => firestore.collection('branches')).thenReturn(branches);
    when(() => branches.doc('b1')).thenReturn(doc);
    dataSource = AttendanceRemoteDataSourceImpl(firestore: firestore);
  });

  tearDown(() => firestoreHasAuthUser = previousHasAuthUser);

  void readThrows(Object error) {
    when(() => doc.get(any())).thenAnswer((_) => Future.error(error));
  }

  Future<Object?> resolve() => dataSource.resolveBranch(branchId: 'b1');

  for (final code in kFirestoreUnreachableCodes) {
    test(
      '$code -> BranchUnreachableFailure with the network message',
      () async {
        readThrows(FirebaseException(plugin: 'cloud_firestore', code: code));
        await expectLater(
          resolve(),
          throwsA(
            isA<BranchUnreachableFailure>().having(
              (f) => f.message,
              'message',
              firestoreUnreachableMessage(code),
            ),
          ),
        );
      },
    );
  }

  test('timeout -> BranchUnreachableFailure', () async {
    readThrows(TimeoutException('slow network'));
    await expectLater(resolve(), throwsA(isA<BranchUnreachableFailure>()));
  });

  test('permission-denied stays a refusing CodedServerFailure', () async {
    readThrows(
      FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
    );
    await expectLater(
      resolve(),
      throwsA(
        isA<CodedServerFailure>()
            .having((f) => f.code, 'code', 'permission-denied')
            .having(
              (f) => f,
              'not unreachable',
              isNot(isA<BranchUnreachableFailure>()),
            ),
      ),
    );
  });

  test('not-found code stays a refusing failure', () async {
    readThrows(FirebaseException(plugin: 'cloud_firestore', code: 'not-found'));
    await expectLater(
      resolve(),
      throwsA(
        allOf(isA<ServerFailure>(), isNot(isA<BranchUnreachableFailure>())),
      ),
    );
  });
}
