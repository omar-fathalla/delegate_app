import 'package:delegate_app/features/admin/data/datasources/admin_remote_data_source.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_delegates_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-642: the company supervisor's list keeps the delegate copy in the
/// supervisor's own chain, so «إيقاف المندوب» shows and goes to that chain.
Delegate _d({
  String org = 'seed-fake-hr-org',
  String co = 'seed-fake-co-alpha',
  DelegateStatus status = DelegateStatus.active,
  UserRole role = UserRole.delegate,
}) => Delegate(
  uid: 'seed-fake-tas414-del',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Delegate',
  fullName: 'Fake Delegate TAS-414',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000414',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1995),
  organizationUID: org,
  organizationName: org,
  companyUID: co,
  companyName: 'Fake Company Alpha',
  status: status,
  delegatePublicId: '',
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
  group('loadCompanyDelegatesFor', () {
    test('a company supervisor lists every chain and prefers their own', () {
      final e = loadCompanyDelegatesFor(_d(role: UserRole.admin));
      expect(e.organizationUID, '');
      expect(e.companyUID, 'seed-fake-co-alpha');
      expect(e.preferOrganizationUID, 'seed-fake-hr-org');
    });

    test('a chain admin lists their chain', () {
      final e = loadCompanyDelegatesFor(
        _d(co: '', role: UserRole.organizationAdmin),
      );
      expect(e.organizationUID, 'seed-fake-hr-org');
      expect(e.companyUID, '');
    });
  });

  group('preferDelegateCopy', () {
    const own = 'seed-fake-hr-org';
    final other = _d(org: 'seed-fake-fathalla');

    test('the caller chain copy replaces another chain copy', () {
      expect(
        preferDelegateCopy(
          current: other,
          candidate: _d(),
          preferOrganizationUID: own,
        ),
        isTrue,
      );
    });

    test('the caller chain copy is kept, even suspended', () {
      expect(
        preferDelegateCopy(
          current: _d(status: DelegateStatus.suspended),
          candidate: other,
          preferOrganizationUID: own,
        ),
        isFalse,
      );
    });

    test('no preferred chain: an active copy replaces a suspended one', () {
      expect(
        preferDelegateCopy(
          current: _d(status: DelegateStatus.suspended),
          candidate: other,
        ),
        isTrue,
      );
      expect(preferDelegateCopy(current: other, candidate: _d()), isFalse);
    });
  });
}
