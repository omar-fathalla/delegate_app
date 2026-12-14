// TAS-860: deleting a delegate from the profile screen never reads or deletes
// delegate_requests. onDelegateLinkDeleted closes them (cancel or mark), so
// paid and approved requests keep their refund / billing record.
import 'dart:io';

import 'package:delegate_app/features/profile/data/delete_delegate_records.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const superAdmin = DelegateDeleteCaller(role: UserRole.superAdmin);
  late FakeFirebaseFirestore db;
  const uid = 'seed-fake-tas860-d1';
  const co = 'seed-fake-tas860-co';
  String copy(String org, String company, String id) =>
      'organizations/$org/companies/$company/delegates/$id';

  setUp(() async {
    db = FakeFirebaseFirestore();
    for (final org in ['chain-a', 'chain-b']) {
      await db.doc('organizations/$org').set({'name': org});
    }
    await db.doc(copy('chain-a', co, uid)).set({
      'uid': uid,
      'nationalityID': '29001010108601',
      'phoneNumber': '01500086001',
    });
    await db.doc(copy('chain-b', co, uid)).set({'uid': uid});
    await db.doc('users/$uid').set({'role': 'delegate'});
    await db.doc('notifications/n1').set({'requestId': uid});
    // Every shape the old step 3 deleted: by doc id, by national ID, by phone,
    // paid and approved ones included.
    await db.doc('delegate_requests/$uid').set({
      'requestType': 'new_delegate',
      'status': 'approved',
      'paymentStatus': 'paid',
      'companyUID': co,
    });
    await db.doc('delegate_requests/by-nid').set({
      'status': 'pending',
      'paymentStatus': 'paid',
      'companyUID': co,
      'nationalId': '29001010108601',
    });
    await db.doc('delegate_requests/by-phone').set({
      'status': 'pending',
      'companyUID': co,
      'phoneNumber': '01500086001',
    });
  });

  test(
    'deletes the copies, users doc and notifications, never a request',
    () async {
      await deleteDelegateRecords(
        db,
        uid: uid,
        companyUID: co,
        caller: superAdmin,
      );

      expect((await db.doc(copy('chain-a', co, uid)).get()).exists, isFalse);
      expect((await db.doc(copy('chain-b', co, uid)).get()).exists, isFalse);
      expect((await db.doc('users/$uid').get()).exists, isFalse);
      expect((await db.doc('notifications/n1').get()).exists, isFalse);

      final requests = await db.collection('delegate_requests').get();
      expect(requests.docs.map((d) => d.id).toSet(), {
        uid,
        'by-nid',
        'by-phone',
      });
      final own = await db.doc('delegate_requests/$uid').get();
      expect(own.data()!['status'], 'approved');
      expect(own.data()!['paymentStatus'], 'paid');
    },
  );

  test('a staff users doc is kept', () async {
    await db.doc('users/$uid').set({'role': 'hr'});
    await deleteDelegateRecords(
      db,
      uid: uid,
      companyUID: co,
      caller: superAdmin,
    );
    expect((await db.doc('users/$uid').get()).exists, isTrue);
  });

  test('the profile delete path does not touch delegate_requests', () {
    final src = File(
      'lib/features/profile/presentation/pages/profile_screen.dart',
    ).readAsStringSync();
    final start = src.indexOf('Future<void> _confirmAndDeleteDelegate(');
    expect(start, greaterThan(0));
    final end = src.indexOf('// ─── Tab 2', start);
    expect(end, greaterThan(start));
    final body = src.substring(start, end);
    expect(body, contains('deleteDelegateRecords('));
    expect(body, isNot(contains('delegate_requests')));
  });
}
