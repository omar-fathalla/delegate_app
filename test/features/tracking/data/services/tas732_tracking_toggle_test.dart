import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/tracking/data/models/delegate_tracking_session_model.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

// TAS-732: an organization admin pauses / resumes tracking; the audit log
// carries the caller's scope; a missing isTrackingEnabled reads as on (as
// the delegate's engine reads it).
void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  group('isTrackingEnabled default', () {
    DelegateTrackingSessionModel parse(Map<String, dynamic> extra) =>
        DelegateTrackingSessionModel.fromJson(
            {'delegateName': 'fake', ...extra}, 'seed-fake-tas732-d1');

    test('missing or null reads as on', () {
      expect(parse({}).isTrackingEnabled, isTrue);
      expect(parse({'isTrackingEnabled': null}).isTrackingEnabled, isTrue);
    });

    test('explicit values are kept', () {
      expect(parse({'isTrackingEnabled': true}).isTrackingEnabled, isTrue);
      expect(parse({'isTrackingEnabled': false}).isTrackingEnabled, isFalse);
    });
  });

  // Grok review: `!= false` also changes the delegate's phone. A doc with
  // no isTrackingEnabled (or null) takes the tracking-on path: status
  // fields and a breadcrumb are written. Only an explicit false pauses.
  group('point write follows the default', () {
    late FakeFirebaseFirestore db;
    late DelegateTrackingService service;
    DocumentReference<Map<String, dynamic>> doc() =>
        db.collection('delegate_tracking').doc('seed-fake-tas732-d1');
    const base = {
      'delegateName': 'fake',
      'branchLat': 30.0,
      'branchLng': 31.0,
      'geofenceRadius': 100.0,
    };

    setUp(() {
      db = FakeFirebaseFirestore();
      service = DelegateTrackingService(
        firestore: db,
        auth: MockFirebaseAuth(
            signedIn: true, mockUser: MockUser(uid: 'seed-fake-tas732-d1')),
      );
    });

    Future<void> point() => service.updateLocationAndCheckGeofence(
          delegateId: 'seed-fake-tas732-d1',
          currentLat: 30.0001,
          currentLng: 31.0001,
        );

    for (final entry in {
      'missing': <String, dynamic>{},
      'null': <String, dynamic>{'isTrackingEnabled': null},
    }.entries) {
      test('${entry.key} field: status and breadcrumb written', () async {
        await doc().set({...base, ...entry.value});
        await point();
        final d = (await doc().get()).data()!;
        expect(d['currentStatus'], 'inside');
        expect(d['currentDistanceMeters'], isA<num>());
        expect((await doc().collection('breadcrumbs').get()).docs, hasLength(1));
      });
    }

    test('explicit false: no zone status, no breadcrumb', () async {
      await doc().set({...base, 'isTrackingEnabled': false});
      await point();
      final d = (await doc().get()).data()!;
      expect(d.containsKey('currentStatus'), isFalse);
      expect(d['lastLatitude'], 30.0001);
      expect((await doc().collection('breadcrumbs').get()).docs, isEmpty);
    });
  });

  group('trackingAuditScope', () {
    test('company staff log with company and organization', () {
      expect(trackingAuditScope('co-1', 'org-1'),
          {'companyUID': 'co-1', 'organizationUID': 'org-1'});
    });

    test('an organization admin logs with its organization only', () {
      expect(trackingAuditScope('', 'org-1'), {'organizationUID': 'org-1'});
    });

    test('a super admin logs without a scope', () {
      expect(trackingAuditScope('', ' '), isEmpty);
    });
  });

  group('isTrackingPermissionDenied', () {
    test('only the rules refusal', () {
      expect(
          isTrackingPermissionDenied(FirebaseException(
              plugin: 'cloud_firestore', code: 'permission-denied')),
          isTrue);
      expect(
          isTrackingPermissionDenied(
              FirebaseException(plugin: 'cloud_firestore', code: 'unavailable')),
          isFalse);
      expect(isTrackingPermissionDenied(Exception('x')), isFalse);
    });
  });
}
