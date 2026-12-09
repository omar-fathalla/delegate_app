// TAS-752: the live map moves the camera once when delegates or branches
// arrive after the map was created, and never centers on (0, 0).
import 'package:delegate_app/features/tracking/domain/entities/delegate_tracking_session.dart';
import 'package:delegate_app/features/tracking/presentation/widgets/tracking_live_map_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

DelegateTrackingSession _s(
  String id, {
  double branchLat = 25.25,
  double branchLng = 55.36,
  double? lat,
  double? lng,
}) => DelegateTrackingSession(
  delegateId: id,
  delegateName: 'Fake $id',
  delegatePhone: '01000000000',
  companyId: 'seed-fake-tas752-co',
  organizationId: 'seed-fake-tas752-org',
  branchId: 'b1',
  branchName: 'Fake Dubai Branch',
  branchLat: branchLat,
  branchLng: branchLng,
  geofenceRadius: 300,
  isTrackingEnabled: true,
  currentStatus: TrackingStatus.insideZone,
  currentDistanceMeters: 10,
  lastLatitude: lat,
  lastLongitude: lng,
  lastUpdated: DateTime.utc(2026, 12, 7, 12),
);

/// Runs the map's decision over a list of updates, the way
/// `didUpdateWidget` + `_fitMapBounds` do: a fit that finds points sets the
/// flag. Returns how many times the camera moved.
int _fitsOver(
  List<List<DelegateTrackingSession>> updates, {
  bool selected = false,
}) {
  var didFit = false;
  var fits = 0;
  for (final sessions in updates) {
    final points = trackingMapValidPoints(sessions, const []);
    if (shouldFitTrackingMapToNewData(
      didFitToData: didFit,
      hasSelectedDelegate: selected,
      validPoints: points,
    )) {
      fits++;
      didFit = true;
    }
  }
  return fits;
}

void main() {
  group('trackingMapValidPoints', () {
    test('uses the last position, else the branch', () {
      final points = trackingMapValidPoints([
        _s('a', lat: 25.2, lng: 55.3),
        _s('b'),
      ], const []);
      expect(points, const [LatLng(25.2, 55.3), LatLng(25.25, 55.36)]);
    });

    test('a session without any coordinate is not a point', () {
      final points = trackingMapValidPoints([
        _s('none', branchLat: 0, branchLng: 0),
      ], const []);
      expect(points, isEmpty);
    });

    test('branches with a missing coordinate are skipped', () {
      final points = trackingMapValidPoints(const [], const [
        TrackingMapBranch(
          branchName: 'zero',
          latitude: 0,
          longitude: 0,
          geofenceRadius: 300,
        ),
        TrackingMapBranch(
          branchName: 'Fake Dubai Branch',
          latitude: 25.25,
          longitude: 55.36,
          geofenceRadius: 300,
        ),
      ]);
      expect(points, const [LatLng(25.25, 55.36)]);
    });

    test('the first point skips a (0, 0) session (no ocean center)', () {
      final points = trackingMapValidPoints([
        _s('none', branchLat: 0, branchLng: 0),
        _s('dubai'),
      ], const []);
      expect(points.first, const LatLng(25.25, 55.36));
    });
  });

  group('shouldFitTrackingMapToNewData', () {
    test('empty, then Dubai delegates: fits once', () {
      expect(
        _fitsOver([
          const [],
          [_s('a')],
          [_s('a'), _s('b')],
        ]),
        1,
      );
    });

    test('a filter that empties the list and fills it again: no new fit', () {
      expect(
        _fitsOver([
          [_s('a')],
          const [],
          [_s('a')],
        ]),
        1, // the first data only
      );
    });

    test('a selected delegate: no fit', () {
      expect(
        _fitsOver([
          const [],
          [_s('a')],
        ], selected: true),
        0,
      );
    });

    test('a session without a coordinate does not count', () {
      expect(
        _fitsOver([
          const [],
          [_s('none', branchLat: 0, branchLng: 0)],
        ]),
        0,
      );
      // ...and the real point that comes later still fits.
      expect(
        _fitsOver([
          [_s('none', branchLat: 0, branchLng: 0)],
          [_s('a')],
        ]),
        1,
      );
    });
  });
}
