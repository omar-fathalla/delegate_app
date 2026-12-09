// TAS-752 review: rule out the Cairo «today» filter for the Dubai demo
// company. A daytime check-in in Dubai is still today's attendance when the
// supervisor opens the map in the evening (the 7 Dec recording). Check-ins
// between 00:00 and 02:00 Dubai time fall on the day before in Cairo; that
// edge is TAS-740 (see tas740_company_today_test.dart).
import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:delegate_app/features/tracking/domain/entities/delegate_tracking_session.dart';
import 'package:delegate_app/features/tracking/domain/utils/live_tracking_active_filter.dart';
import 'package:flutter_test/flutter_test.dart';

DelegateTrackingSession _dubai(DateTime checkInUtc) => DelegateTrackingSession(
  delegateId: 'seed-fake-tas752-d1',
  delegateName: 'Fake Dubai Delegate',
  delegatePhone: '0500000000',
  companyId: 'seed-fake-tas752-co',
  organizationId: 'seed-fake-tas752-org',
  branchId: 'b1',
  branchName: 'Fake Dubai Branch',
  branchLat: 25.25,
  branchLng: 55.36,
  geofenceRadius: 300,
  isTrackingEnabled: true,
  currentStatus: TrackingStatus.insideZone,
  currentDistanceMeters: 10,
  lastUpdated: checkInUtc,
  checkInTime: checkInUtc,
);

void main() {
  setUpAll(CairoClock.ensureInitialized);

  test('09:00 Dubai check-in is present at 20:29 Dubai the same day', () {
    // 09:00 Dubai (UTC+4) = 05:00 UTC; 20:29 Dubai = 16:29 UTC (7 Dec).
    final session = _dubai(DateTime.utc(2026, 12, 7, 5));
    final now = DateTime.utc(2026, 12, 7, 16, 29);
    expect(
      LiveTrackingActiveFilter.filterActive([session], now: now),
      hasLength(1),
    );
  });

  test('02:30 Dubai check-in is present the same evening', () {
    // 02:30 Dubai = 22:30 UTC on 6 Dec = 00:30 Cairo on 7 Dec.
    final session = _dubai(DateTime.utc(2026, 12, 6, 22, 30));
    final now = DateTime.utc(2026, 12, 7, 16, 29);
    expect(
      LiveTrackingActiveFilter.filterActive([session], now: now),
      hasLength(1),
    );
  });
}
