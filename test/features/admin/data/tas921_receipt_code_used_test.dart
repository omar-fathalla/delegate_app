import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/admin/data/repositories/delegate_subscription_repository_impl.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

/// TAS-921: the registry `used_receipt_codes` decides for every company, the
/// code is read in one spelling, and a failed read stops the request.
class _MockStorage extends Mock implements FirebaseStorage {}

class _MockFs extends Mock implements FirebaseFirestore {}

class _MockCol extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

class _MockDoc extends Mock
    implements DocumentReference<Map<String, dynamic>> {}

void main() {
  test('a code another company holds is used, in Arabic digits too', () async {
    final fs = FakeFirebaseFirestore();
    await fs.doc('used_receipt_codes/12345').set({
      'companyUID': 'seed-fake-tas921-other-co',
      'requestId': 'seed-fake-tas921-r1',
      'status': 'approved',
    });
    final repo = DelegateSubscriptionRepositoryImpl(
      firestore: fs,
      storage: _MockStorage(),
    );
    final r = await repo.isReceiptCodeUsed(
      '١٢٣٤٥',
      companyUID: 'seed-fake-tas921-co',
    );
    expect(r.getOrElse(() => false), isTrue);
  });

  test('a free code is not used', () async {
    final repo = DelegateSubscriptionRepositoryImpl(
      firestore: FakeFirebaseFirestore(),
      storage: _MockStorage(),
    );
    final r = await repo.isReceiptCodeUsed(
      '54321',
      companyUID: 'seed-fake-tas921-co',
    );
    expect(r.isRight(), isTrue);
    expect(r.getOrElse(() => true), isFalse);
  });

  test('a failed registry read is a failure, never "not used"', () async {
    final fs = _MockFs();
    final col = _MockCol();
    final ref = _MockDoc();
    when(() => fs.collection('used_receipt_codes')).thenReturn(col);
    when(() => col.doc('12345')).thenReturn(ref);
    when(() => ref.get()).thenThrow(
      FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
    );
    final repo = DelegateSubscriptionRepositoryImpl(
      firestore: fs,
      storage: _MockStorage(),
    );
    final r = await repo.isReceiptCodeUsed(
      '12345',
      companyUID: 'seed-fake-tas921-co',
    );
    expect(r.isLeft(), isTrue);
  });
}
