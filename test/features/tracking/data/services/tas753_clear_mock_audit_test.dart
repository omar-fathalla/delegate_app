import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

// TAS-753: clearing the fake-GPS flag writes the audit entry with the
// caller's scope, and a refused audit entry is not reported as a failure
// (the flag is already cleared).
class _AuditRefusingFirestore extends FakeFirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) {
    final real = super.collection(path);
    return path == 'security_audit_logs' ? _RefusedAdd(real) : real;
  }
}

class _RefusedAdd implements CollectionReference<Map<String, dynamic>> {
  _RefusedAdd(this._real);
  final CollectionReference<Map<String, dynamic>> _real;

  @override
  Future<DocumentReference<Map<String, dynamic>>> add(
    Map<String, dynamic> data,
  ) => Future.error(
    FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
  );

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) =>
      _real.get(options);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const flagOn = {
    'delegateId': 'seed-fake-tas753-d1',
    'companyUID': 'co_1',
    'organizationUID': 'org_1',
    'isMockLocationDetected': true,
  };

  test('audit entry carries the caller company and organization', () async {
    final db = FakeFirebaseFirestore();
    await db
        .collection('delegate_tracking')
        .doc('seed-fake-tas753-d1')
        .set(flagOn);

    await DelegateTrackingService(firestore: db).clearMockLocationFlag(
      delegateId: 'seed-fake-tas753-d1',
      supervisorId: 'ca_1',
      supervisorName: 'مشرف',
      scopeCompanyUID: ' co_1 ',
      scopeOrganizationUID: 'org_1',
    );

    final log = (await db.collection('security_audit_logs').get()).docs.single
        .data();
    expect(log['action'], 'clear_mock_location_flag');
    expect(log['companyUID'], 'co_1');
    expect(log['organizationUID'], 'org_1');
  });

  test(
    'a caller with no scope (super admin) logs without scope keys',
    () async {
      final db = FakeFirebaseFirestore();
      await db
          .collection('delegate_tracking')
          .doc('seed-fake-tas753-d1')
          .set(flagOn);

      await DelegateTrackingService(firestore: db).clearMockLocationFlag(
        delegateId: 'seed-fake-tas753-d1',
        supervisorId: 'sa_1',
        supervisorName: 'سوبر',
      );

      final log = (await db.collection('security_audit_logs').get()).docs.single
          .data();
      expect(log.containsKey('companyUID'), isFalse);
      expect(log.containsKey('organizationUID'), isFalse);
    },
  );

  test('a refused audit entry does not fail the clear', () async {
    final db = _AuditRefusingFirestore();
    await db
        .collection('delegate_tracking')
        .doc('seed-fake-tas753-d1')
        .set(flagOn);

    await expectLater(
      DelegateTrackingService(firestore: db).clearMockLocationFlag(
        delegateId: 'seed-fake-tas753-d1',
        supervisorId: 'ca_1',
        supervisorName: 'مشرف',
        scopeCompanyUID: 'co_1',
      ),
      completes,
    );

    final d =
        (await db
                .collection('delegate_tracking')
                .doc('seed-fake-tas753-d1')
                .get())
            .data()!;
    expect(d['isMockLocationDetected'], isFalse);
    expect(d['mockClearedBy'], 'ca_1');
  });

  group('clearMockAuditScope (Grok review 1)', () {
    test('the delegate scope wins, so a super admin entry reaches HR', () {
      final s = clearMockAuditScope(
        sessionCompanyId: 'co_1',
        sessionOrganizationId: 'org_1',
        callerCompanyUID: '',
        callerOrganizationUID: '',
      );
      expect(s.companyUID, 'co_1');
      expect(s.organizationUID, 'org_1');
    });

    test('a session without scope falls back to the caller', () {
      final s = clearMockAuditScope(
        sessionCompanyId: ' ',
        sessionOrganizationId: '',
        callerCompanyUID: 'co_1',
        callerOrganizationUID: 'org_1',
      );
      expect(s.companyUID, 'co_1');
      expect(s.organizationUID, 'org_1');
    });
  });

  test('a refused flag write still fails', () async {
    final db = FakeFirebaseFirestore();

    await expectLater(
      DelegateTrackingService(firestore: db).clearMockLocationFlag(
        delegateId: 'seed-fake-tas753-missing',
        supervisorId: 'ca_1',
        supervisorName: 'مشرف',
      ),
      throwsA(anything),
    );
    expect((await db.collection('security_audit_logs').get()).docs, isEmpty);
  });
}
