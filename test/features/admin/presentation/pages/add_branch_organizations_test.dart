// TAS-1088: «إضافة فرع» opened from a chain (or to edit a branch) showed
// «فشل في تحميل المنظمات»: a TypeError in finding the chosen chain was caught
// as a load failure.
import 'package:delegate_app/features/admin/presentation/pages/add_branch_screen.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore db;

  setUp(() async {
    db = FakeFirebaseFirestore();
    await db.doc('organizations/org-b').set({'name': 'Fake TAS-112 Org'});
    await db.doc('organizations/org-a').set({'title': 'Alpha Chain'});
    await db.doc('organizations/org-c').set({'other': 1});
  });

  Future<List<Map<String, dynamic>>> load() async =>
      addBranchOrganizations((await db.collection('organizations').get()).docs);

  test('names from name / title / id, sorted by name', () async {
    final orgs = await load();
    expect(orgs.map((o) => o['name']), [
      'Alpha Chain',
      'Fake TAS-112 Org',
      'org-c',
    ]);
    expect(orgs.map((o) => o['uid']), ['org-a', 'org-b', 'org-c']);
  });

  test('a chain chosen before opening is found (no TypeError)', () async {
    final orgs = await load();
    expect(addBranchOrganizationName(orgs, 'org-b'), 'Fake TAS-112 Org');
    expect(addBranchOrganizationName(orgs, 'missing'), isNull);
    expect(addBranchOrganizationName(orgs, null), isNull);
  });

  // The exact call that threw before the fix: the list must really hold
  // <String, dynamic> maps, so an untyped `orElse: () => {}` is accepted.
  test('the maps are <String, dynamic>, not <String, String>', () async {
    final orgs = await load();
    expect(orgs.first, isA<Map<String, dynamic>>());
    expect(orgs.first.runtimeType.toString(), contains('dynamic'));
    expect(
      () => orgs.firstWhere((o) => o['uid'] == 'nope', orElse: () => {}),
      returnsNormally,
    );
  });
}
