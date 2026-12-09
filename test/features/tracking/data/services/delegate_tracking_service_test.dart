import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/tracking/data/models/delegate_tracking_session_model.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:delegate_app/features/tracking/domain/entities/delegate_tracking_session.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// TAS-71: fake-GPS alerts must reach the company's supervisors without the
/// delegate listing `users`, and the audit log must carry the fields the
/// rules require (`delegateUid` == auth uid, company/org ids).
void main() {
  late FakeFirebaseFirestore db;
  late DelegateTrackingService service;

  DelegateTrackingSessionModel session({bool trackingEnabled = false}) =>
      DelegateTrackingSessionModel(
        delegateId: 'del_1',
        delegateName: 'أحمد',
        delegatePhone: '01000000000',
        companyId: 'comp_1',
        organizationId: 'org_1',
        branchId: 'br_1',
        branchName: 'فرع المعادي',
        branchLat: 30.0,
        branchLng: 31.0,
        geofenceRadius: 100,
        isTrackingEnabled: trackingEnabled,
        currentStatus: TrackingStatus.insideZone,
        currentDistanceMeters: 0,
        lastUpdated: DateTime(2026, 11, 22, 10),
        isOnline: true,
        isMockLocationDetected: false,
        offlineBreadcrumbsCount: 0,
      );

  setUp(() async {
    db = FakeFirebaseFirestore();
    service = DelegateTrackingService(
      firestore: db,
      auth: MockFirebaseAuth(
        signedIn: true,
        mockUser: MockUser(uid: 'auth_del_1'),
      ),
    );
    await db.collection('delegate_tracking').doc('del_1').set(session().toJson());
  });

  test('mock location writes one supervisor broadcast with createdBy and company', () async {
    await service.updateLocationAndCheckGeofence(
      delegateId: 'del_1',
      currentLat: 30.0,
      currentLng: 31.0,
      isMocked: true,
    );

    final notifs = await db.collection('notifications').get();
    expect(notifs.docs, hasLength(1), reason: 'exactly one broadcast, no per-user fan-out');
    final n = notifs.docs.single.data();
    expect(n['delegateUid'], 'supervisor_comp_1');
    expect(n['createdBy'], 'auth_del_1');
    expect(n['companyUID'], 'comp_1');
    expect(n['companyId'], 'comp_1');
    expect(n['organizationUID'], 'org_1');
    expect(n['type'], 'mock_location_alert');
    expect(n['targetDelegateId'], 'del_1');

    // No `users` reads were needed for the alert.
    expect((await db.collection('users').get()).docs, isEmpty);
  });

  test('mock location audit log carries delegateUid, companyUID and organizationUID', () async {
    await service.updateLocationAndCheckGeofence(
      delegateId: 'del_1',
      currentLat: 30.0,
      currentLng: 31.0,
      isMocked: true,
    );

    final logs = await db.collection('security_audit_logs').get();
    expect(logs.docs, hasLength(1));
    final log = logs.docs.single.data();
    expect(log['action'], 'mock_location_detected_during_tracking');
    expect(log['delegateUid'], 'auth_del_1');
    expect(log['delegateId'], 'del_1');
    expect(log['companyUID'], 'comp_1');
    expect(log['organizationUID'], 'org_1');

    final tracking = await db.collection('delegate_tracking').doc('del_1').get();
    expect(tracking.data()!['isMockLocationDetected'], isTrue);
  });

  test('falls back to the session delegate id when nobody is signed in', () async {
    service = DelegateTrackingService(
      firestore: db,
      auth: MockFirebaseAuth(signedIn: false),
    );
    await service.updateLocationAndCheckGeofence(
      delegateId: 'del_1',
      currentLat: 30.0,
      currentLng: 31.0,
      isMocked: true,
    );
    final n = (await db.collection('notifications').get()).docs.single.data();
    expect(n['createdBy'], 'del_1');
  });

  test('a session without a company sends no alert and does not throw', () async {
    final noCompany = session().toJson()..['companyId'] = '';
    await db.collection('delegate_tracking').doc('del_1').set(noCompany);

    await service.updateLocationAndCheckGeofence(
      delegateId: 'del_1',
      currentLat: 30.0,
      currentLng: 31.0,
      isMocked: true,
    );

    expect((await db.collection('notifications').get()).docs, isEmpty);
  });
  // TAS-714: a point read before a check-out and written after it must not
  // turn the status back or alert the supervisor.
  group('TAS-714: status transaction', () {
    final checkIn = DateTime.utc(2026, 12, 6, 9);
    final checkOut = checkIn.add(const Duration(hours: 8));

    // Outside after a confirmed breach: a point inside the zone would write
    // `inside` and send a «return» alert.
    Map<String, dynamic> outsideAfterBreach() => DelegateTrackingSessionModel(
      delegateId: 'del_1',
      delegateName: 'أحمد',
      delegatePhone: '01000000000',
      companyId: 'comp_1',
      organizationId: 'org_1',
      branchId: 'br_1',
      branchName: 'فرع المعادي',
      branchLat: 30.0,
      branchLng: 31.0,
      geofenceRadius: 100,
      isTrackingEnabled: true,
      currentStatus: TrackingStatus.outsideZone,
      currentDistanceMeters: 400,
      lastUpdated: checkIn.add(const Duration(hours: 7)),
      isOnline: true,
      isMockLocationDetected: false,
      offlineBreadcrumbsCount: 0,
      checkInTime: checkIn,
      firstExitedAt: checkIn.add(const Duration(hours: 7)),
      lastBreachAt: checkIn.add(const Duration(hours: 7)),
    ).toJson();

    DocumentReference<Map<String, dynamic>> doc() =>
        db.collection('delegate_tracking').doc('del_1');

    Future<void> point({bool mocked = false}) =>
        service.updateLocationAndCheckGeofence(
          delegateId: 'del_1',
          currentLat: 30.0,
          currentLng: 31.0,
          isMocked: mocked,
          shiftCheckInTime: checkIn,
        );

    Future<int> count(String collection) async =>
        (await db.collection(collection).get()).docs.length;
    Future<int> crumbs() async =>
        (await doc().collection('breadcrumbs').get()).docs.length;

    // The alert text formats the time in Arabic, as the app does.
    setUpAll(() => initializeDateFormatting('ar'));

    setUp(() async {
      await doc().set(outsideAfterBreach());
    });

    test(
      'an open shift: the point writes inside, alerts and keeps a crumb',
      () async {
        await point();
        expect((await doc().get()).data()!['currentStatus'], 'inside');
        expect(await count('notifications'), 1);
        expect(await crumbs(), 1);
      },
    );

    test(
      'a check-out between the first read and the transaction wins',
      () async {
        service.debugBeforeStatusTransaction = () => doc().update({
          'currentStatus': 'checked_out',
          'checkOutTime': Timestamp.fromDate(checkOut),
        });
        await point();
        expect((await doc().get()).data()!['currentStatus'], 'checked_out');
        expect(await count('notifications'), 0);
        expect(await crumbs(), 1, reason: 'the point itself is still kept');
      },
    );

    test(
      'a late mocked point after the check-out sends no fake-GPS alert',
      () async {
        service.debugBeforeStatusTransaction = () => doc().update({
          'currentStatus': 'checked_out',
          'checkOutTime': Timestamp.fromDate(checkOut),
        });
        await point(mocked: true);
        expect(await count('notifications'), 0);
        expect(await count('security_audit_logs'), 0);
        expect((await doc().get()).data()!['isMockLocationDetected'], isFalse);
      },
    );

    test('a failed transaction (offline) keeps the crumb, writes and sends '
        'nothing', () async {
      service.debugBeforeStatusTransaction = () async {
        throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
      };
      await point();
      expect((await doc().get()).data()!['currentStatus'], 'outside');
      expect(await count('notifications'), 0);
      expect(await crumbs(), 1);
    });

    test(
      'a closed shift with tracking turned off keeps no crumb',
      () async {
        service.debugBeforeStatusTransaction = () => doc().update({
          'currentStatus': 'checked_out',
          'checkOutTime': Timestamp.fromDate(checkOut),
          'isTrackingEnabled': false,
        });
        await point();
        expect((await doc().get()).data()!['currentStatus'], 'checked_out');
        expect(await count('notifications'), 0);
        expect(await crumbs(), 0);
      },
    );

    // TAS-716: the supervisor's button asks the phone; it writes nothing
    // for the delegate.
    group('TAS-716: the supervisor ping request', () {
      const delegateFields = [
        'currentStatus',
        'lastUpdated',
        'isOnline',
        'lastLatitude',
        'lastLongitude',
        'currentDistanceMeters',
        'firstExitedAt',
        'lastBreachAt',
      ];

      test('writes the request only: no point, crumb or alert', () async {
        final before = (await doc().get()).data()!;
        final result = await service.requestDelegatePing(
          delegateId: 'del_1',
          requestedBy: 'sup_1',
        );
        expect(result, PingRequestResult.sent);
        final after = (await doc().get()).data()!;
        expect(after['pingRequestedAt'], isA<Timestamp>());
        // The signed-in user, which the rules check, not the passed id.
        expect(after['pingRequestedBy'], 'auth_del_1');
        for (final field in delegateFields) {
          expect(after[field], before[field], reason: field);
        }
        expect(await crumbs(), 0);
        expect(await count('notifications'), 0);
      });

      test('a delegate without a tracking doc: noTrackingDoc, nothing created',
          () async {
        final result = await service.requestDelegatePing(
          delegateId: 'del_none',
          requestedBy: 'sup_1',
        );
        expect(result, PingRequestResult.noTrackingDoc);
        expect(
          (await db.collection('delegate_tracking').doc('del_none').get())
              .exists,
          isFalse,
        );
      });

      test('each failure reads as its own result', () {
        FirebaseException code(String c) =>
            FirebaseException(plugin: 'cloud_firestore', code: c);
        expect(
          pingRequestResultForError(code('permission-denied')),
          PingRequestResult.notAllowed,
        );
        expect(
          pingRequestResultForError(code('not-found')),
          PingRequestResult.noTrackingDoc,
        );
        expect(
          pingRequestResultForError(code('unavailable')),
          PingRequestResult.failed,
        );
        expect(
          pingRequestResultForError(TimeoutException('no ack')),
          PingRequestResult.notConfirmed,
        );
        expect(
          pingRequestResultForError(StateError('x')),
          PingRequestResult.failed,
        );
      });

      test('a point after the request is the answer', () async {
        await service.requestDelegatePing(
          delegateId: 'del_1',
          requestedBy: 'sup_1',
        );
        final requested =
            (await doc().get()).data()!['pingRequestedAt'] as Timestamp;
        final answer = service.waitForPingAnswer(
          delegateId: 'del_1',
          timeout: const Duration(seconds: 5),
        );
        await doc().update({
          'lastUpdated': Timestamp.fromDate(
            requested.toDate().add(const Duration(seconds: 3)),
          ),
        });
        expect(await answer, isTrue);
      });

      test('a lastUpdated from before the request is not an answer',
          () async {
        await service.requestDelegatePing(
          delegateId: 'del_1',
          requestedBy: 'sup_1',
        );
        final requested =
            (await doc().get()).data()!['pingRequestedAt'] as Timestamp;
        await doc().update({
          'lastUpdated': Timestamp.fromDate(
            requested.toDate().subtract(const Duration(seconds: 3)),
          ),
        });
        expect(
          await service.waitForPingAnswer(
            delegateId: 'del_1',
            timeout: const Duration(milliseconds: 300),
          ),
          isFalse,
        );
      });

      test('no answer within the timeout reports false', () async {
        await service.requestDelegatePing(
          delegateId: 'del_1',
          requestedBy: 'sup_1',
        );
        expect(
          await service.waitForPingAnswer(
            delegateId: 'del_1',
            timeout: const Duration(milliseconds: 200),
          ),
          isFalse,
        );
      });
    });

    test(
      'an offline shift after an older check-out writes no status on the '
      'older shift\'s doc (TAS-773)',
      () async {
        // The doc still holds the earlier shift until the offline check-in
        // reaches the server. Its branch is not this shift's, so the point
        // is a breadcrumb only (it used to write `inside` against it).
        final earlier = checkIn.subtract(const Duration(hours: 9));
        await doc().update({
          'currentStatus': 'checked_out',
          'checkInTime': Timestamp.fromDate(earlier),
          'checkOutTime': Timestamp.fromDate(
            earlier.add(const Duration(hours: 8)),
          ),
          'firstExitedAt': FieldValue.delete(),
          'lastBreachAt': FieldValue.delete(),
        });
        await point();
        expect((await doc().get()).data()!['currentStatus'], 'checked_out');
        expect(await count('notifications'), 0);
        expect(await crumbs(), 1);
      },
    );
  });
}
