// TAS-807: on the delegate doc, the forceLogoutAt stamp decides when this
// session's sign-in time is known, whatever requireReLogin says. Without a
// sign-in time (session start would be createdAt: the TAS-273 loop) or
// without a stamp (old data), the requireReLogin flag decides as before.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/services/session_management_service.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

Delegate _delegate() => Delegate(
  uid: 'd1',
  firstName: 'a',
  middleName: 'b',
  lastName: 'c',
  fullName: 'a b c',
  nationalityID: '1',
  motherName: 'm',
  city: 'cairo',
  phoneNumber: '010',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990),
  organizationUID: 'o1',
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
  allOrganizationNames: const [],
);

void main() {
  final signIn = DateTime(2026, 12, 12, 10);
  final before = Timestamp.fromDate(DateTime(2026, 12, 12, 9));
  final after = Timestamp.fromDate(DateTime(2026, 12, 12, 11));

  Future<SessionVerificationResult> check(
    Map<String, dynamic> doc, {
    DateTime? authLastSignIn,
  }) async {
    final fs = FakeFirebaseFirestore();
    await fs.doc('organizations/o1/companies/c1/delegates/d1').set({
      'status': 'active',
      ...doc,
    });
    return SessionManagementService.checkSessionStatus(
      delegate: _delegate(),
      authLastSignIn: authLastSignIn,
      firestore: fs,
    );
  }

  test(
    'forceLogoutAt before the session started: stays signed in, even with the flag',
    () async {
      final r = await check({
        'requireReLogin': true,
        'forceLogoutAt': before,
      }, authLastSignIn: signIn);
      expect(r.isValid, isTrue);
    },
  );

  test('forceLogoutAt after the session started: signed out', () async {
    final r = await check({
      'requireReLogin': true,
      'forceLogoutAt': after,
      'forceLogoutReason': 'سبب',
    }, authLastSignIn: signIn);
    expect(r.isValid, isFalse);
    expect(r.adminReason, 'سبب');
  });

  test(
    'flag cleared by the server but a newer stamp: still signed out',
    () async {
      final r = await check({
        'requireReLogin': false,
        'forceLogoutAt': after,
      }, authLastSignIn: signIn);
      expect(r.isValid, isFalse);
    },
  );

  test('no forceLogoutAt (old data): the flag decides as before', () async {
    expect(
      (await check({'requireReLogin': true}, authLastSignIn: signIn)).isValid,
      isFalse,
    );
    expect(
      (await check({'requireReLogin': false}, authLastSignIn: signIn)).isValid,
      isTrue,
    );
    expect((await check({}, authLastSignIn: signIn)).isValid, isTrue);
  });

  test(
    'no sign-in time: an old stamp does not loop (TAS-273), the flag decides',
    () async {
      // createdAt is 2020, so comparing the stamp with it would sign out forever.
      expect(
        (await check({
          'requireReLogin': false,
          'forceLogoutAt': before,
        })).isValid,
        isTrue,
      );
      expect(
        (await check({
          'requireReLogin': true,
          'forceLogoutAt': before,
        })).isValid,
        isFalse,
      );
    },
  );

  test('delegateForceLogoutApplies table', () {
    final at = DateTime(2026, 12, 12, 11);
    bool f(bool flag, DateTime? stamp, DateTime? last) =>
        SessionManagementService.delegateForceLogoutApplies(
          requireReLogin: flag,
          forceLogoutAt: stamp,
          authLastSignIn: last,
        );
    expect(f(false, at, signIn), isTrue);
    expect(f(true, DateTime(2026, 12, 12, 9), signIn), isFalse);
    expect(f(true, null, signIn), isTrue);
    expect(f(false, at, null), isFalse);
    expect(f(true, at, null), isTrue);
  });

  test('ForceLogoutPersonResult reads the callable result', () {
    final one = ForceLogoutPersonResult.fromData({
      'updated': 1,
      'skipped': 0,
      'matched': false,
    });
    expect(one.singleCopyOnly, isTrue);
    final all = ForceLogoutPersonResult.fromData({
      'updated': 3,
      'skipped': 1,
      'matched': true,
    });
    expect(all.singleCopyOnly, isFalse);
    expect(all.updated, 3);
    expect(all.skipped, 1);
    expect(ForceLogoutPersonResult.fromData(null).singleCopyOnly, isTrue);
  });
}
