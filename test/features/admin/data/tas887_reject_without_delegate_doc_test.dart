import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/admin/data/repositories/delegate_subscription_repository_impl.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

/// TAS-887: rejecting a new-delegate request that has no delegate doc. The
/// rules answer an update on a missing doc with permission-denied, so the old
/// "update and catch not-found" reported «فشل رفض الطلب» after the request was
/// already rejected, and skipped the notification and the receipt release.

class _MockStorage extends Mock implements FirebaseStorage {}

class _MockFs extends Mock implements FirebaseFirestore {}

class _MockCol extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

class _MockDoc extends Mock
    implements DocumentReference<Map<String, dynamic>> {}

class _MockSnap extends Mock
    implements DocumentSnapshot<Map<String, dynamic>> {}

const _delegatePath =
    'organizations/seed-fake-tas887-o1/companies/seed-fake-tas887-c1/'
    'delegates/seed-fake-tas887-r1';

/// A firestore whose delegate doc [exists] or not, and whose update on it is
/// refused with permission-denied (what the real rules do on a missing doc).
({_MockFs fs, _MockDoc delegate}) _mockFirestore({required bool exists}) {
  final fs = _MockFs();
  final orgs = _MockCol();
  final org = _MockDoc();
  final companies = _MockCol();
  final company = _MockDoc();
  final delegates = _MockCol();
  final delegate = _MockDoc();
  final snap = _MockSnap();
  when(() => fs.collection('organizations')).thenReturn(orgs);
  when(() => orgs.doc('seed-fake-tas887-o1')).thenReturn(org);
  when(() => org.collection('companies')).thenReturn(companies);
  when(() => companies.doc('seed-fake-tas887-c1')).thenReturn(company);
  when(() => company.collection('delegates')).thenReturn(delegates);
  when(() => delegates.doc('seed-fake-tas887-r1')).thenReturn(delegate);
  when(() => delegate.get(any())).thenAnswer((_) async => snap);
  when(() => snap.exists).thenReturn(exists);
  when(() => delegate.update(any())).thenThrow(
    FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
  );
  return (fs: fs, delegate: delegate);
}

DelegateSubscriptionRequest _req() => DelegateSubscriptionRequest(
  id: 'seed-fake-tas887-r1',
  supervisorUid: 'seed-fake-tas887-sup',
  supervisorName: 'S',
  supervisorPhone: '',
  companyUID: 'seed-fake-tas887-c1',
  companyName: 'C',
  organizationUID: 'seed-fake-tas887-o1',
  organizationName: 'O',
  firstName: 'a',
  secondName: 'b',
  thirdName: 'c',
  fullName: 'a b c',
  phoneNumber: '010',
  nationalId: '',
  profileImageUrl: '',
  nationalIdFrontUrl: '',
  nationalIdBackUrl: '',
  paymentMethod: SubscriptionPaymentMethod.paymob,
  subscriptionCycle: '2027_H1',
  cycleStartDate: DateTime(2027, 1, 1),
  cycleEndDate: DateTime(2027, 6, 30, 23, 59, 59),
  fee: 416.67,
  remainingMonths: 5,
  requestType: kRequestTypeNewDelegate,
  createdAt: DateTime(2027, 2, 10),
  paymentStatus: SubscriptionPaymentStatus.pending,
  receiptCode: 'TAS887-RC1',
);

void main() {
  setUpAll(() {
    registerFallbackValue(<Object, Object?>{});
    registerFallbackValue(const GetOptions());
    // Installs the fake FieldValue factory before the mock tests build a
    // FieldValue (otherwise the method-channel one is cached).
    FakeFirebaseFirestore();
  });

  group('markRejectedDelegateDocIfExists', () {
    test('missing doc: no update at all, returns false', () async {
      final m = _mockFirestore(exists: false);
      final updated = await markRejectedDelegateDocIfExists(
        firestore: m.fs,
        organizationUID: 'seed-fake-tas887-o1',
        companyUID: 'seed-fake-tas887-c1',
        docId: 'seed-fake-tas887-r1',
        reason: 'x',
      );
      expect(updated, isFalse);
      verifyNever(() => m.delegate.update(any()));
    });

    test(
      'doc deleted between the read and the update: false, no error',
      () async {
        final m = _mockFirestore(exists: true);
        when(() => m.delegate.update(any())).thenThrow(
          FirebaseException(plugin: 'cloud_firestore', code: 'not-found'),
        );
        expect(
          await markRejectedDelegateDocIfExists(
            firestore: m.fs,
            organizationUID: 'seed-fake-tas887-o1',
            companyUID: 'seed-fake-tas887-c1',
            docId: 'seed-fake-tas887-r1',
            reason: 'x',
          ),
          isFalse,
        );
      },
    );

    test(
      'existing doc whose update is refused: the error is not hidden',
      () async {
        final m = _mockFirestore(exists: true);
        await expectLater(
          markRejectedDelegateDocIfExists(
            firestore: m.fs,
            organizationUID: 'seed-fake-tas887-o1',
            companyUID: 'seed-fake-tas887-c1',
            docId: 'seed-fake-tas887-r1',
            reason: 'x',
          ),
          throwsA(isA<FirebaseException>()),
        );
      },
    );
  });

  // The flow tests below cover the whole rejection (notification, receipt,
  // no stub). The permission-denied regression itself is pinned by the mocked
  // tests above: fake_cloud_firestore cannot refuse an update with a
  // FirebaseException.
  group('rejectSubscriptionRequest', () {
    test('no delegate doc: Right, notification sent, receipt released, '
        'no stub created', () async {
      final db = FakeFirebaseFirestore();
      await db.collection('delegate_requests').doc('seed-fake-tas887-r1').set({
        'status': 'pending',
        'requestType': kRequestTypeNewDelegate,
      });
      await db.collection('used_receipt_codes').doc('TAS887-RC1').set({
        'requestId': 'seed-fake-tas887-r1',
      });
      final repo = DelegateSubscriptionRepositoryImpl(
        firestore: db,
        storage: _MockStorage(),
      );

      final result = await repo.rejectSubscriptionRequest(
        request: _req(),
        reason: 'الصورة غير واضحة',
        reviewerUid: 'seed-fake-tech-support',
        reviewerName: 'TS',
      );

      expect(result.isRight(), isTrue);
      final r =
          (await db
                  .collection('delegate_requests')
                  .doc('seed-fake-tas887-r1')
                  .get())
              .data()!;
      expect(r['status'], 'rejected');
      expect(r['rejectionReason'], 'الصورة غير واضحة');
      final notes = await db
          .collection('notifications')
          .where('delegateUid', isEqualTo: 'seed-fake-tas887-sup')
          .get();
      expect(notes.docs, hasLength(1));
      expect(notes.docs.single['type'], 'subscription_rejected');
      expect(
        (await db.collection('used_receipt_codes').doc('TAS887-RC1').get())
            .exists,
        isFalse,
      );
      expect((await db.doc(_delegatePath).get()).exists, isFalse);
    });

    test('pending stub: still marked rejected as before', () async {
      final db = FakeFirebaseFirestore();
      await db.collection('delegate_requests').doc('seed-fake-tas887-r1').set({
        'status': 'pending',
      });
      await db.doc(_delegatePath).set({'status': 'pending', 'firstName': 'أ'});
      final repo = DelegateSubscriptionRepositoryImpl(
        firestore: db,
        storage: _MockStorage(),
      );
      final result = await repo.rejectSubscriptionRequest(
        request: _req(),
        reason: 'سبب',
        reviewerUid: 'seed-fake-tech-support',
        reviewerName: 'TS',
      );
      expect(result.isRight(), isTrue);
      final d = (await db.doc(_delegatePath).get()).data()!;
      expect(d['status'], 'rejected');
      expect(d['statusReason'], 'سبب');
      expect(d['firstName'], 'أ');
    });
  });
}
