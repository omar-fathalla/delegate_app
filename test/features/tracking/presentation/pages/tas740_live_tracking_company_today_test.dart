// TAS-740: the Live Tracking screen counts «today» in the company's zone.
// A Dubai (AED) company's 00:10 check-in is still present in the morning,
// and an Egyptian company is unchanged. Fake data only.
import 'dart:async';

import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:delegate_app/core/utils/google_maps_loader.dart';
import 'package:delegate_app/features/hr/data/company_time_zone_cache.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:delegate_app/features/tracking/domain/entities/delegate_tracking_session.dart';
import 'package:delegate_app/features/tracking/presentation/pages/delegate_tracking_screen.dart';
import 'package:delegate_app/features/tracking/presentation/widgets/tracking_live_map_view.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _co = 'seed-fake-tas740-co';
const _org = 'seed-fake-tas740-org';

Delegate _supervisor() => Delegate(
  uid: 'seed-fake-tas740-supervisor',
  firstName: 'Khalid',
  middleName: '',
  lastName: 'Test',
  fullName: 'Khalid Test',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990),
  organizationUID: _org,
  organizationName: 'Fake Chain',
  companyUID: _co,
  companyName: 'Fake Company',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'test',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: UserRole.hr,
);

DelegateTrackingSession _session(String id, DateTime checkInUtc) =>
    DelegateTrackingSession(
      delegateId: id,
      delegateName: 'Fake Delegate $id',
      delegatePhone: '0500000000',
      companyId: _co,
      organizationId: _org,
      branchId: 'b1',
      branchName: 'Fake Dubai Branch',
      branchLat: 25.25,
      branchLng: 55.36,
      geofenceRadius: 300,
      isTrackingEnabled: true,
      currentStatus: TrackingStatus.insideZone,
      currentDistanceMeters: 10,
      lastLatitude: 25.2501,
      lastLongitude: 55.3601,
      lastUpdated: checkInUtc,
      checkInTime: checkInUtc,
    );

class _Service extends DelegateTrackingService {
  _Service() : super(firestore: FakeFirebaseFirestore());

  final controller = StreamController<TrackingSessionsSnapshot>.broadcast();

  @override
  Stream<TrackingSessionsSnapshot> streamTrackingSessionsWithMetadata({
    String? companyId,
    String? organizationId,
  }) => controller.stream;
}

// 00:10 Dubai on 8 Dec = 20:10 UTC 7 Dec (22:10 Cairo, 7 Dec).
final _checkIn = DateTime.utc(2026, 12, 7, 20, 10);
// 09:00 Dubai on 8 Dec = 05:00 UTC (07:00 Cairo, 8 Dec).
final _morning = DateTime.utc(2026, 12, 8, 5);

Future<int> _presentCount(WidgetTester tester, String currency) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final service = _Service();
  addTearDown(service.controller.close);
  final zones = CompanyTimeZoneCache(read: (_) async => {'currency': currency});
  addTearDown(zones.dispose);

  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('overflowed')) return;
    previous?.call(details);
  };
  try {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DelegateTrackingScreen(
          adminDelegate: _supervisor(),
          initialMapView: true,
          trackingService: service,
          companyTimeZones: zones,
          clock: () => _morning,
        ),
      ),
    );
    await tester.pump();
    service.controller.add(
      TrackingSessionsSnapshot(
        sessions: [_session('a', _checkIn)],
        isFromCache: false,
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    final count = tester
        .widget<TrackingLiveMapView>(find.byType(TrackingLiveMapView))
        .sessions
        .length;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
    return count;
  } finally {
    FlutterError.onError = previous;
  }
}

void main() {
  setUpAll(CairoClock.ensureInitialized);
  setUp(() {
    WebRuntimePolicy.debugIsWebOverride = false;
    googleMapsAvailabilityOverride = () => false;
    googleMapsReloadOverride = () {};
  });
  tearDown(() {
    googleMapsAvailabilityOverride = null;
    googleMapsReloadOverride = null;
    WebRuntimePolicy.debugReset();
  });

  testWidgets('Dubai (AED) company: a 00:10 check-in is present at 09:00', (
    tester,
  ) async {
    expect(await _presentCount(tester, 'AED'), 1);
  });

  testWidgets('Egyptian (EGP) company: unchanged, the check-in was '
      'yesterday in Cairo', (tester) async {
    expect(await _presentCount(tester, 'EGP'), 0);
  });
}
