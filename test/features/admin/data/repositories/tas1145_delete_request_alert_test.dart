// TAS-1145: one alert per role for a delete request, and an alert that the
// server refuses does not report the saved request as failed.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/admin/data/repositories/delegate_subscription_repository_impl.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Storage extends Mock implements FirebaseStorage {}

class _Batch extends Mock implements WriteBatch {}

class _RefusedAlerts extends FakeFirebaseFirestore {
  @override
  WriteBatch batch() {
    final batch = _Batch();
    when(batch.commit).thenThrow(
      FirebaseException(plugin: 'firestore', code: 'permission-denied'),
    );
    return batch;
  }
}

final _delegate = Delegate(
  uid: 'd1',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Delegate',
  fullName: 'Fake Delegate',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000001',
  gender: DelegateGender.male,
  position: DelegatePosition.values.first,
  birthDate: DateTime(1990),
  organizationUID: 'org1',
  organizationName: 'Org',
  companyUID: 'co1',
  companyName: 'Co',
  status: DelegateStatus.approved,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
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
  email: '',
);

void main() {
  Future<bool> submit(FirebaseFirestore db) async =>
      (await DelegateSubscriptionRepositoryImpl(
            firestore: db,
            storage: _Storage(),
          ).submitDeleteDelegateRequest(
            supervisorUid: 's1',
            supervisorName: 'Fake Supervisor',
            supervisorPhone: '01000000002',
            delegate: _delegate,
            reason: 'left',
          ))
          .isRight();

  test('one alert for super admins and one for technical support', () async {
    final db = FakeFirebaseFirestore();
    expect(await submit(db), isTrue);
    final alerts = (await db.collection('notifications').get()).docs;
    expect([
      for (final a in alerts) a.data()['delegateUid'],
    ], unorderedEquals(['super-admin', 'technicalSupport']));
    final request = (await db.collection('delegate_requests').get()).docs;
    expect(alerts.first.data()['requestId'], request.single.id);
  });

  test('refused alerts: the request is still reported as sent', () async {
    final db = _RefusedAlerts();
    expect(await submit(db), isTrue);
    expect((await db.collection('delegate_requests').get()).docs, hasLength(1));
  });
}
