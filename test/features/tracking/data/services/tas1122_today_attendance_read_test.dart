// TAS-1122: opening live tracking reads today's attendance only.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  late FakeFirebaseFirestore db;
  late DelegateTrackingService service;

  setUpAll(() => initializeDateFormatting('ar'));

  setUp(() async {
    db = FakeFirebaseFirestore();
    service = DelegateTrackingService(
      firestore: db,
      auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'staff1')),
    );
    await db.collection('branches').doc('b1').set({
      'branchName': 'فرع المعادي',
      'latitude': 30.5,
      'longitude': 31.5,
      'geofenceRadius': 120,
    });
  });

  Future<void> checkIn(
    String delegate,
    DateTime at, {
    String company = 'c1',
    String org = 'o1',
  }) => db.collection('attendance_logs').add({
    'type': 'check_in',
    'delegateId': delegate,
    'delegateName': 'مندوب $delegate',
    'delegatePhone': '01000000000',
    'delegatePhoto': 'https://example.com/p.jpg',
    'companyId': company,
    'organizationId': org,
    'branchName': 'فرع المعادي',
    'timestamp': Timestamp.fromDate(at),
  });

  Future<Map<String, Map<String, dynamic>>> sessions() async => {
    for (final d in (await db.collection('delegate_tracking').get()).docs)
      d.id: d.data(),
  };

  test('company: only its own check-ins of today get a session', () async {
    final now = DateTime.now();
    await checkIn('today', now);
    await checkIn('old', now.subtract(const Duration(days: 3)));
    await checkIn('other', now, company: 'c2');

    await service.populateTodayAttendanceToTracking(
      companyId: 'c1',
      organizationId: 'o1',
    );

    final got = await sessions();
    expect(got.keys, ['today']);
    expect(got['today']!['branchId'], 'b1');
    expect(got['today']!['branchLat'], 30.5);
  });

  test('chain admin (no company): every company of the chain', () async {
    final now = DateTime.now();
    await checkIn('a', now);
    await checkIn('b', now, company: 'c2');
    await checkIn('x', now, company: 'c3', org: 'o2');

    await service.populateTodayAttendanceToTracking(
      companyId: '',
      organizationId: 'o1',
    );

    expect((await sessions()).keys, unorderedEquals(['a', 'b']));
  });

  test('a refresh sees a branch moved by someone else', () async {
    Future<void> refresh() => service.populateTodayAttendanceToTracking(
      companyId: 'c1',
      organizationId: 'o1',
    );
    await checkIn('first', DateTime.now());
    await refresh();
    await db.collection('branches').doc('b1').update({'latitude': 30.9});
    await checkIn('second', DateTime.now());
    await refresh();
    final got = await sessions();
    expect(got['first']!['branchLat'], 30.5);
    expect(got['second']!['branchLat'], 30.9);
  });
}
