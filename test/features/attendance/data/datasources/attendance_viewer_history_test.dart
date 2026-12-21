import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/constants.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_remote_data_source.dart';
import 'package:delegate_app/features/attendance/data/attendance_viewer_scope.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

// TAS-689: a staff member viewing a delegate gets the history of their own
// company / chain only (the filter the rules need), and failures reach the
// screen instead of an empty list. The delegate's own history is unchanged.
void main() {
  const del = 'del-1';
  late FakeFirebaseFirestore db;

  Future<void> log(String id, String companyId, String orgId, int day) =>
      db.collection(kAttendanceCollection).doc(id).set({
        'delegateId': del,
        'userId': del,
        'companyId': companyId,
        'organizationId': orgId,
        'type': 'check_in',
        'timestamp': Timestamp.fromDate(DateTime(2026, 12, day, 9)),
        'branchName': 'Fake Branch',
      });

  setUp(() async {
    db = FakeFirebaseFirestore();
    await log('alpha-1', 'co-alpha', 'org-1', 1);
    await log('alpha-2', 'co-alpha', 'org-1', 2);
    await log('beta-1', 'co-beta', 'org-1', 3);
    await log('other-1', 'co-other', 'org-2', 4);
  });

  Future<AttendanceRemoteDataSourceImpl> viewer(
    String uid, {
    Map<String, dynamic>? user,
    Map<String, dynamic> claims = const {},
  }) async {
    if (user != null) await db.collection('users').doc(uid).set(user);
    return AttendanceRemoteDataSourceImpl(
      firestore: db,
      auth: MockFirebaseAuth(
        signedIn: true,
        mockUser: MockUser(uid: uid, customClaim: claims),
      ),
    );
  }

  Future<List<String>> monthIds(AttendanceRemoteDataSourceImpl ds) async =>
      (await ds.getHistoryForMonth(
        del,
        month: DateTime(2026, 12),
      )).map((a) => a.id).toList()..sort();

  Future<List<String>> pageIds(AttendanceRemoteDataSourceImpl ds) async =>
      (await ds.getHistoryPaginated(del, '')).items.map((a) => a.id).toList()
        ..sort();

  test(
    'company supervisor sees only their company (month + history)',
    () async {
      final ds = await viewer(
        'sup',
        user: {
          'role': 'supervisor',
          'companyUID': 'co-alpha',
          'organizationUID': 'org-1',
        },
      );
      expect(await monthIds(ds), ['alpha-1', 'alpha-2']);
      expect(await pageIds(ds), ['alpha-1', 'alpha-2']);
    },
  );

  test(
    'chain marketing bound to a company still gets the chain filter',
    () async {
      final ds = await viewer(
        'mkt',
        user: {
          'role': 'marketing',
          'companyUID': 'co-alpha',
          'organizationUID': 'org-1',
        },
      );
      expect(await monthIds(ds), ['alpha-1', 'alpha-2', 'beta-1']);
    },
  );

  test('companyId/orgId claims fill in a users doc without them', () async {
    final ds = await viewer(
      'hr',
      user: {'role': 'hr'},
      claims: {'companyId': 'co-beta'},
    );
    expect(await monthIds(ds), ['beta-1']);
  });

  test('super admin sees every log', () async {
    final ds = await viewer('sa', user: {'role': 'super_admin'});
    expect(await monthIds(ds), ['alpha-1', 'alpha-2', 'beta-1', 'other-1']);
  });

  test('the delegate reading their own history keeps the old query', () async {
    final ds = await viewer(
      del,
      claims: {'role': 'delegate', 'delegateId': del},
    );
    expect(await monthIds(ds), ['alpha-1', 'alpha-2', 'beta-1', 'other-1']);
  });

  test('a delegate token with a different Auth uid is still «self»', () async {
    final ds = await viewer(
      'dlg_hash',
      claims: {'role': 'delegate', 'delegateId': del},
    );
    expect(await pageIds(ds), ['alpha-1', 'alpha-2', 'beta-1', 'other-1']);
  });

  test(
    'a staff role the rules do not allow fails instead of an empty list',
    () async {
      final ds = await viewer(
        'promo',
        user: {'role': 'promoter', 'companyUID': 'co-alpha'},
      );
      await expectLater(monthIds(ds), throwsA(isA<ServerFailure>()));
      await expectLater(pageIds(ds), throwsA(isA<ServerFailure>()));
    },
  );

  test('another account with no users doc fails instead of an empty list '
      '(review 2)', () async {
    final ds = await viewer('no-doc');
    await expectLater(monthIds(ds), throwsA(isA<ServerFailure>()));
    await expectLater(pageIds(ds), throwsA(isA<ServerFailure>()));
  });

  test(
    'another account whose users doc has no role fails too (review 2)',
    () async {
      final ds = await viewer('no-role', user: {'companyUID': 'co-alpha'});
      await expectLater(pageIds(ds), throwsA(isA<ServerFailure>()));
    },
  );

  test('a failed claims read is a network failure, not «no permission» '
      '(review 3)', () async {
    await db.collection('users').doc('sup').set({
      'role': 'supervisor',
      'companyUID': 'co-alpha',
    });
    final ds = AttendanceRemoteDataSourceImpl(
      firestore: db,
      auth: MockFirebaseAuth(
        signedIn: true,
        mockUser: _ClaimsFailingUser(uid: 'sup'),
      ),
    );
    final isNetwork = isA<NetworkFailure>().having(
      (f) => f.message,
      'message',
      kAttendanceViewerClaimsFailedMessage,
    );
    await expectLater(monthIds(ds), throwsA(isNetwork));
    await expectLater(pageIds(ds), throwsA(isNetwork));
  });
  test('a delegate token (dlg_ uid, no users doc) whose claims read fails '
      'is a network failure too, not «no permission» (review 4)', () async {
    final ds = AttendanceRemoteDataSourceImpl(
      firestore: db,
      auth: MockFirebaseAuth(
        signedIn: true,
        mockUser: _ClaimsFailingUser(uid: 'dlg_hash'),
      ),
    );
    final isNetwork = isA<NetworkFailure>().having(
      (f) => f.message,
      'message',
      kAttendanceViewerClaimsFailedMessage,
    );
    await expectLater(monthIds(ds), throwsA(isNetwork));
    await expectLater(pageIds(ds), throwsA(isNetwork));
  });
}

/// A signed-in user whose token read fails (offline / refresh error).
// MockUser itself has mutable fields; this subclass adds none.
// ignore: must_be_immutable
class _ClaimsFailingUser extends MockUser {
  _ClaimsFailingUser({required super.uid});

  @override
  Future<IdTokenResult> getIdTokenResult([bool forceRefresh = false]) =>
      Future.error(FirebaseAuthException(code: 'network-request-failed'));
}
