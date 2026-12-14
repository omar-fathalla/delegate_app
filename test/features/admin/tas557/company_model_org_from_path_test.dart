// TAS-557 (Grok note 2): a company document without `organizationUID`
// used to give `organizations//companies/...` for the delegate count.
import 'package:delegate_app/features/admin/data/models/company_model.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore db;
  setUp(() => db = FakeFirebaseFirestore());

  Future<CompanyModel> load(Map<String, dynamic> data) async {
    final ref = db.doc('organizations/org-a/companies/co1');
    await ref.set(data);
    return CompanyModel.fromFirestore(await ref.get());
  }

  test('missing organizationUID falls back to the parent chain', () async {
    expect((await load({'name': 'x'})).organizationUID, 'org-a');
  });

  test('empty organizationUID falls back to the parent chain', () async {
    expect(
      (await load({'name': 'x', 'organizationUID': ''})).organizationUID,
      'org-a',
    );
  });

  test('a stored organizationUID is kept', () async {
    expect(
      (await load({'name': 'x', 'organizationUID': 'org-b'})).organizationUID,
      'org-b',
    );
  });
}
