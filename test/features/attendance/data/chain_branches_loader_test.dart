import 'package:delegate_app/features/attendance/data/chain_branches_loader.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('merges nested and root branches of one chain only (TAS-416)', () async {
    final db = FakeFirebaseFirestore();
    // Nested stub without coordinates, and a real one.
    await db.doc('organizations/orgA/branches/b1').set({
      'branchName': 'المعادي',
    });
    await db.doc('organizations/orgA/branches/b2').set({
      'branchName': 'مدينة نصر',
      'latitude': 30.05,
      'longitude': 31.3,
      // stale chain id inside the doc: the path wins
      'organizationUID': 'orgB',
    });
    // Root copy of b1 with coordinates, plus a root-only branch.
    await db.doc('branches/b1').set({
      'branchName': 'المعادي',
      'latitude': 29.96,
      'longitude': 31.25,
      'organizationUID': 'orgA',
    });
    await db.doc('branches/b3').set({
      'branchName': 'الزمالك',
      'latitude': 30.06,
      'longitude': 31.22,
      'organizationUID': 'orgA',
    });
    // Another chain's branch must not appear.
    await db.doc('branches/x1').set({
      'branchName': 'فرع سلسلة تانية',
      'latitude': 30,
      'longitude': 31,
      'organizationUID': 'orgB',
    });

    final result = await ChainBranchesLoader(db).load('orgA');
    expect(result.failed, isFalse);
    final byId = {for (final b in result.branches) b.id: b};
    expect(byId.keys.toSet(), {'b1', 'b2', 'b3'});
    expect(byId['b1']!.latitude, 29.96, reason: 'root copy replaces the stub');
    expect(byId['b2']!.organizationUID, 'orgA');
  });

  test('empty chain is not a failure', () async {
    final result = await ChainBranchesLoader(
      FakeFirebaseFirestore(),
    ).load('none');
    expect(result.branches, isEmpty);
    expect(result.failed, isFalse);
  });
}
