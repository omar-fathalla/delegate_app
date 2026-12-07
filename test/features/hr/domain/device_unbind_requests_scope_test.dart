// TAS-735: which device_unbind_requests each role lists. The organization
// admin without a company used to query `companyUID == ''` (refused by the
// rules); it now reads its organization.
import 'package:delegate_app/features/hr/domain/device_unbind_requests_scope.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

DeviceUnbindRequestsScope _scope(UserRole role, {String org = '', String co = ''}) =>
    DeviceUnbindRequestsScope.forRole(
      role: role,
      organizationUID: org,
      companyUID: co,
    );

Map<String, String>? _filters(DeviceUnbindRequestsScope s) =>
    s.filters == null ? null : Map.fromEntries(s.filters!);

void main() {
  group('DeviceUnbindRequestsScope.forRole', () {
    test('super admin and technical support see every request', () {
      for (final role in [UserRole.superAdmin, UserRole.technicalSupport]) {
        expect(_filters(_scope(role, org: 'o1', co: 'c1')), isEmpty);
      }
    });

    test('organization admin without a company reads its organization', () {
      expect(_filters(_scope(UserRole.organizationAdmin, org: 'o1')), {
        'organizationUID': 'o1',
      });
    });

    test('organization admin with a company adds the company', () {
      expect(
        _filters(_scope(UserRole.organizationAdmin, org: 'o1', co: 'c1')),
        {'organizationUID': 'o1', 'companyUID': 'c1'},
      );
    });

    test('organization admin without an organization has no scope', () {
      expect(_scope(UserRole.organizationAdmin, co: 'c1').hasScope, isFalse);
    });

    test('company staff read their company only', () {
      for (final role in [UserRole.hr, UserRole.admin, UserRole.delegate]) {
        expect(_filters(_scope(role, org: 'o1', co: 'c1')), {'companyUID': 'c1'});
      }
    });

    test('no company and no global role: no query at all', () {
      final s = _scope(UserRole.hr, org: 'o1');
      expect(s.hasScope, isFalse);
      expect(s.apply(FakeFirebaseFirestore().collection('x')), isNull);
    });
  });

  test('apply narrows the query to the scope', () async {
    final db = FakeFirebaseFirestore();
    final col = db.collection('device_unbind_requests');
    await col.add({'organizationUID': 'o1', 'companyUID': 'c1', 'delegateUid': 'a'});
    await col.add({'organizationUID': 'o1', 'companyUID': 'c2', 'delegateUid': 'b'});
    await col.add({'organizationUID': 'o2', 'companyUID': 'c3', 'delegateUid': 'c'});

    Future<Set<String>> uids(DeviceUnbindRequestsScope s) async =>
        (await s.apply(col)!.get())
            .docs
            .map((d) => d.data()['delegateUid'] as String)
            .toSet();

    expect(await uids(_scope(UserRole.organizationAdmin, org: 'o1')), {'a', 'b'});
    expect(
      await uids(_scope(UserRole.organizationAdmin, org: 'o1', co: 'c2')),
      {'b'},
    );
    expect(await uids(_scope(UserRole.hr, org: 'o1', co: 'c1')), {'a'});
    expect(await uids(_scope(UserRole.superAdmin)), {'a', 'b', 'c'});
  });
}
