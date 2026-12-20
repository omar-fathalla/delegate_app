// TAS-740: Live Tracking «today» is the day of each session's company.
// A Dubai (AED) company turns the day at 00:00 Dubai, not at 00:00 Cairo
// (01:00/02:00 Dubai); Egyptian companies are unchanged. Fake data only.
import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:delegate_app/core/time/company_clock.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:delegate_app/features/tracking/domain/entities/delegate_tracking_session.dart';
import 'package:delegate_app/features/tracking/domain/utils/live_tracking_active_filter.dart';
import 'package:flutter_test/flutter_test.dart';

const _ae = 'seed-fake-tas740-ae';
const _eg = 'seed-fake-tas740-eg';

DelegateTrackingSession _session(String companyId, DateTime checkInUtc) =>
    DelegateTrackingSession(
      delegateId: 'seed-fake-tas740-d-$companyId',
      delegateName: 'Fake Delegate',
      delegatePhone: '0500000000',
      companyId: companyId,
      organizationId: 'seed-fake-tas740-org',
      branchId: 'b1',
      branchName: 'Fake Branch',
      branchLat: 25.25,
      branchLng: 55.36,
      geofenceRadius: 300,
      isTrackingEnabled: true,
      currentStatus: TrackingStatus.insideZone,
      currentDistanceMeters: 10,
      lastUpdated: checkInUtc,
      checkInTime: checkInUtc,
    );

String _zoneOf(String companyId) =>
    companyId == _ae ? CompanyClock.dubaiZone : CompanyClock.cairoZone;

void main() {
  setUpAll(CairoClock.ensureInitialized);

  group('LiveTrackingActiveFilter with company zones', () {
    // 00:10 Dubai on 8 Dec = 20:10 UTC 7 Dec = 22:10 Cairo 7 Dec.
    final checkInAfterDubaiMidnight = DateTime.utc(2026, 12, 7, 20, 10);
    // 09:00 Dubai on 8 Dec = 05:00 UTC = 07:00 Cairo 8 Dec.
    final morningDubai = DateTime.utc(2026, 12, 8, 5);

    test('Dubai: a 00:10 check-in is present the same morning', () {
      final s = _session(_ae, checkInAfterDubaiMidnight);
      expect(
        LiveTrackingActiveFilter.isCurrentlyCheckedIn(
          s,
          now: morningDubai,
          zoneOf: _zoneOf,
        ),
        isTrue,
      );
      // The bug: in Cairo the check-in was «yesterday».
      expect(
        LiveTrackingActiveFilter.isCurrentlyCheckedIn(s, now: morningDubai),
        isFalse,
      );
    });

    test('Dubai 00:30: an 00:10 check-in is today, 18:00 yesterday is not', () {
      final now = DateTime.utc(2026, 12, 7, 20, 30); // 00:30 Dubai 8 Dec
      final today = _session(_ae, checkInAfterDubaiMidnight);
      final yesterday = _session(_ae, DateTime.utc(2026, 12, 7, 14));
      expect(
        LiveTrackingActiveFilter.filterActive(
          [today, yesterday],
          now: now,
          zoneOf: _zoneOf,
        ),
        [today],
      );
    });

    test('Cairo company: same result as before TAS-740', () {
      final cases = [
        (DateTime.utc(2026, 12, 7, 20, 10), DateTime.utc(2026, 12, 8, 5)),
        (DateTime.utc(2026, 12, 7, 21, 59), DateTime.utc(2026, 12, 7, 22)),
        (DateTime.utc(2026, 12, 7, 22), DateTime.utc(2026, 12, 8, 21, 59)),
        (DateTime.utc(2026, 7, 7, 20, 59), DateTime.utc(2026, 7, 7, 21)),
      ];
      for (final (checkIn, now) in cases) {
        final s = _session(_eg, checkIn);
        expect(
          LiveTrackingActiveFilter.isCurrentlyCheckedIn(
            s,
            now: now,
            zoneOf: _zoneOf,
          ),
          LiveTrackingActiveFilter.isCurrentlyCheckedIn(s, now: now),
          reason: '$checkIn / $now',
        );
      }
    });

    test('mixed list: each session uses its own company zone', () {
      final ae = _session(_ae, checkInAfterDubaiMidnight);
      final eg = _session(_eg, checkInAfterDubaiMidnight);
      expect(
        LiveTrackingActiveFilter.filterActive(
          [ae, eg],
          now: morningDubai,
          zoneOf: _zoneOf,
        ),
        [ae],
      );
    });
  });

  group('populateTodayAttendanceToTracking helpers', () {
    test('company id: companyId, then companyUID, then the fallback', () {
      expect(
        DelegateTrackingService.attendanceCompanyId({
          'companyId': ' a ',
          'companyUID': 'b',
        }),
        'a',
      );
      expect(
        DelegateTrackingService.attendanceCompanyId({'companyUID': 'b'}),
        'b',
      );
      expect(
        DelegateTrackingService.attendanceCompanyId({}, fallback: 'c'),
        'c',
      );
      expect(DelegateTrackingService.attendanceCompanyId({}), '');
    });

    test(
      'zones are read once per company; failures and no reader are Cairo',
      () async {
        final asked = <String>[];
        final zones = await DelegateTrackingService.attendanceCompanyZones(
          [
            {'companyId': _ae},
            {'companyUID': _ae},
            {'companyId': _eg},
            {'companyId': 'broken'},
            {},
          ],
          fallbackCompanyId: _ae,
          zoneOf: (id) async {
            asked.add(id);
            if (id == 'broken') throw StateError('permission-denied');
            return _zoneOf(id);
          },
        );
        expect(zones, {
          _ae: CompanyClock.dubaiZone,
          _eg: CompanyClock.cairoZone,
          'broken': CompanyClock.cairoZone,
        });
        expect(asked..sort(), [_ae, 'broken', _eg]..sort());

        final noReader = await DelegateTrackingService.attendanceCompanyZones([
          {'companyId': _ae},
        ]);
        expect(noReader, {_ae: CompanyClock.cairoZone});
      },
    );
  });
}
