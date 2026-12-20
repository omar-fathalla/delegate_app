import 'package:delegate_app/core/utils/receipt_code.dart';
import 'package:delegate_app/features/admin/data/repositories/delegate_subscription_repository_impl.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

/// TAS-921 (code-review on PR #991): reject touches a registry entry only when
/// the request holds it, and any existing entry counts as used.
class _MockStorage extends Mock implements FirebaseStorage {}

DelegateSubscriptionRequest _req(String receiptCode) =>
    DelegateSubscriptionRequest(
      id: 'seed-fake-tas921-r1',
      supervisorUid: 'seed-fake-tas921-sup',
      supervisorName: 'S',
      supervisorPhone: '',
      companyUID: 'seed-fake-tas921-co',
      companyName: 'C',
      organizationUID: 'seed-fake-tas921-org',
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
      paymentMethod: SubscriptionPaymentMethod.branchReceipt,
      subscriptionCycle: '2027_H1',
      cycleStartDate: DateTime(2027, 1, 1),
      cycleEndDate: DateTime(2027, 6, 30, 23, 59, 59),
      fee: 416.67,
      remainingMonths: 5,
      requestType: kRequestTypeNewDelegate,
      createdAt: DateTime(2027, 2, 10),
      paymentStatus: SubscriptionPaymentStatus.pending,
      receiptCode: receiptCode,
    );

/// Rejects request r1 while `used_receipt_codes/12345` is held by [holder],
/// and returns whether the entry still exists.
Future<bool> _rejectAndCheckEntry({
  required String holder,
  String code = '12345',
}) async {
  final db = FakeFirebaseFirestore();
  await db.collection('delegate_requests').doc('seed-fake-tas921-r1').set({
    'status': 'pending',
    'requestType': kRequestTypeNewDelegate,
  });
  await db.collection('used_receipt_codes').doc('12345').set({
    'requestId': holder,
    'status': 'reserved',
  });
  final repo = DelegateSubscriptionRepositoryImpl(
    firestore: db,
    storage: _MockStorage(),
  );
  final r = await repo.rejectSubscriptionRequest(
    request: _req(code),
    reason: 'سبب',
    reviewerUid: 'seed-fake-tech-support',
    reviewerName: 'TS',
  );
  expect(r.isRight(), isTrue);
  return (await db.collection('used_receipt_codes').doc('12345').get()).exists;
}

void main() {
  group('receiptCodeHeldBy', () {
    test('true only for the same request id', () {
      expect(receiptCodeHeldBy({'requestId': 'r1'}, 'r1'), isTrue);
      expect(receiptCodeHeldBy({'requestId': 'r2'}, 'r1'), isFalse);
      expect(receiptCodeHeldBy({'requestId': ''}, ''), isFalse);
      expect(receiptCodeHeldBy({}, 'r1'), isFalse);
      expect(receiptCodeHeldBy(null, 'r1'), isFalse);
    });
  });

  group('rejectSubscriptionRequest', () {
    test('releases the reservation this request holds', () async {
      expect(
        await _rejectAndCheckEntry(holder: 'seed-fake-tas921-r1'),
        isFalse,
      );
    });

    test('a request code in Arabic digits releases the same entry', () async {
      expect(
        await _rejectAndCheckEntry(
          holder: 'seed-fake-tas921-r1',
          code: '١٢٣٤٥',
        ),
        isFalse,
      );
    });

    test('keeps a code another request holds', () async {
      expect(await _rejectAndCheckEntry(holder: 'seed-fake-tas921-r2'), isTrue);
    });
  });

  test(
    'an entry with any status is used (the rules refuse a takeover)',
    () async {
      final db = FakeFirebaseFirestore();
      await db.collection('used_receipt_codes').doc('22222').set({
        'requestId': 'seed-fake-tas921-old',
        'status': 'rejected',
      });
      final repo = DelegateSubscriptionRepositoryImpl(
        firestore: db,
        storage: _MockStorage(),
      );
      final r = await repo.isReceiptCodeUsed(
        '22222',
        companyUID: 'seed-fake-tas921-co',
      );
      expect(r.getOrElse(() => false), isTrue);
    },
  );
}
