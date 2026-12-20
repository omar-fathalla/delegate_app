import 'package:delegate_app/features/admin/data/company_chain_registration.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/profile/presentation/pages/profile_screen.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-659: the profile offers the company supervisor «طلب حذف» (not a
/// direct delete) with the card's Fathalla rule, one shared definition.
Delegate _d({
  String uid = 'seed-fake-d1',
  UserRole role = UserRole.delegate,
  String orgUid = 'seed-fake-hr-org',
  String orgName = 'Fake Test Organization',
  List<String> allOrgs = const [],
}) => Delegate(
  uid: uid,
  firstName: 'Fake',
  middleName: '',
  lastName: 'Delegate',
  fullName: 'Fake Delegate',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: orgUid,
  organizationName: orgName,
  allOrganizationNames: allOrgs,
  companyUID: 'seed-fake-co-alpha',
  companyName: 'Fake Company Alpha',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'seed',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  version: 1,
  documents: const [],
  role: role,
);

void main() {
  group('isFathallaDelegate (one definition)', () {
    test('own chain by name or id', () {
      expect(isFathallaDelegate(_d(orgName: 'فتح الله ماركت')), isTrue);
      expect(isFathallaDelegate(_d(orgName: 'Fathalla Market')), isTrue);
      expect(isFathallaDelegate(_d(orgUid: 'org_fathalla_1')), isTrue);
      expect(isFathallaDelegate(_d(orgUid: 'فتح_الله')), isTrue);
      expect(isFathallaDelegate(_d(orgUid: fathallaChainUid)), isTrue);
    });

    test('linked chain through allOrganizationNames (TAS-254)', () {
      expect(
        isFathallaDelegate(_d(allOrgs: const ['Fake', 'فتح الله (تجريبي)'])),
        isTrue,
      );
    });

    test('other chains and empty fields', () {
      expect(isFathallaDelegate(_d()), isFalse);
      expect(isFathallaDelegate(_d(orgUid: '', orgName: '')), isFalse);
      expect(
        isFathallaDelegate(_d(allOrgs: const ['', 'Fake Chain'])),
        isFalse,
      );
    });
  });

  group('profileCanRequestDelete', () {
    final supervisor = _d(
      uid: 'seed-fake-supervisor-alpha',
      role: UserRole.admin,
    );

    test('company supervisor: request for a delegate of another chain', () {
      expect(profileCanRequestDelete(viewer: supervisor, target: _d()), isTrue);
    });

    // TAS-802 (user decision 2026-12-09): Fathalla delegates too.
    test('also for a Fathalla delegate, direct or linked', () {
      final linked = _d(allOrgs: const ['فتح الله (تجريبي)']);
      final direct = _d(orgName: 'فتح الله ماركت');
      expect(
        profileCanRequestDelete(viewer: supervisor, target: linked),
        isTrue,
      );
      expect(
        profileCanRequestDelete(viewer: supervisor, target: direct),
        isTrue,
      );
    });

    test('not for itself, not for other roles, not signed out', () {
      expect(
        profileCanRequestDelete(viewer: supervisor, target: supervisor),
        isFalse,
      );
      for (final role in [
        UserRole.superAdmin,
        UserRole.organizationAdmin,
        UserRole.hr,
        UserRole.delegate,
      ]) {
        expect(
          profileCanRequestDelete(
            viewer: _d(uid: 'v', role: role),
            target: _d(),
          ),
          isFalse,
          reason: '$role',
        );
      }
      expect(profileCanRequestDelete(viewer: null, target: _d()), isFalse);
    });
  });
}
