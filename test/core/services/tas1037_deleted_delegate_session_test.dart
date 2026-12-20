// TAS-1037: a delegate deleted from every chain while signed in (with
// «تذكرني») kept using the app until the ID token expired: the live
// listener ignored a deleted doc, and checkSessionStatus returned valid
// when the doc was gone. The server decides "the person is gone" by
// counting live copies, so the app does the same: same company copy stays,
// other company = moved, none = removed, lookup failure = token refresh.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/core/services/firestore_session_subscriptions.dart';
import 'package:delegate_app/core/services/session_management_service.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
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
  phoneNumber: '01000000018',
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

const _own = 'organizations/o1/companies/c1/delegates/d1';

/// Collection reads work; every collection-group lookup fails (rules,
/// timeout, offline).
class _LookupFailsFirestore extends Fake implements FirebaseFirestore {
  _LookupFailsFirestore(this.inner);
  final FakeFirebaseFirestore inner;

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      inner.collection(path);

  @override
  Query<Map<String, dynamic>> collectionGroup(String collectionPath) =>
      throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
}

void main() {
  var tokenChecks = 0;
  Future<SessionVerificationResult> check(
    FirebaseFirestore fs, {
    bool revoked = false,
  }) {
    return SessionManagementService.checkSessionStatus(
      delegate: _delegate(),
      firestore: fs,
      tokenRevoked: () async {
        tokenChecks++;
        return revoked;
      },
    );
  }

  setUp(() => tokenChecks = 0);

  group('checkSessionStatus when the delegate doc is gone on the server', () {
    test('no live copy and the server revoked the session: removed', () async {
      final fs = FakeFirebaseFirestore();
      final r = await check(fs, revoked: true);
      expect(r.isValid, isFalse);
      expect(r.messageKind, DelegateMessage.removed);
      expect(r.reason, SessionManagementService.removedMessage);
      expect(r.companyChanged, isFalse);
      expect(tokenChecks, 1);
    });

    test('no live copy seen but the server has not revoked: stays', () async {
      // A copy this app cannot find (or the trigger has not run yet): the
      // server's verdict wins, no false sign-out.
      final r = await check(FakeFirebaseFirestore());
      expect(r.isValid, isTrue);
      expect(tokenChecks, 1);
    });

    test('a live copy in another chain of the same company: stays', () async {
      final fs = FakeFirebaseFirestore();
      await fs.doc('organizations/o2/companies/c1/delegates/d1').set({
        'phoneNumber': '01000000018',
        'companyUID': 'c1',
        'status': 'active',
      });
      final r = await check(fs);
      expect(r.isValid, isTrue);
    });

    test(
      'the same-company copy found by the legacy phone field: stays',
      () async {
        final fs = FakeFirebaseFirestore();
        await fs.doc('organizations/o3/companies/c1/delegates/x9').set({
          'phone': '01000000018',
          'status': 'approved',
        });
        final r = await check(fs);
        expect(r.isValid, isTrue);
      },
    );

    test('the same-company copy found by uid only: stays', () async {
      final fs = FakeFirebaseFirestore();
      await fs.doc('organizations/o3/companies/c1/delegates/d1').set({
        'uid': 'd1',
        'status': 'active',
      });
      final r = await check(fs);
      expect(r.isValid, isTrue);
    });

    test('live copies only in another company: the move message', () async {
      final fs = FakeFirebaseFirestore();
      await fs.doc('organizations/o1/companies/c2/delegates/d7').set({
        'phoneNumber': '01000000018',
        'companyUID': 'c2',
        'companyName': 'New Co',
        'status': 'active',
      });
      final r = await check(fs);
      expect(r.isValid, isFalse);
      expect(r.companyChanged, isTrue);
      expect(r.newCompanyUID, 'c2');
      expect(r.messageKind, isNot(DelegateMessage.removed));
    });

    test('a deleted-status copy does not count as live', () async {
      final fs = FakeFirebaseFirestore();
      await fs.doc('organizations/o2/companies/c1/delegates/d1').set({
        'phoneNumber': '01000000018',
        'status': 'deleted',
      });
      final r = await check(fs, revoked: true);
      expect(r.isValid, isFalse);
      expect(r.messageKind, DelegateMessage.removed);
    });

    test('a doc outside a chain company does not count as live', () async {
      final fs = FakeFirebaseFirestore();
      await fs.doc('delegates/d1').set({
        'phoneNumber': '01000000018',
        'status': 'active',
      });
      final r = await check(fs, revoked: true);
      expect(r.messageKind, DelegateMessage.removed);
    });

    test('lookups fail and the token refresh is refused: removed', () async {
      final r = await check(
        _LookupFailsFirestore(FakeFirebaseFirestore()),
        revoked: true,
      );
      expect(r.isValid, isFalse);
      expect(r.messageKind, DelegateMessage.removed);
      expect(tokenChecks, 1);
    });

    test('lookups fail and the token still refreshes: stays', () async {
      final r = await check(
        _LookupFailsFirestore(FakeFirebaseFirestore()),
        revoked: false,
      );
      expect(r.isValid, isTrue);
      expect(tokenChecks, 1);
    });

    test('the doc still exists: valid, no token refresh', () async {
      final fs = FakeFirebaseFirestore();
      await fs.doc(_own).set({
        'status': 'active',
        'phoneNumber': '01000000018',
      });
      final r = await check(fs);
      expect(r.isValid, isTrue);
      expect(tokenChecks, 0);
    });
  });

  group('classifyDelegateSnapshot', () {
    test('missing from the cache only is not a deletion', () {
      expect(
        SessionManagementService.classifyDelegateSnapshot(
          exists: false,
          isFromCache: true,
        ),
        DelegateDocChange.none,
      );
    });

    test('missing on the server is reported', () {
      expect(
        SessionManagementService.classifyDelegateSnapshot(
          exists: false,
          isFromCache: false,
        ),
        DelegateDocChange.missing,
      );
    });

    test('a held doc is held, an active one is nothing', () {
      expect(
        SessionManagementService.classifyDelegateSnapshot(
          exists: true,
          isFromCache: false,
          data: {'status': 'suspended'},
        ),
        DelegateDocChange.held,
      );
      expect(
        SessionManagementService.classifyDelegateSnapshot(
          exists: true,
          isFromCache: false,
          data: {'status': 'active'},
        ),
        DelegateDocChange.none,
      );
    });
  });

  group('watchDelegateStatus', () {
    tearDown(() => FirestoreSessionSubscriptions.instance.debugReset());

    test('deleting the watched doc calls onMissing, not onHeld', () async {
      final fs = FakeFirebaseFirestore();
      await fs.doc(_own).set({'status': 'active'});
      var missing = 0;
      var held = 0;
      SessionManagementService.watchDelegateStatus(
        delegate: _delegate(),
        firestore: fs,
        onHeld: (_, _) => held++,
        onMissing: () => missing++,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(missing, 0);
      await fs.doc(_own).delete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(missing, 1);
      expect(held, 0);
    });
  });

  group('tokenRevokedBy', () {
    test('a revoked refresh token signs out', () async {
      for (final code in SessionManagementService.revokedAuthCodes) {
        expect(
          await SessionManagementService.tokenRevokedBy(
            () async => throw FirebaseAuthException(code: code),
          ),
          isTrue,
          reason: code,
        );
      }
    });

    test(
      'an unknown refusal counts only when the SDK dropped the user',
      () async {
        Future<Object?> refuse() async =>
            throw FirebaseAuthException(code: 'unknown');
        expect(
          await SessionManagementService.tokenRevokedBy(
            refuse,
            signedOutAfter: () => true,
          ),
          isTrue,
        );
        expect(
          await SessionManagementService.tokenRevokedBy(
            refuse,
            signedOutAfter: () => false,
          ),
          isFalse,
        );
      },
    );

    test('a timeout keeps the session even if the user is gone', () async {
      expect(
        await SessionManagementService.tokenRevokedBy(
          () async => throw TimeoutException('slow'),
          signedOutAfter: () => true,
        ),
        isFalse,
      );
    });

    test('network errors, timeouts and success keep the session', () async {
      expect(
        await SessionManagementService.tokenRevokedBy(
          () async =>
              throw FirebaseAuthException(code: 'network-request-failed'),
        ),
        isFalse,
      );
      expect(
        await SessionManagementService.tokenRevokedBy(
          () async => throw TimeoutException('slow'),
        ),
        isFalse,
      );
      expect(
        await SessionManagementService.tokenRevokedBy(() async => 'token'),
        isFalse,
      );
    });
  });

  for (final code in const ['ar', 'en']) {
    test(
      'removed words in $code: own title and body, not «account on hold»',
      () async {
        final l = await AppLocalizations.delegate.load(Locale(code));
        final t = delegateMessageText(l, DelegateMessage.removed);
        expect(t.title, l.delegateMsgRemovedTitle);
        expect(t.title, isNot(l.delegateMsgAccountStoppedTitle));
        expect(t.body, l.delegateMsgRemovedBody);
        expect(t.actions, isNotEmpty);
      },
    );
  }
}
