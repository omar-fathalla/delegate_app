// TAS-752: on a slow network the first Live Tracking snapshot can be an
// empty cache read. The supervisor app must not show it as an empty map on
// Cairo: it keeps loading, then says the connection is slow, and shows the
// delegates once the server answers. Fake data only.
import 'dart:async';

import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:delegate_app/core/utils/google_maps_loader.dart';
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

const _co = 'seed-fake-tas752-co';
const _org = 'seed-fake-tas752-org';

Delegate _supervisor() => Delegate(
  uid: 'seed-fake-tas752-supervisor',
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

DelegateTrackingSession _dubai(String id, {DateTime? checkIn}) =>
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
      lastUpdated: DateTime.now(),
      checkInTime: checkIn ?? DateTime.now(),
    );

/// Emits what the test pushes, like a Firestore listener on a slow network.
class _SlowNetworkService extends DelegateTrackingService {
  _SlowNetworkService() : super(firestore: FakeFirebaseFirestore());

  final controller = StreamController<TrackingSessionsSnapshot>.broadcast();
  int listens = 0;

  @override
  Stream<TrackingSessionsSnapshot> streamTrackingSessionsWithMetadata({
    String? companyId,
    String? organizationId,
  }) {
    listens++;
    return controller.stream;
  }
}

Future<_SlowNetworkService> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final service = _SlowNetworkService();
  addTearDown(service.controller.close);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: DelegateTrackingScreen(
        adminDelegate: _supervisor(),
        initialMapView: true,
        trackingService: service,
      ),
    ),
  );
  await tester.pump();
  return service;
}

Future<void> _emit(
  WidgetTester tester,
  _SlowNetworkService service,
  List<DelegateTrackingSession> sessions, {
  required bool fromCache,
}) async {
  service.controller.add(
    TrackingSessionsSnapshot(sessions: sessions, isFromCache: fromCache),
  );
  await tester.pump();
  await tester.pump();
}

Future<void> _drain(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 30));
}

/// The test font draws every letter as a square; skip layout overflow
/// reports (older than TAS-752).
Future<void> _quietOverflow(Future<void> Function() body) async {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('overflowed')) return;
    previous?.call(details);
  };
  try {
    await body();
  } finally {
    FlutterError.onError = previous;
  }
}

final _afterGrace =
    DelegateTrackingScreen.unconfirmedEmptyGrace + Duration(seconds: 1);

final _waiting = find.byKey(const Key('live_tracking_waiting_server'));
final _stillLoading = find.byKey(const Key('live_tracking_still_loading'));
final _map = find.byType(TrackingLiveMapView);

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

  testWidgets(
    'empty cache read keeps loading, then the server delegates show',
    (tester) async => _quietOverflow(() async {
      final service = await _pump(tester);

      await _emit(tester, service, const [], fromCache: true);
      expect(_waiting, findsOneWidget);
      expect(_map, findsNothing, reason: 'no empty map on Cairo');

      await _emit(tester, service, [
        _dubai('a'),
        _dubai('b'),
      ], fromCache: false);
      expect(_waiting, findsNothing);
      final map = tester.widget<TrackingLiveMapView>(_map);
      expect(map.sessions, hasLength(2));
      expect(map.branches.single.branchName, 'Fake Dubai Branch');

      // The grace timer was cancelled: no notice later.
      await tester.pump(_afterGrace);
      expect(_stillLoading, findsNothing);
      await _drain(tester);
    }),
  );

  testWidgets(
    'no server answer: the slow-connection notice, and retry listens again',
    (tester) async => _quietOverflow(() async {
      final service = await _pump(tester);
      await _emit(tester, service, const [], fromCache: true);
      expect(_waiting, findsOneWidget);

      await tester.pump(_afterGrace);
      await tester.pump();
      expect(_stillLoading, findsOneWidget);
      expect(find.text('Still loading delegates'), findsOneWidget);
      expect(_map, findsNothing);

      final before = service.listens;
      await tester.tap(
        find.byKey(const Key('live_tracking_still_loading_retry')),
      );
      await tester.pump();
      expect(service.listens, before + 1);
      expect(_stillLoading, findsNothing);
      await _drain(tester);
    }),
  );

  testWidgets(
    'a cache read with delegates shows them at once',
    (tester) async => _quietOverflow(() async {
      final service = await _pump(tester);
      await _emit(tester, service, [_dubai('a')], fromCache: true);
      expect(_waiting, findsNothing);
      expect(tester.widget<TrackingLiveMapView>(_map).sessions, hasLength(1));
      await _drain(tester);
    }),
  );

  testWidgets(
    'server says nobody is present: the supervisor map shows the branch '
    'and the empty-map card (as HR web since TAS-148)',
    (tester) async => _quietOverflow(() async {
      final service = await _pump(tester);
      // Checked in two days ago: not present now, but its branch is known.
      await _emit(tester, service, [
        _dubai(
          'old',
          checkIn: DateTime.now().subtract(const Duration(days: 2)),
        ),
      ], fromCache: false);
      final map = tester.widget<TrackingLiveMapView>(_map);
      expect(map.sessions, isEmpty);
      expect(map.branches.single.latitude, 25.25);
      expect(map.emptyMapTitle, 'No delegates present now');
      expect(
        map.emptyMapMessage,
        "The company's branches are on the map. Delegates appear when they check in.",
      );
      await _drain(tester);
    }),
  );
}
