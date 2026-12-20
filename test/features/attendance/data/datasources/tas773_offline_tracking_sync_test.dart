import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_offline_queue.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_remote_data_source.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_server_api.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-773: an offline check-in or check-out that reaches the server also
/// moves the `delegate_tracking` doc, with the time the server kept.
/// Writes the attendance log the way the callable does, so the sync can
/// read the time the server kept.
class _FakeServerApi implements AttendanceServerApi {
  _FakeServerApi(this.db, this.keptAt);

  final FakeFirebaseFirestore db;
  final DateTime keptAt;
  final calls = <String>[];

  @override
  Future<Map<String, dynamic>> checkIn(Map<String, dynamic> data) async {
    calls.add('check_in');
    await db.collection('attendance_logs').doc(data['requestId'] as String).set(
      {'delegateId': 'del_1', 'timestamp': Timestamp.fromDate(keptAt)},
    );
    return {'ok': true, 'already': false};
  }

  @override
  Future<Map<String, dynamic>> checkOut(Map<String, dynamic> data) async {
    calls.add('check_out');
    return {'ok': true, 'already': false};
  }
}

void main() {
  late FakeFirebaseFirestore db;
  late AttendanceRemoteDataSourceImpl source;

  final now = DateTime.now();
  final lastShift = now.subtract(const Duration(hours: 3));
  // The phone's own clock (not trusted) and the time the server kept.
  final captured = now.subtract(const Duration(minutes: 40));
  final serverKept = now.subtract(const Duration(minutes: 20));

  OfflineAttendanceAction checkIn({String id = 'req_1'}) =>
      OfflineAttendanceAction(
        id: id,
        kind: OfflineAttendanceAction.checkInKind,
        delegateId: 'del_1',
        attendanceId: id,
        lat: 30.0,
        lng: 31.0,
        capturedAtMs: captured.millisecondsSinceEpoch,
        timeTrusted: false,
        checkIn: const {
          'organizationId': 'org_1',
          'companyId': 'comp_1',
          'branchId': 'br_c',
          'branchOrganizationUID': 'org_1',
          'branchName': 'فرع ج',
        },
      );

  OfflineAttendanceAction checkOut({String attendanceId = 'req_1'}) =>
      OfflineAttendanceAction(
        id: 'out_1',
        kind: OfflineAttendanceAction.checkOutKind,
        delegateId: 'del_1',
        attendanceId: attendanceId,
        lat: 30.0,
        lng: 31.0,
        capturedAtMs: now.millisecondsSinceEpoch,
        timeTrusted: false,
      );

  DocumentReference<Map<String, dynamic>> doc() =>
      db.collection('delegate_tracking').doc('del_1');

  Map<String, dynamic> lastShiftDoc() => {
    'delegateId': 'del_1',
    'branchId': 'br_a',
    'branchName': 'فرع أ',
    'branchLat': 30.01,
    'branchLng': 31.0,
    'geofenceRadius': 100.0,
    'currentStatus': 'checked_out',
    'checkInTime': Timestamp.fromDate(lastShift),
    'checkOutTime': Timestamp.fromDate(lastShift.add(const Duration(hours: 1))),
    'firstExitedAt': Timestamp.fromDate(lastShift),
    'lastLatitude': 30.01,
    'lastLongitude': 31.0,
    'isTrackingEnabled': false,
    'isMockLocationDetected': true,
  };

  Future<void> serverLog(String id, DateTime at) => db
      .collection('attendance_logs')
      .doc(id)
      .set({'delegateId': 'del_1', 'timestamp': Timestamp.fromDate(at)});

  setUp(() async {
    db = FakeFirebaseFirestore();
    source = AttendanceRemoteDataSourceImpl(firestore: db);
    await db
        .collection('organizations')
        .doc('org_1')
        .collection('branches')
        .doc('br_c')
        .set({
          'name': 'فرع ج',
          'location': {'latitude': 30.0, 'longitude': 31.0},
          'geofenceRadius': 150,
        });
    await doc().set(lastShiftDoc());
  });

  test(
    'a sent check-in moves the doc to its branch with the server\'s time',
    () async {
      await serverLog('req_1', serverKept);
      await source.syncTrackingAfterOfflineCheckIn(checkIn());
      final data = (await doc().get()).data()!;
      expect(data['branchId'], 'br_c');
      expect(data['branchLat'], 30.0);
      expect(data['geofenceRadius'], 150);
      expect(data['currentStatus'], 'inside');
      expect(
        (data['checkInTime'] as Timestamp).toDate(),
        serverKept,
        reason: 'the time the server kept, not the phone\'s',
      );
      expect(data.containsKey('checkOutTime'), isFalse);
      expect(data.containsKey('firstExitedAt'), isFalse);
      // The supervisor's switch and the fake-GPS flag stay (TAS-707, TAS-529).
      expect(data['isTrackingEnabled'], isFalse);
      expect(data['isMockLocationDetected'], isTrue);
      // No old check-in place as the last position, and no breadcrumb.
      expect(data['lastLatitude'], 30.01);
      expect((await doc().collection('breadcrumbs').get()).docs, isEmpty);
    },
  );

  test(
    'a check-in and its check-out sent together leave it checked out',
    () async {
      await serverLog('req_1', serverKept);
      await source.syncTrackingAfterOfflineCheckIn(checkIn());
      await source.syncTrackingAfterOfflineCheckOut(checkOut());
      final data = (await doc().get()).data()!;
      expect(data['currentStatus'], 'checked_out');
      expect(data['isOnline'], isFalse);
      expect(data['checkOutTime'], isA<Timestamp>());
    },
  );

  test('a refused check-in (no server log) leaves the doc alone', () async {
    await source.syncTrackingAfterOfflineCheckIn(checkIn());
    expect((await doc().get()).data(), lastShiftDoc());
  });

  test('a retry of a check-in already on the doc changes nothing', () async {
    await serverLog('req_1', serverKept);
    await source.syncTrackingAfterOfflineCheckIn(checkIn());
    await doc().update({'currentStatus': 'outside'});
    final before = (await doc().get()).data();
    await source.syncTrackingAfterOfflineCheckIn(checkIn());
    expect((await doc().get()).data(), before);
  });

  test('a doc already on a newer shift is left alone', () async {
    await serverLog('req_1', lastShift.subtract(const Duration(hours: 1)));
    await source.syncTrackingAfterOfflineCheckIn(checkIn());
    expect((await doc().get()).data(), lastShiftDoc());
  });

  test('a check-in past its auto-close is not opened again', () async {
    await serverLog('req_1', now.subtract(const Duration(hours: 13)));
    await doc().set({
      ...lastShiftDoc(),
      'checkInTime': Timestamp.fromDate(
        now.subtract(const Duration(hours: 20)),
      ),
    });
    final before = (await doc().get()).data();
    await source.syncTrackingAfterOfflineCheckIn(checkIn());
    expect((await doc().get()).data(), before);
  });

  test('a check-out of another shift does not close the doc', () async {
    // The doc holds an online shift; the queued check-out is an older one.
    await doc().set({
      ...lastShiftDoc(),
      'currentStatus': 'inside',
      'checkInTime': Timestamp.fromDate(serverKept),
      'checkOutTime': FieldValue.delete(),
    });
    await serverLog('old_req', lastShift);
    await source.syncTrackingAfterOfflineCheckOut(
      checkOut(attendanceId: 'old_req'),
    );
    expect((await doc().get()).data()!['currentStatus'], 'inside');
  });

  test('a check-out of the shift on the doc closes it', () async {
    await doc().set({
      ...lastShiftDoc(),
      'currentStatus': 'inside',
      'checkInTime': Timestamp.fromDate(serverKept),
      'checkOutTime': FieldValue.delete(),
    });
    await serverLog('req_1', serverKept);
    await source.syncTrackingAfterOfflineCheckOut(checkOut());
    expect((await doc().get()).data()!['currentStatus'], 'checked_out');
  });

  test(
    'sending the queue (check-in then check-out) updates the doc in order',
    () async {
      final api = _FakeServerApi(db, serverKept);
      source = AttendanceRemoteDataSourceImpl(firestore: db, serverApi: api);
      await source.sendOfflineAction(checkIn());
      expect((await doc().get()).data()!['branchId'], 'br_c');
      expect((await doc().get()).data()!['currentStatus'], 'inside');
      await source.sendOfflineAction(checkOut());
      expect(api.calls, ['check_in', 'check_out']);
      expect((await doc().get()).data()!['currentStatus'], 'checked_out');
    },
  );
}
