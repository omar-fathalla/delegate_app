import 'package:delegate_app/core/utils/google_maps_loader.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:delegate_app/features/tracking/domain/entities/delegate_tracking_session.dart';
import 'package:delegate_app/features/tracking/presentation/widgets/delegate_tracking_card.dart';
import 'package:delegate_app/features/tracking/presentation/widgets/tracking_live_map_view.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-768: on a phone the «المناديب» button sat at a fixed 155/180dp from the
/// bottom, so once the delegate card grew (TAS-764) the button covered the
/// card's avatar and name. The button must sit fully above the card, whatever
/// its height, without reaching the controls and legend at the top, and go
/// back to the bottom when the card closes.
DelegateTrackingSession _session() {
  final now = DateTime.now();
  return DelegateTrackingSession(
    delegateId: 'seed-fake-del-alpha-1',
    delegateName: 'Fake Delegate alpha 1',
    delegatePhone: '01000000001',
    companyId: 'seed-fake-co-alpha',
    organizationId: 'seed-fake-hr-org',
    branchId: 'seed-fake-branch-alpha',
    branchName: 'Fake Branch Alpha',
    branchLat: 30,
    branchLng: 31,
    geofenceRadius: 300,
    isTrackingEnabled: true,
    currentStatus: TrackingStatus.insideZone,
    currentDistanceMeters: 10,
    lastLatitude: 30,
    lastLongitude: 31,
    lastUpdated: now,
    checkInTime: now.subtract(const Duration(hours: 1)),
    isMockLocationDetected: true,
    mockDetectedAt: now.subtract(const Duration(minutes: 5)),
    statusMismatch: true,
  );
}

const _button = ValueKey('mobile-delegates-sheet-btn');

Future<void> _pump(
  WidgetTester tester,
  Size size,
  double scale, {
  String? selectedId = 'seed-fake-del-alpha-1',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: TrackingLiveMapView(
          sessions: [_session()],
          initialSelectedDelegateId: selectedId,
          onToggleTracking: (_) {},
          trackingService: DelegateTrackingService(
            firestore: FakeFirebaseFirestore(),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _drain(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 30));
}

void main() {
  setUp(() {
    googleMapsAvailabilityOverride = () => false;
    googleMapsReloadOverride = () {};
  });
  tearDown(() {
    googleMapsAvailabilityOverride = null;
    googleMapsReloadOverride = null;
  });

  const sizes = [Size(360, 640), Size(360, 480), Size(720, 1024)];
  const scales = [1.0, 1.3];

  for (final size in sizes) {
    for (final scale in scales) {
      testWidgets('button above the card, clear of the top controls '
          '(${size.width.toInt()}x${size.height.toInt()} scale=$scale)', (
        tester,
      ) async {
        await _pump(tester, size, scale);

        final button = tester.getRect(find.byKey(_button));
        final card = tester.getRect(find.byType(DelegateTrackingCard));
        expect(
          button.overlaps(card),
          isFalse,
          reason: 'button $button overlaps card $card',
        );
        expect(button.bottom, lessThanOrEqualTo(card.top));

        final controls = tester.getRect(
          find.byTooltip('توسيط النطاق المحلي (المحافظة/المندوب)'),
        );
        final legend = tester.getRect(
          find.byKey(const ValueKey('tracking-map-legend')),
        );
        expect(
          button.overlaps(controls),
          isFalse,
          reason: 'button $button overlaps controls $controls',
        );
        expect(
          button.overlaps(legend),
          isFalse,
          reason: 'button $button overlaps legend $legend',
        );

        await _drain(tester);
      });
    }
  }

  testWidgets('empty space beside the button lets taps reach the map', (
    tester,
  ) async {
    await _pump(tester, const Size(360, 640), 1.0);

    final button = tester.getRect(find.byKey(_button));
    final card = tester.getRect(find.byType(DelegateTrackingCard));
    // A point on the button's row, on the far side from it.
    final beside = Offset(
      button.center.dx > card.center.dx ? card.left + 8 : card.right - 8,
      button.center.dy,
    );
    expect(button.contains(beside), isFalse);

    final result = HitTestResult();
    tester.binding.hitTestInView(result, beside, tester.view.viewId);
    final hitColumn = result.path.any((entry) {
      final target = entry.target;
      return target is RenderFlex &&
          target.direction == Axis.vertical &&
          tester.renderObject(find.byType(DelegateTrackingCard)).parent ==
              target;
    });
    expect(
      hitColumn,
      isFalse,
      reason: 'the button row must not swallow taps meant for the map',
    );

    await _drain(tester);
  });

  testWidgets('closing the card puts the button back at the bottom', (
    tester,
  ) async {
    await _pump(tester, const Size(360, 640), 1.0);

    await tester.tap(
      find.descendant(
        of: find.byType(DelegateTrackingCard),
        matching: find.byIcon(Icons.close_rounded),
      ),
    );
    await tester.pump();

    expect(find.byType(DelegateTrackingCard), findsNothing);
    final button = tester.getRect(find.byKey(_button));
    expect(button.bottom, moreOrLessEquals(640 - 20));
    expect(find.text('المناديب الحاضرين (1)'), findsOneWidget);

    await _drain(tester);
  });

  // Grok note 1: the map must stay the same element when a delegate is
  // selected or the card closes, or the native map view is rebuilt (flicker,
  // a second onMapCreated that zooms out, a stale controller).
  testWidgets('selecting and closing keep the same map element', (
    tester,
  ) async {
    await _pump(tester, const Size(360, 640), 1.0, selectedId: null);
    final before = tester.state(find.byType(GoogleMapsReadyGate));

    // Select through the delegates sheet, the way a supervisor does.
    await tester.tap(find.byKey(_button));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.text('Fake Delegate alpha 1').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byType(DelegateTrackingCard), findsOneWidget);
    expect(
      identical(tester.state(find.byType(GoogleMapsReadyGate)), before),
      isTrue,
      reason: 'selecting a delegate rebuilt the map',
    );

    await tester.tap(
      find.descendant(
        of: find.byType(DelegateTrackingCard),
        matching: find.byIcon(Icons.close_rounded),
      ),
    );
    await tester.pump();
    expect(find.byType(DelegateTrackingCard), findsNothing);
    expect(
      identical(tester.state(find.byType(GoogleMapsReadyGate)), before),
      isTrue,
      reason: 'closing the card rebuilt the map',
    );

    await _drain(tester);
  });
}
