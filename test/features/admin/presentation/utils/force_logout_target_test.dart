import 'package:delegate_app/features/admin/presentation/utils/force_logout_target.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-892: the super admin session screen must send the delegate's own
/// chain, company and id, not the admin's chain.
void main() {
  final fs = FakeFirebaseFirestore();
  const adminChain = 'PiioBFgxaHAeuRdjlDgj';

  test('a delegate in another chain: ids come from its doc path', () {
    final ref = fs.doc(
      'organizations/org_dev_test/companies/seed-fake-b1213-c1/delegates/'
      'seed-fake-b1213-s3-d1',
    );
    final t = forceLogoutTargetOf({
      'docRef': ref,
      'docId': ref.id,
      'uid': 'seed-fake-b1213-s3-d1',
      'organizationUID': 'org_dev_test',
      'companyUID': 'seed-fake-b1213-c1',
    }, fallbackOrgId: adminChain);
    expect(t.organizationUID, 'org_dev_test');
    expect(t.companyUID, 'seed-fake-b1213-c1');
    expect(t.delegateUid, 'seed-fake-b1213-s3-d1');
  });

  test('the path wins over stale or empty fields', () {
    final ref = fs.doc(
      'organizations/org_dev_test_b/companies/comp-b/delegates/doc-id-1',
    );
    final t = forceLogoutTargetOf({
      'docRef': ref,
      'docId': ref.id,
      'uid': '',
      'organizationUID': '',
      'companyUID': 'old-company',
    }, fallbackOrgId: adminChain);
    expect(t.organizationUID, 'org_dev_test_b');
    expect(t.companyUID, 'comp-b');
    expect(t.delegateUid, 'doc-id-1');
  });

  test('a path of another shape falls back to the fields', () {
    final ref = fs.doc('delegates/doc-id-2');
    final t = forceLogoutTargetOf({
      'docRef': ref,
      'docId': 'doc-id-2',
      'uid': 'uid-2',
      'organizationUID': 'org-x',
      'companyUID': 'comp-x',
    }, fallbackOrgId: adminChain);
    expect(t.organizationUID, 'org-x');
    expect(t.companyUID, 'comp-x');
    // The server reads by document id, not by the uid field.
    expect(t.delegateUid, 'doc-id-2');
  });

  test('no doc id: the uid field is used', () {
    final t = forceLogoutTargetOf({
      'uid': 'uid-4',
      'organizationUID': 'org-z',
      'companyUID': 'comp-z',
    }, fallbackOrgId: adminChain);
    expect(t.delegateUid, 'uid-4');
  });

  test('no path and no chain field: the admin chain is the last resort', () {
    final t = forceLogoutTargetOf({
      'docId': 'doc-id-3',
      'companyUID': 'comp-y',
    }, fallbackOrgId: adminChain);
    expect(t.organizationUID, adminChain);
    expect(t.companyUID, 'comp-y');
    expect(t.delegateUid, 'doc-id-3');
  });
}
