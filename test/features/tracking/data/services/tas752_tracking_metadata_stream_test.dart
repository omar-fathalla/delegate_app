// TAS-752: the Live Tracking stream says whether a snapshot is cache-only,
// and keeps the company scope of the old stream. Fake data only.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:delegate_app/features/tracking/domain/entities/delegate_tracking_session.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _doc(String id, String company) => {
  'delegateId': id,
  'delegateName': 'Fake $id',
  'delegatePhone': '01000000000',
  'companyUID': company,
  'companyId': company,
  'organizationId': 'seed-fake-tas752-org',
  'branchName': 'Fake Dubai Branch',
  'branchLat': 25.25,
  'branchLng': 55.36,
  'geofenceRadius': 300,
  'currentDistanceMeters': 10,
  'currentStatus': 'inside_zone',
  'isTrackingEnabled': true,
  'checkInTime': Timestamp.fromDate(DateTime.now()),
  'lastUpdated': Timestamp.fromDate(DateTime.now()),
};

void main() {
  test('server snapshot: own company only, not from cache', () async {
    final db = FakeFirebaseFirestore();
    await db
        .collection('delegate_tracking')
        .doc('a')
        .set(_doc('a', 'seed-fake-tas752-co'));
    await db
        .collection('delegate_tracking')
        .doc('x')
        .set(_doc('x', 'seed-fake-tas752-other'));

    final first = await DelegateTrackingService(firestore: db)
        .streamTrackingSessionsWithMetadata(companyId: 'seed-fake-tas752-co')
        .first;
    expect(first.sessions.map((s) => s.delegateId), ['a']);
    expect(first.isFromCache, isFalse);
    expect(first.isUnconfirmedEmpty, isFalse);
  });

  test('only an empty cache read is unconfirmed', () {
    expect(
      const TrackingSessionsSnapshot(
        sessions: [],
        isFromCache: true,
      ).isUnconfirmedEmpty,
      isTrue,
    );
    expect(
      const TrackingSessionsSnapshot(
        sessions: [],
        isFromCache: false,
      ).isUnconfirmedEmpty,
      isFalse,
    );
    final one = DelegateTrackingSession(
      delegateId: 'a',
      delegateName: 'Fake a',
      delegatePhone: '',
      companyId: 'c',
      organizationId: 'o',
      branchId: 'b',
      branchName: 'B',
      branchLat: 25.25,
      branchLng: 55.36,
      geofenceRadius: 300,
      isTrackingEnabled: true,
      currentStatus: TrackingStatus.insideZone,
      currentDistanceMeters: 0,
      lastUpdated: DateTime.utc(2026, 12, 7),
    );
    expect(
      TrackingSessionsSnapshot(
        sessions: [one],
        isFromCache: true,
      ).isUnconfirmedEmpty,
      isFalse,
    );
  });
}
