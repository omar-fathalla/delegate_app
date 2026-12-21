import 'package:delegate_app/features/admin/data/company_chains.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-521: approving a «سلسلة للشركة» request from the HR web registers the
/// company in the chain and marks the request approved, but never writes
/// companies/{co}/admins (technical support may not; the server trigger
/// onCompanyChainRequestApproved adds the supervisor). Same for every role.
Delegate _reviewer(UserRole role) => Delegate(
  uid: 'rev',
  firstName: 'مراجع',
  middleName: '',
  lastName: 'تجريبي',
  fullName: 'مراجع تجريبي',
  nationalityID: '__phone_auth__:01000000000',
  motherName: '',
  city: 'القاهرة',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1995),
  organizationUID: 'o2',
  organizationName: 'سلسلة',
  companyUID: '',
  companyName: '',
  status: DelegateStatus.active,
  delegatePublicId: 'DEL-rev',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'seed',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
);

void main() {
  for (final role in [
    UserRole.technicalSupport,
    UserRole.superAdmin,
    UserRole.organizationAdmin,
  ]) {
    test('$role: company record + approved, no admins written', () async {
      final db = FakeFirebaseFirestore();
      await db.doc('organizations/o1').set({'name': 'A'});
      await db.doc('organizations/o2').set({'name': 'B'});
      await db.doc('organizations/o1/companies/c1').set({'name': 'C'});
      await db.doc('users/sup').set({
        'phoneNumber': '01500000999',
        'companyUID': 'c1',
      });
      await db.doc('company_chain_requests/r1').set({
        'status': 'pending',
        'companyUID': 'c1',
        'companyName': 'C',
        'organizationUID': 'o2',
        'organizationName': 'B',
        'supervisorUid': 'sup',
        'supervisorName': 'S',
      });
      final req = CompanyChainRequest.fromDoc(
        await db.doc('company_chain_requests/r1').get(),
      );
      await approveCompanyChainRequest(
        firestore: db,
        request: req,
        reviewer: _reviewer(role),
      );
      expect(
        (await db.doc('organizations/o2/companies/c1').get()).exists,
        isTrue,
      );
      expect(
        (await db.doc('company_chain_requests/r1').get()).data()!['status'],
        'approved',
      );
      final admins = await db
          .collection('organizations/o2/companies/c1/admins')
          .get();
      expect(admins.docs, isEmpty);
    });
  }
}
