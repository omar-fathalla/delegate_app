import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/constants.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_remote_data_source.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_server_api.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// The server callable: writes the check-in record the way the real one does.
class _FakeServer implements AttendanceServerApi {
  _FakeServer(this.fs);

  final FakeFirebaseFirestore fs;

  @override
  Future<Map<String, dynamic>> checkIn(Map<String, dynamic> data) async {
    await fs
        .collection(kAttendanceCollection)
        .doc(data['requestId'] as String)
        .set({
          'delegateId': 'del_1',
          'type': 'check_in',
          'organizationId': data['organizationId'],
          'companyId': data['companyId'],
          'branchId': data['branchId'],
          'timestamp': Timestamp.now(),
          'location': {'latitude': data['lat'], 'longitude': data['lng']},
          'branchName': data['branchName'],
          'source': 'server',
        });
    return {'ok': true, 'attendanceId': data['requestId']};
  }

  @override
  Future<Map<String, dynamic>> checkOut(Map<String, dynamic> data) async => {
    'ok': true,
  };
}

/// TAS-846: on production a delegate checked in online at another branch
/// and her supervisor got two «confirmed exit» alerts within two seconds.
/// The tracking doc still held `firstExitedAt` from a shift two days before,
/// so the 3-minute grace had "passed" on the first point outside the zone.
/// An online check-in starts a new shift: it must clear that timer, as the
/// offline path already does (TAS-773).
void main() {
  late FakeFirebaseFirestore db;

  DocumentReference<Map<String, dynamic>> doc() =>
      db.collection('delegate_tracking').doc('del_1');

  setUpAll(() => initializeDateFormatting('ar'));

  setUp(() async {
    db = FakeFirebaseFirestore();
    // The new shift's branch.
    await db
        .collection('organizations')
        .doc('org_1')
        .collection('branches')
        .doc('br_new')
        .set({
          'name': 'al-nasr',
          'location': {'latitude': 30.0, 'longitude': 31.0},
          'geofenceRadius': 150,
        });
    // The last shift, two days ago at another branch: it left the zone once
    // and a breach was recorded, then it was checked out.
    final old = DateTime.now().subtract(const Duration(days: 2));
    await doc().set({
      'delegateId': 'del_1',
      'delegateName': 'دنيا',
      'delegatePhone': '01000000000',
      'companyId': 'comp_1',
      'companyUID': 'comp_1',
      'organizationId': 'org_1',
      'organizationUID': 'org_1',
      'branchId': 'br_old',
      'branchName': 'سبينس - جليم',
      'branchLat': 30.03,
      'branchLng': 31.0,
      'geofenceRadius': 300,
      'isTrackingEnabled': true,
      'isMockLocationDetected': false,
      'isOnline': true,
      'offlineBreadcrumbsCount': 0,
      'currentStatus': 'checked_out',
      'currentDistanceMeters': 400,
      'checkInTime': Timestamp.fromDate(old),
      'checkOutTime': Timestamp.fromDate(old.add(const Duration(hours: 8))),
      'firstExitedAt': Timestamp.fromDate(old.add(const Duration(hours: 6))),
      'lastBreachAt': Timestamp.fromDate(old.add(const Duration(hours: 6))),
      'lastUpdated': Timestamp.fromDate(old.add(const Duration(hours: 8))),
    });
  });

  Future<Map<String, dynamic>> checkInOnlineAtNewBranch() async {
    final ds = AttendanceRemoteDataSourceImpl(
      firestore: db,
      serverApi: _FakeServer(db),
    );
    await ds.checkIn(
      'del_1',
      30.0,
      31.0,
      companyId: 'comp_1',
      organizationId: 'org_1',
      deviceInfo: 'device1',
      branchName: 'al-nasr',
      branchId: 'br_new',
    );
    // The tracking sync runs unawaited after the check-in returns.
    for (var i = 0; i < 100; i++) {
      final data = (await doc().get()).data()!;
      if (data['branchId'] == 'br_new') return data;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    fail('the online check-in never moved the tracking doc');
  }

  test('an online check-in clears the last shift\'s exit timer', () async {
    final data = await checkInOnlineAtNewBranch();
    expect(data['checkOutTime'], isNull);
    expect(
      data.containsKey('firstExitedAt'),
      isFalse,
      reason: 'the grace timer of a shift two days ago must not carry over',
    );
  });

  test(
    'the first point just outside the new branch starts the grace, no alert',
    () async {
      final data = await checkInOnlineAtNewBranch();
      final shift = (data['checkInTime'] as Timestamp).toDate();
      final service = DelegateTrackingService(
        firestore: db,
        auth: MockFirebaseAuth(
          signedIn: true,
          mockUser: MockUser(uid: 'del_1'),
        ),
      );

      // About 280 m from the branch: outside its 150 + 50 m zone.
      await service.updateLocationAndCheckGeofence(
        delegateId: 'del_1',
        currentLat: 30.0025,
        currentLng: 31.0,
        isMocked: false,
        shiftCheckInTime: shift,
      );

      final breaches = await db
          .collection('notifications')
          .where('type', isEqualTo: 'geofence_breach')
          .get();
      expect(
        breaches.docs,
        isEmpty,
        reason: 'a breach is only confirmed after 3 minutes outside',
      );
      final after = (await doc().get()).data()!;
      expect(after['currentStatus'], 'outside');
      final exit = (after['firstExitedAt'] as Timestamp).toDate();
      expect(
        exit.isBefore(shift),
        isFalse,
        reason: 'the grace starts at this point, in this shift',
      );
    },
  );
}
