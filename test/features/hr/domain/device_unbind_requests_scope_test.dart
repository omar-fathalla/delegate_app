// TAS-735 / TAS-738: which device_unbind_requests each role lists. Every
// request carries `scopeKeys` (one `org:` per chain, one `co:` per company of
// the delegate), so the admin of any chain the delegate is in sees it.
import 'package:delegate_app/features/hr/domain/device_unbind_requests_scope.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

DeviceUnbindRequestsScope _scope(
  UserRole role, {
  String org = '',
  String co = '',
}) => DeviceUnbindRequestsScope.forRole(
  role: role,
  organizationUID: org,
  companyUID: co,
);

void main() {
  group('DeviceUnbindRequestsScope.forRole', () {
    test('super admin and technical support see every request', () {
      for (final role in [UserRole.superAdmin, UserRole.technicalSupport]) {
        final s = _scope(role, org: 'o1', co: 'c1');
        expect(s.isGlobal, isTrue);
        expect(s.scopeKey, isNull);
        expect(s.hasScope, isTrue);
      }
    });

    test('organization admin without a company reads its chain key', () {
      expect(_scope(UserRole.organizationAdmin, org: 'o1').scopeKey, 'org:o1');
    });

    test('organization admin with a company reads its company key', () {
      expect(
        _scope(UserRole.organizationAdmin, org: 'o1', co: 'c1').scopeKey,
        'co:c1',
      );
    });

    test('organization admin without an organization has no scope', () {
      expect(_scope(UserRole.organizationAdmin, co: 'c1').hasScope, isFalse);
    });

    test('company staff read their company key', () {
      for (final role in [UserRole.hr, UserRole.admin, UserRole.delegate]) {
        expect(_scope(role, org: 'o1', co: 'c1').scopeKey, 'co:c1');
      }
      expect(DeviceUnbindRequestsScope.company('c1').scopeKey, 'co:c1');
      expect(DeviceUnbindRequestsScope.company('').hasScope, isFalse);
    });

    test('no company and no global role: no query at all', () {
      final s = _scope(UserRole.hr, org: 'o1');
      expect(s.hasScope, isFalse);
      expect(s.apply(FakeFirebaseFirestore().collection('x')), isNull);
      expect(s.pending(FakeFirebaseFirestore().collection('x')), isNull);
    });
  });

  test('apply narrows the query to the scope, across chains', () async {
    final db = FakeFirebaseFirestore();
    final col = db.collection('device_unbind_requests');
    await col.add({
      'organizationUID': 'o1',
      'companyUID': 'c1',
      'delegateUid': 'a',
      'status': 'pending',
      'scopeKeys': ['co:c1', 'org:o1'],
    });
    await col.add({
      'organizationUID': 'o1',
      'companyUID': 'c2',
      'delegateUid': 'b',
      'status': 'approved',
      'scopeKeys': ['co:c2', 'org:o1'],
    });
    await col.add({
      'organizationUID': 'o2',
      'companyUID': 'c3',
      'delegateUid': 'c',
      'status': 'pending',
      'scopeKeys': ['co:c3', 'org:o2'],
    });
    // TAS-738: primary chain o2, also in o1 / c1.
    await col.add({
      'organizationUID': 'o2',
      'companyUID': 'c3',
      'delegateUid': 'm',
      'status': 'pending',
      'scopeKeys': ['co:c1', 'co:c3', 'org:o1', 'org:o2'],
    });

    Future<Set<String>> uids(
      DeviceUnbindRequestsScope s, {
      bool pending = false,
    }) async => (await (pending ? s.pending(col) : s.apply(col))!.get()).docs
        .map((d) => d.data()['delegateUid'] as String)
        .toSet();

    expect(await uids(_scope(UserRole.organizationAdmin, org: 'o1')), {
      'a',
      'b',
      'm',
    });
    expect(
      await uids(_scope(UserRole.organizationAdmin, org: 'o1', co: 'c2')),
      {'b'},
    );
    expect(await uids(_scope(UserRole.hr, org: 'o1', co: 'c1')), {'a', 'm'});
    expect(await uids(_scope(UserRole.organizationAdmin, org: 'o2')), {
      'c',
      'm',
    });
    expect(await uids(_scope(UserRole.superAdmin)), {'a', 'b', 'c', 'm'});
    expect(await uids(DeviceUnbindRequestsScope.company('c1'), pending: true), {
      'a',
      'm',
    });
  });
}
