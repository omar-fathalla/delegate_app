import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_offline_queue.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_remote_data_source.dart';
import 'package:delegate_app/features/attendance/domain/entities/attendance.dart';
import 'package:delegate_app/features/attendance/presentation/shift_tracking_keeper.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_engine.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:delegate_app/features/tracking/domain/utils/shift_closed_on_server.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/date_symbol_data_local.dart';

class _Geo extends GeolocatorPlatform {
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      const Stream<Position>.empty();

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) =>
      Completer<Position>().future;
}

class _FlakyDb extends FakeFirebaseFirestore {
  bool failTransaction = false;

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) {
    if (failTransaction) throw StateError('transaction failed');
    return super.runTransaction(
      transactionHandler,
      timeout: timeout,
      maxAttempts: maxAttempts,
    );
  }
}

/// TAS-784: the open shift's log, read from the server, moves a tracking
/// doc left on the last shift (a tracking write failed after an offline
/// check-in) to this shift.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FlakyDb db;
  late AttendanceRemoteDataSourceImpl source;

  final now = DateTime.now();
  final lastShift = now.subtract(const Duration(hours: 20));
  final serverKept = now.subtract(const Duration(minutes: 40));

  DocumentReference<Map<String, dynamic>> doc() =>
      db.collection('delegate_tracking').doc('del_1');

  Map<String, dynamic> lastShiftDoc() => {
    'delegateId': 'del_1',
    'companyId': 'comp_old',
    'companyUID': 'comp_old',
    'branchId': 'br_a',
    'branchName': 'فرع أ',
    'branchLat': 30.5,
    'branchLng': 31.5,
    'geofenceRadius': 100.0,
    'currentStatus': 'checked_out',
    'checkInTime': Timestamp.fromDate(lastShift),
    'checkOutTime': Timestamp.fromDate(lastShift.add(const Duration(hours: 8))),
    'isTrackingEnabled': false,
    'isMockLocationDetected': true,
  };

  Future<void> log(Map<String, dynamic> extra, {String id = 'req_1'}) =>
      db.collection('attendance_logs').doc(id).set({
        'delegateId': 'del_1',
        'type': 'check_in',
        'timestamp': Timestamp.fromDate(serverKept),
        'companyId': 'comp_1',
        'organizationId': 'org_1',
        'branchId': 'br_c',
        'branchOrganizationUID': 'org_1',
        'branchName': 'فرع ج',
        'location': {'latitude': 30.0, 'longitude': 31.0},
        ...extra,
      });

  Future<DateTime?> repair({String id = 'req_1'}) =>
      source.repairTrackingForOpenShift(delegateId: 'del_1', attendanceId: id);

  setUpAll(() => initializeDateFormatting('ar'));

  setUp(() async {
    db = _FlakyDb();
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

  test('a doc on the last shift moves to the open one, with its company, '
      "branch and the server's time; switch and fake-GPS flag kept", () async {
    await log({});
    final t = await repair();
    expect(t!.isAtSameMomentAs(serverKept), isTrue);
    final d = (await doc().get()).data()!;
    expect(
      (d['checkInTime'] as Timestamp).toDate().isAtSameMomentAs(serverKept),
      isTrue,
    );
    expect(d['companyId'], 'comp_1');
    expect(d['companyUID'], 'comp_1');
    expect(d['branchId'], 'br_c');
    expect(d['currentStatus'], 'inside');
    expect(d.containsKey('checkOutTime'), isFalse);
    expect(d['isTrackingEnabled'], isFalse);
    expect(d['isMockLocationDetected'], isTrue);
  });

  test('a doc already on this shift: no write, the time is returned', () async {
    await log({});
    await doc().update({
      'checkInTime': Timestamp.fromDate(
        serverKept.add(const Duration(minutes: 2)),
      ),
      'checkOutTime': FieldValue.delete(),
      'companyUID': 'comp_keep',
    });
    final t = await repair();
    expect(t!.isAtSameMomentAs(serverKept), isTrue);
    expect((await doc().get()).data()!['companyUID'], 'comp_keep');
  });

  test('a newer doc: nothing', () async {
    await log({});
    await doc().update({
      'checkInTime': Timestamp.fromDate(
        now.subtract(const Duration(minutes: 5)),
      ),
    });
    expect(await repair(), isNull);
    expect((await doc().get()).data()!['companyUID'], 'comp_old');
  });

  test('the doc says checked out after this check-in: nothing', () async {
    await log({});
    await doc().update({
      'checkOutTime': Timestamp.fromDate(
        now.subtract(const Duration(minutes: 5)),
      ),
    });
    expect(await repair(), isNull);
    expect((await doc().get()).data()!['companyUID'], 'comp_old');
  });

  for (final closed in <String, Object>{
    'checkOutTime': Timestamp.fromDate(now),
    'checkOutDocId': 'out_1',
    'isAutoCheckOut': true,
    'missingCheckOut': true,
  }.entries) {
    test('a log closed on the server (${closed.key}): nothing', () async {
      await log({closed.key: closed.value});
      expect(await repair(), isNull);
      expect((await doc().get()).data()!['companyUID'], 'comp_old');
    });
  }

  test('past the auto-close: nothing', () async {
    // The last shift closed before this check-in, so only the auto-close
    // keeps the doc as it is.
    await doc().update({
      'checkOutTime': Timestamp.fromDate(
        lastShift.add(const Duration(hours: 1)),
      ),
    });
    await log({
      'timestamp': Timestamp.fromDate(now.subtract(const Duration(hours: 17))),
    });
    expect(await repair(), isNull);
  });

  test('no company on the log: nothing', () async {
    await log({'companyId': ''});
    expect(await repair(), isNull);
    expect((await doc().get()).data()!['companyUID'], 'comp_old');
  });

  test('no log: nothing', () async {
    expect(await repair(id: 'missing'), isNull);
  });

  test(
    'no check-in place on the log: no status, the first point writes it',
    () async {
      await log({'location': null});
      expect(await repair(), isNotNull);
      final d = (await doc().get()).data()!;
      expect(d['companyUID'], 'comp_1');
      expect(d.containsKey('currentDistanceMeters'), isFalse);
      expect(
        d['currentStatus'],
        'checked_out',
        reason: 'the old status is not rewritten without a place',
      );
    },
  );

  group('with the engine', () {
    late GeolocatorPlatform original;
    late DelegateTrackingEngine engine;

    setUp(() {
      original = GeolocatorPlatform.instance;
      GeolocatorPlatform.instance = _Geo();
      WebRuntimePolicy.debugIsWebOverride = false;
      DelegateTrackingEngine.debugClearHold();
      engine = DelegateTrackingEngine(
        trackingService: DelegateTrackingService(firestore: db),
        firestore: db,
      );
      DelegateTrackingEngine.debugShared = engine;
    });

    tearDown(() {
      engine.stopTrackingSession();
      DelegateTrackingEngine.debugShared = null;
      DelegateTrackingEngine.debugClearHold();
      GeolocatorPlatform.instance = original;
      WebRuntimePolicy.debugReset();
    });

    test('the offline sync fails in its transaction: the doc stays on the '
        'last shift, and the next check() moves it', () async {
      await log({});
      db.failTransaction = true;
      await source.syncTrackingAfterOfflineCheckIn(
        OfflineAttendanceAction(
          id: 'req_1',
          kind: OfflineAttendanceAction.checkInKind,
          delegateId: 'del_1',
          attendanceId: 'req_1',
          lat: 30.0,
          lng: 31.0,
          capturedAtMs: serverKept.millisecondsSinceEpoch,
          timeTrusted: false,
          checkIn: const {
            'organizationId': 'org_1',
            'companyId': 'comp_1',
            'branchId': 'br_c',
            'branchOrganizationUID': 'org_1',
            'branchName': 'فرع ج',
          },
        ),
      );
      expect((await doc().get()).data()!['companyUID'], 'comp_old');
      db.failTransaction = false;
      unawaited(
        engine.startTrackingSession(
          delegateId: 'del_1',
          shiftCheckInTime: serverKept,
        ),
      );
      await pumpEventQueue();

      await ShiftTrackingKeeper(
        delegateId: 'del_1',
        loadOpenShift: () async => Attendance(
          id: 'req_1',
          userId: 'del_1',
          organizationId: 'org_1',
          checkInTime: serverKept,
        ),
        tracking: const SharedKeptTracking(),
        locationAllowed: () async => true,
        checkInQueued: (_) => false,
        repairTrackingDoc: (open) => source.repairTrackingForOpenShift(
          delegateId: 'del_1',
          attendanceId: open.id,
        ),
      ).check();
      await pumpEventQueue();

      final d = (await doc().get()).data()!;
      expect(d['companyUID'], 'comp_1');
      expect(d['currentStatus'], 'inside');
      expect(
        (d['checkInTime'] as Timestamp).toDate().isAtSameMomentAs(serverKept),
        isTrue,
      );
    });

    for (final ahead in [true, false]) {
      test('a held doc and a phone clock ${ahead ? 'ahead' : 'behind'}: '
          "after check() the engine has the server's time and points write "
          'again, fake GPS included', () async {
        final phone = serverKept.add(Duration(minutes: ahead ? 10 : -10));
        await log({});
        DelegateTrackingEngine.holdStaleDoc('del_1');
        unawaited(
          engine.startTrackingSession(
            delegateId: 'del_1',
            shiftCheckInTime: phone,
          ),
        );
        await pumpEventQueue();
        expect(engine.isTracking, isTrue);

        final keeper = ShiftTrackingKeeper(
          delegateId: 'del_1',
          loadOpenShift: () async => Attendance(
            id: 'req_1',
            userId: 'del_1',
            organizationId: 'org_1',
            checkInTime: serverKept,
          ),
          tracking: const SharedKeptTracking(),
          locationAllowed: () async => true,
          checkInQueued: (_) => false,
          repairTrackingDoc: (open) => source.repairTrackingForOpenShift(
            delegateId: 'del_1',
            attendanceId: open.id,
          ),
        );
        await keeper.check();
        await pumpEventQueue();

        expect(engine.isTracking, isTrue);
        expect(
          engine.debugShiftCheckInTime!.isAtSameMomentAs(serverKept),
          isTrue,
        );
        expect(engine.pointDocHeld('del_1'), isFalse);
        final d = (await doc().get()).data()!;
        expect(docOnOtherShift(d, engine.debugShiftCheckInTime), isFalse);

        // A mocked point now raises the fake-GPS flag again.
        await doc().update({'isMockLocationDetected': false});
        final service = DelegateTrackingService(
          firestore: db,
          auth: MockFirebaseAuth(
            signedIn: true,
            mockUser: MockUser(uid: 'auth_del_1'),
          ),
        );
        await service.updateLocationAndCheckGeofence(
          delegateId: 'del_1',
          currentLat: 30.0,
          currentLng: 31.0,
          isMocked: true,
          shiftCheckInTime: engine.debugShiftCheckInTime,
          docHeld: engine.pointDocHeld('del_1'),
        );
        expect((await doc().get()).data()!['isMockLocationDetected'], isTrue);
      });
    }
  });
}
