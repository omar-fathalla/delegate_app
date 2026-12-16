// TAS-1040: a delegate in several chains of one company, and the copy the
// session is on gets deleted. TAS-1037 kept them signed in (a live copy in
// the same company), but the session stayed on the deleted path: the live
// listener watched a doc that no longer exists, so a hold or a delete of the
// live copy went unseen until a cold start. The session check now hands back
// the live copy, and the listener follows the copy in use.
import 'package:delegate_app/core/services/firestore_session_subscriptions.dart';
import 'package:delegate_app/core/services/session_management_service.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

Delegate _delegate({String org = 'o1', String uid = 'd1'}) => Delegate(
  uid: uid,
  firstName: 'a',
  middleName: 'b',
  lastName: 'c',
  fullName: 'a b c',
  nationalityID: '1',
  motherName: 'm',
  city: 'cairo',
  phoneNumber: '01000000018',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990),
  organizationUID: org,
  organizationName: 'O',
  companyUID: 'c1',
  companyName: 'C',
  status: DelegateStatus.active,
  delegatePublicId: 'p',
  allReceiptCodes: const [],
  createdAt: DateTime(2020),
  createdBy: 'x',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: UserRole.delegate,
  allOrganizationNames: const ['O', 'O2'],
);

void main() {
  var tokenChecks = 0;
  Future<SessionVerificationResult> check(FakeFirebaseFirestore fs) =>
      SessionManagementService.checkSessionStatus(
        delegate: _delegate(),
        firestore: fs,
        tokenRevoked: () async {
          tokenChecks++;
          return false;
        },
      );

  setUp(() => tokenChecks = 0);

  group('checkSessionStatus: own copy deleted, live copy in the company', () {
    test('the session is handed the live copy (path, chain, id)', () async {
      final fs = FakeFirebaseFirestore();
      await fs.doc('organizations/o2/companies/c1/delegates/d1').set({
        'phoneNumber': '01000000018',
        'companyUID': 'c1',
        'organizationName': 'O2',
        'status': 'active',
      });
      final r = await check(fs);
      expect(r.isValid, isTrue);
      final copy = r.liveCopy;
      expect(copy, isNotNull);
      expect(
        SessionManagementService.delegateDocPath(copy!),
        'organizations/o2/companies/c1/delegates/d1',
      );
      expect(copy.organizationUID, 'o2');
      expect(copy.organizationName, 'O2');
      expect(copy.companyUID, 'c1');
      expect(copy.uid, 'd1');
      expect(copy.role, UserRole.delegate);
      // Person-wide values the session already merged stay.
      expect(copy.allOrganizationNames, const ['O', 'O2']);
      expect(copy.createdAt, DateTime(2020));
      // The server was not asked: a live copy decides.
      expect(tokenChecks, 0);
    });

    test('a copy with another doc id moves the session to that id', () async {
      final fs = FakeFirebaseFirestore();
      await fs.doc('organizations/o3/companies/c1/delegates/x9').set({
        'phone': '01000000018',
        'status': 'approved',
      });
      final r = await check(fs);
      expect(r.liveCopy?.uid, 'x9');
      expect(r.liveCopy?.organizationUID, 'o3');
      // No name on the copy: the session's own names stay.
      expect(r.liveCopy?.organizationName, 'O');
      expect(r.liveCopy?.companyName, 'C');
      // Only the legacy `phone` field: still the same person.
      expect(r.liveCopy?.phoneNumber, '01000000018');
      expect(r.liveCopy?.nationalityID, '1');
    });

    test('a held live copy signs out; no copy is handed over', () async {
      final fs = FakeFirebaseFirestore();
      await fs.doc('organizations/o2/companies/c1/delegates/d1').set({
        'phoneNumber': '01000000018',
        'status': 'suspended',
      });
      final r = await check(fs);
      expect(r.isValid, isFalse);
      expect(r.liveCopy, isNull);
    });

    test('a held copy and a fine copy: the fine one is taken', () async {
      final fs = FakeFirebaseFirestore();
      await fs.doc('organizations/o2/companies/c1/delegates/d1').set({
        'phoneNumber': '01000000018',
        'status': 'suspended',
      });
      await fs.doc('organizations/o3/companies/c1/delegates/d1').set({
        'phoneNumber': '01000000018',
        'status': 'active',
      });
      final r = await check(fs);
      expect(r.isValid, isTrue);
      expect(r.liveCopy?.organizationUID, 'o3');
    });

    test('the copy keeps its own role (like the login list)', () async {
      final fs = FakeFirebaseFirestore();
      await fs.doc('organizations/o2/companies/c1/delegates/d1').set({
        'phoneNumber': '01000000018',
        'status': 'active',
        'role': 'marketing_promotion',
      });
      final r = await check(fs);
      expect(r.liveCopy?.role, isNot(UserRole.delegate));
    });

    test('the own doc still exists: no copy is handed over', () async {
      final fs = FakeFirebaseFirestore();
      await fs.doc('organizations/o1/companies/c1/delegates/d1').set({
        'phoneNumber': '01000000018',
        'status': 'active',
      });
      await fs.doc('organizations/o2/companies/c1/delegates/d1').set({
        'phoneNumber': '01000000018',
        'status': 'active',
      });
      final r = await check(fs);
      expect(r.isValid, isTrue);
      expect(r.liveCopy, isNull);
    });

    test('no live copy at all: nothing handed over (TAS-1037 path)', () async {
      final r = await check(FakeFirebaseFirestore());
      expect(r.liveCopy, isNull);
      expect(tokenChecks, 1);
    });
  });

  group('watchDelegateStatus follows the copy in use', () {
    tearDown(() => FirestoreSessionSubscriptions.instance.debugReset());

    test('watching another copy replaces the first listener', () async {
      final fs = FakeFirebaseFirestore();
      const first = 'organizations/o1/companies/c1/delegates/d1';
      const second = 'organizations/o2/companies/c1/delegates/x9';
      await fs.doc(first).set({'status': 'active'});
      await fs.doc(second).set({'status': 'active'});
      final missing = <String>[];
      SessionManagementService.watchDelegateStatus(
        delegate: _delegate(),
        firestore: fs,
        onHeld: (_, _) {},
        onMissing: () => missing.add('first'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      SessionManagementService.watchDelegateStatus(
        delegate: _delegate(org: 'o2', uid: 'x9'),
        firestore: fs,
        onHeld: (_, _) {},
        onMissing: () => missing.add('second'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(FirestoreSessionSubscriptions.instance.length, 1);

      // The old copy's delete no longer reaches the session.
      await fs.doc(first).delete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(missing, isEmpty);

      await fs.doc(second).delete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(missing, ['second']);
    });
  });
}
