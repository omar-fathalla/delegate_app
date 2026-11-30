import 'package:delegate_app/features/marketing/domain/supervisor_contact_resolver.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

// TAS-612: marketing reads the supervisor's phone from the company's
// admins/{supervisorUid}, never from the company document (private, TAS-524).
void main() {
  late FakeFirebaseFirestore fs;
  const org = 'org1';
  const co = 'co1';
  String admins(String id) => 'organizations/$org/companies/$co/admins/$id';

  setUp(() => fs = FakeFirebaseFirestore());

  test('admins/{supervisorUid} with a phone wins', () async {
    await fs.doc(admins('sup1')).set({'phone': '01000000005', 'name': 'مشرف'});
    final c = await resolveSupervisorContact(
      fs,
      organizationUID: org,
      companyUID: co,
      supervisorUid: 'sup1',
      createdBy: 'hr-web-fake-accounts',
    );
    expect(c.phone, '01000000005');
    expect(c.name, 'مشرف');
  });

  test(
    'the supervisor admin has no phone: another admin of the company',
    () async {
      await fs.doc(admins('sup1')).set({'phone': '', 'name': 'مشرف'});
      await fs.doc(admins('sup2')).set({'phone': '01000000099'});
      final c = await resolveSupervisorContact(
        fs,
        organizationUID: org,
        companyUID: co,
        supervisorUid: 'sup1',
      );
      expect(c.phone, '01000000099');
      // TAS-612 review: never the supervisor's name beside another admin's
      // number.
      expect(c.name, isNull);
      expect(c.isSupervisor, isFalse);
    },
  );

  test('another admin with a name: that admin\'s own name', () async {
    await fs.doc(admins('sup1')).set({'phone': '', 'name': 'مشرف'});
    await fs.doc(admins('sup2')).set({'phone': '01000000099', 'name': 'أدمن'});
    final c = await resolveSupervisorContact(
      fs,
      organizationUID: org,
      companyUID: co,
      supervisorUid: 'sup1',
    );
    expect(c.phone, '01000000099');
    expect(c.name, 'أدمن');
    expect(c.isSupervisor, isFalse);
  });

  test('production shape: no supervisorUid, admins/{createdBy}', () async {
    await fs.doc(admins('sup1')).set({'phone': '01000000005', 'name': 'مشرف'});
    final c = await resolveSupervisorContact(
      fs,
      organizationUID: org,
      companyUID: co,
      createdBy: 'sup1',
    );
    expect(c.phone, '01000000005');
    expect(c.name, 'مشرف');
    expect(c.isSupervisor, isTrue);
  });

  test('supervisorUid wins and is the supervisor', () async {
    await fs.doc(admins('sup1')).set({'phone': '01000000005', 'name': 'مشرف'});
    final c = await resolveSupervisorContact(
      fs,
      organizationUID: org,
      companyUID: co,
      supervisorUid: 'sup1',
      createdBy: 'other',
    );
    expect(c.isSupervisor, isTrue);
  });

  test('the company document phone is never used', () async {
    await fs.doc('organizations/$org/companies/$co').set({
      'phone': '01000000901',
    });
    final c = await resolveSupervisorContact(
      fs,
      organizationUID: org,
      companyUID: co,
      supervisorUid: 'sup1',
    );
    expect(c.hasPhone, isFalse);
  });

  test('no organization: no lookup in any fixed organization', () async {
    await fs
        .doc('organizations/PiioBFgxaHAeuRdjlDgj/companies/$co/admins/sup1')
        .set({'phone': '01000000005'});
    final c = await resolveSupervisorContact(
      fs,
      organizationUID: '',
      companyUID: co,
      supervisorUid: 'sup1',
    );
    expect(c.hasPhone, isFalse);
  });

  test('legacy: users/{createdBy} when there is no admins phone', () async {
    await fs.doc('users/creator1').set({'phoneNumber': '01000000007'});
    final c = await resolveSupervisorContact(
      fs,
      organizationUID: org,
      companyUID: co,
      createdBy: 'creator1',
    );
    expect(c.phone, '01000000007');
  });

  test('nothing found: no phone', () async {
    final c = await resolveSupervisorContact(
      fs,
      organizationUID: org,
      companyUID: co,
      supervisorUid: 'sup1',
    );
    expect(c.hasPhone, isFalse);
  });

  test('no supervisorUid on the record: read from the delegate doc', () async {
    // TAS-612 review 3: the marketing list from the local profile cache has
    // no supervisorUid; the delegate doc has it.
    await fs.doc('organizations/$org/companies/$co/delegates/d1').set({
      'supervisorUid': 'sup1',
      'createdBy': 'hr-web-fake-accounts',
    });
    await fs.doc(admins('sup1')).set({'phone': '01000000014', 'name': 'مشرف'});
    await fs.doc(admins('a0')).set({'phone': '01000000099', 'name': 'أدمن'});
    final c = await resolveSupervisorContact(
      fs,
      organizationUID: org,
      companyUID: co,
      delegateUid: 'd1',
    );
    expect(c.phone, '01000000014');
    expect(c.name, 'مشرف');
    expect(c.isSupervisor, isTrue);
  });
}
