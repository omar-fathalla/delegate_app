// TAS-545: a supervisor's approve / reject only decides a request that is
// still pending. The server closes requests after a bind (`cancelled`), and a
// blind update would reopen one as approved with no notification and no end.
import 'package:delegate_app/core/services/device_binding_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

const _delegatePath = 'organizations/o1/companies/c1/delegates/d1';

Future<FakeFirebaseFirestore> _db(String status) async {
  final db = FakeFirebaseFirestore();
  await db.doc(_delegatePath).set({
    'boundDeviceId': 'aid_old',
    'boundDeviceModel': 'Pixel 7',
    'isDeviceLocked': true,
  });
  await db.collection('device_unbind_requests').doc('r1').set({
    'status': status,
    'delegateUid': 'd1',
  });
  return db;
}

Future<void> _approve(FakeFirebaseFirestore db) =>
    DeviceBindingService.approveUnbindRequest(
      requestId: 'r1',
      delegateUid: 'd1',
      organizationUID: 'o1',
      companyUID: 'c1',
      adminUid: 'hr1',
      adminName: 'Fake HR',
      firestore: db,
    );

Future<void> _reject(FakeFirebaseFirestore db) =>
    DeviceBindingService.rejectUnbindRequest(
      requestId: 'r1',
      delegateUid: 'd1',
      adminUid: 'hr1',
      adminName: 'Fake HR',
      firestore: db,
    );

Future<Map<String, dynamic>> _request(FakeFirebaseFirestore db) async =>
    (await db.collection('device_unbind_requests').doc('r1').get()).data()!;

void main() {
  test(
    'a pending request is approved and the mirrored binding cleared',
    () async {
      final db = await _db('pending');
      await _approve(db);
      final r = await _request(db);
      expect(r['status'], 'approved');
      expect(r['notifyByServer'], isTrue);
      expect(
        (await db.doc(_delegatePath).get()).data()!['boundDeviceId'],
        isNull,
      );
    },
  );

  test('a pending request is rejected', () async {
    final db = await _db('pending');
    await _reject(db);
    expect((await _request(db))['status'], 'rejected');
  });

  for (final closed in ['cancelled', 'completed', 'approved', 'rejected']) {
    test('approve on a $closed request: refused, nothing changes', () async {
      final db = await _db(closed);
      await expectLater(
        _approve(db),
        throwsA(
          isA<UnbindRequestClosedException>().having(
            (e) => e.status,
            'status',
            closed,
          ),
        ),
      );
      final r = await _request(db);
      expect(r['status'], closed);
      expect(r.containsKey('notifyByServer'), isFalse);
      // The mirrored binding of the delegate is left alone.
      expect(
        (await db.doc(_delegatePath).get()).data()!['boundDeviceId'],
        'aid_old',
      );
    });

    test('reject on a $closed request: refused, nothing changes', () async {
      final db = await _db(closed);
      await expectLater(
        _reject(db),
        throwsA(isA<UnbindRequestClosedException>()),
      );
      final r = await _request(db);
      expect(r['status'], closed);
      expect(r.containsKey('rejectReason'), isFalse);
    });
  }

  test('a request that is gone is refused too', () async {
    final db = await _db('pending');
    await db.collection('device_unbind_requests').doc('r1').delete();
    await expectLater(
      _approve(db),
      throwsA(
        isA<UnbindRequestClosedException>().having(
          (e) => e.status,
          'status',
          '',
        ),
      ),
    );
  });
}
