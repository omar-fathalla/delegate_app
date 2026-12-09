import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/tracking/data/models/delegate_tracking_session_model.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:delegate_app/features/tracking/domain/entities/delegate_tracking_session.dart';
import 'package:delegate_app/features/tracking/domain/utils/shift_closed_on_server.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// TAS-773: after an offline check-in the `delegate_tracking` doc still holds
/// the last shift (its branch and check-in) until the check-in reaches the
/// server. Points of the new shift must not be judged against that branch:
/// no status, no breach or return alert, and a breadcrumb without distance.
void main() {
  late FakeFirebaseFirestore db;
  late DelegateTrackingService service;

  // The last shift: checked in at branch A in the morning, a confirmed
  // breach recorded, now checked out.
  final lastShift = DateTime.utc(2026, 12, 8, 9);
  // The new offline shift, hours later at another branch.
  final newShift = DateTime.utc(2026, 12, 8, 19, 6);

  Map<String, dynamic> lastShiftDoc({String status = 'checked_out'}) {
    final json = DelegateTrackingSessionModel(
      delegateId: 'del_1',
      delegateName: 'أحمد',
      delegatePhone: '01000000000',
      companyId: 'comp_1',
      organizationId: 'org_1',
      branchId: 'br_a',
      branchName: 'فرع أ',
      branchLat: 30.0,
      branchLng: 31.0,
      geofenceRadius: 100,
      isTrackingEnabled: true,
      currentStatus: TrackingStatus.outsideZone,
      currentDistanceMeters: 400,
      lastUpdated: lastShift.add(const Duration(hours: 8)),
      isOnline: true,
      isMockLocationDetected: false,
      offlineBreadcrumbsCount: 0,
      checkInTime: lastShift,
      firstExitedAt: newShift.subtract(const Duration(minutes: 10)),
    ).toJson();
    return {
      ...json,
      'currentStatus': status,
      'checkOutTime': Timestamp.fromDate(
        lastShift.add(const Duration(hours: 8)),
      ),
    };
  }

  DocumentReference<Map<String, dynamic>> doc() =>
      db.collection('delegate_tracking').doc('del_1');

  // About 1.1 km from branch A: the delegate stands in branch C.
  Future<void> point({
    DateTime? shift,
    bool mocked = false,
    bool docHeld = false,
  }) => service.updateLocationAndCheckGeofence(
    delegateId: 'del_1',
    currentLat: 30.01,
    currentLng: 31.0,
    isMocked: mocked,
    shiftCheckInTime: shift,
    docHeld: docHeld,
  );

  Future<int> count(String collection) async =>
      (await db.collection(collection).get()).docs.length;
  Future<List<Map<String, dynamic>>> crumbs() async => [
    for (final d in (await doc().collection('breadcrumbs').get()).docs)
      d.data(),
  ];

  setUpAll(() => initializeDateFormatting('ar'));

  setUp(() async {
    db = FakeFirebaseFirestore();
    service = DelegateTrackingService(
      firestore: db,
      auth: MockFirebaseAuth(
        signedIn: true,
        mockUser: MockUser(uid: 'auth_del_1'),
      ),
    );
  });

  group('docOnOtherShift', () {
    test('a check-in far from the shift is another shift', () {
      expect(docOnOtherShift(lastShiftDoc(), newShift), isTrue);
    });
    test('the same shift within the tolerance is not', () {
      expect(
        docOnOtherShift(
          lastShiftDoc(),
          lastShift.add(const Duration(minutes: 4)),
        ),
        isFalse,
      );
    });
    test('TAS-778: a newer doc is this shift, not another', () {
      // The doc holds the new shift with the server's time, 10 minutes
      // after the phone's time the engine started with.
      expect(
        docOnOtherShift(
          lastShiftDoc(),
          lastShift.subtract(const Duration(minutes: 10)),
        ),
        isFalse,
      );
      expect(
        newerDocCheckIn(
          lastShiftDoc(),
          lastShift.subtract(const Duration(minutes: 10)),
        )?.isAtSameMomentAs(lastShift),
        isTrue,
      );
      expect(newerDocCheckIn(lastShiftDoc(), newShift), isNull);
      expect(
        newerDocCheckIn(
          lastShiftDoc(),
          lastShift.subtract(const Duration(minutes: 4)),
        ),
        isNull,
      );
    });
    test('an unknown shift or a doc without check-in decides nothing', () {
      expect(docOnOtherShift(lastShiftDoc(), null), isFalse);
      expect(docOnOtherShift({'currentStatus': 'outside'}, newShift), isFalse);
    });
  });

  test('a point of the new shift on the last shift\'s doc writes no status '
      'and sends no alert', () async {
    // Outside status with an old exit: on the same shift this would be a
    // confirmed breach at once.
    await doc().set(lastShiftDoc(status: 'outside'));
    await point(shift: newShift);
    final data = (await doc().get()).data()!;
    expect(data['currentStatus'], 'outside');
    expect(data['currentDistanceMeters'], 400);
    expect(data.containsKey('lastBreachAt'), isFalse);
    expect(await count('notifications'), 0);
    expect(await count('security_audit_logs'), 0);
    final kept = await crumbs();
    expect(kept, hasLength(1), reason: 'the point is still kept');
    expect(kept.single.containsKey('distanceMeters'), isFalse);
    expect(kept.single.containsKey('isInside'), isFalse);
  });

  test('TAS-778: a newer checked-out doc closes the shift: no status, no '
      'alert', () async {
    await doc().set(lastShiftDoc());
    // The engine still has the phone's time, 10 minutes before the server's.
    await point(shift: lastShift.subtract(const Duration(minutes: 10)));
    expect((await doc().get()).data()!['currentStatus'], 'checked_out');
    expect(await count('notifications'), 0);
  });

  test('TAS-778: a newer open doc writes the status of this shift', () async {
    await doc().set(lastShiftDoc(status: 'outside'));
    await doc().update({
      'checkOutTime': FieldValue.delete(),
      'firstExitedAt': FieldValue.delete(),
    });
    await point(shift: lastShift.subtract(const Duration(minutes: 10)));
    final data = (await doc().get()).data()!;
    expect(data['currentDistanceMeters'], isNot(400));
    final kept = await crumbs();
    expect(kept.single['distanceMeters'], isA<num>());
  });

  // TAS-783 review: the engine holds the last shift's doc (no server time)
  // and runs on the phone's late time, so the doc looks newer.
  test('TAS-783: a held checked-out doc: the breadcrumb has no distance and '
      'no inside, and the doc is unchanged', () async {
    await doc().set(lastShiftDoc());
    await point(
      shift: lastShift.subtract(const Duration(hours: 2)),
      docHeld: true,
    );
    expect((await doc().get()).data()!['currentStatus'], 'checked_out');
    expect(await count('notifications'), 0);
    final kept = await crumbs();
    expect(kept, hasLength(1));
    expect(kept.single.containsKey('distanceMeters'), isFalse);
    expect(kept.single.containsKey('isInside'), isFalse);
  });

  test('TAS-783: a held open doc gets no status and no alert', () async {
    await doc().set(lastShiftDoc(status: 'outside'));
    await doc().update({'checkOutTime': FieldValue.delete()});
    await point(
      shift: lastShift.subtract(const Duration(hours: 2)),
      docHeld: true,
    );
    final data = (await doc().get()).data()!;
    expect(data['currentDistanceMeters'], 400);
    expect(data.containsKey('lastBreachAt'), isFalse);
    expect(await count('notifications'), 0);
    expect((await crumbs()).single.containsKey('isInside'), isFalse);
  });

  test('TAS-783: a held doc offline (no transaction): the breadcrumb has no '
      'distance and no inside', () async {
    await doc().set(lastShiftDoc(status: 'outside'));
    await doc().update({'checkOutTime': FieldValue.delete()});
    service.debugBeforeStatusTransaction = () async =>
        throw StateError('offline');
    await point(
      shift: lastShift.subtract(const Duration(hours: 2)),
      docHeld: true,
    );
    final kept = await crumbs();
    expect(kept, hasLength(1));
    expect(kept.single.containsKey('distanceMeters'), isFalse);
    expect(kept.single.containsKey('isInside'), isFalse);
  });

  test('a checked-out doc is not turned back to inside or outside', () async {
    await doc().set(lastShiftDoc());
    await point(shift: newShift);
    expect((await doc().get()).data()!['currentStatus'], 'checked_out');
    expect(await count('notifications'), 0);
  });

  test(
    'a mocked point on the last shift\'s doc sends no fake-GPS alert',
    () async {
      await doc().set(lastShiftDoc(status: 'outside'));
      await point(shift: newShift, mocked: true);
      expect(await count('notifications'), 0);
      expect((await doc().get()).data()!['isMockLocationDetected'], isFalse);
    },
  );

  test('without a known shift time the point writes as before', () async {
    await doc().set(lastShiftDoc(status: 'outside'));
    await point();
    final data = (await doc().get()).data()!;
    expect(data['lastBreachAt'], isNotNull);
    expect(await count('notifications'), 1);
    final kept = await crumbs();
    expect(kept.single['isInside'], isFalse);
    expect(kept.single['distanceMeters'], isA<num>());
  });

  test('once the doc holds the new shift, its points write again', () async {
    await doc().set({
      ...lastShiftDoc(status: 'inside'),
      'checkInTime': Timestamp.fromDate(newShift),
      'checkOutTime': FieldValue.delete(),
      'firstExitedAt': FieldValue.delete(),
      'branchLat': 30.01,
      'branchLng': 31.0,
    });
    await point(shift: newShift);
    final data = (await doc().get()).data()!;
    expect(data['currentStatus'], 'inside');
    expect((data['currentDistanceMeters'] as num) < 1, isTrue);
    expect((await crumbs()).single['isInside'], isTrue);
  });
}
