// TAS-730: Live Tracking follows the app language. In English nothing on the
// screen is Arabic (the fake data is English), and the Arabic copy stays
// as it was. Fake data only.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:delegate_app/core/utils/google_maps_loader.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:delegate_app/features/tracking/presentation/pages/delegate_tracking_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _co = 'seed-fake-tas730-co';
const _org = 'seed-fake-tas730-org';

final _arabic = RegExp('[؀-ۿ]');

Delegate _supervisor() => Delegate(
  uid: 'seed-fake-tas730-supervisor',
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

Map<String, dynamic> _live(String id, String status, {String? name}) => {
  'delegateId': id,
  'delegateName': ?name,
  'delegatePhone': '01000000000',
  'companyUID': _co,
  'companyId': _co,
  'organizationId': _org,
  'branchName': 'Fake Branch T3',
  'branchLat': 25.25,
  'branchLng': 55.36,
  'geofenceRadius': 100,
  'currentDistanceMeters': status == 'outside_zone' ? 260 : 40,
  'currentStatus': status,
  'isTrackingEnabled': true,
  'batteryLevel': 80,
  'speed': 3,
  'isMoving': true,
  'checkInTime': Timestamp.fromDate(DateTime.now()),
  'lastUpdated': Timestamp.fromDate(
    DateTime.now().subtract(const Duration(minutes: 5)),
  ),
};

Future<FakeFirebaseFirestore> _db() async {
  final db = FakeFirebaseFirestore();
  for (final d in [
    _live('a', 'inside_zone', name: 'Fake Delegate Alpha'),
    _live('b', 'outside_zone', name: 'Fake Delegate Beta'),
    _live('c', 'offline', name: 'Fake Delegate Gamma'),
    // No name: the data layer fills «مندوب غير محدد»; the screen shows
    // the localized «Unknown delegate» instead.
    _live('d', 'inside_zone'),
  ]) {
    await db.collection('delegate_tracking').doc(d['delegateId']).set(d);
  }
  return db;
}

Future<void> _pump(
  WidgetTester tester, {
  required Locale locale,
  required Size size,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final db = await _db();
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: DelegateTrackingScreen(
        adminDelegate: _supervisor(),
        initialMapView: false,
        trackingService: DelegateTrackingService(firestore: db),
      ),
    ),
  );
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The test font draws every letter as a square, so a few fixed-width table
/// cells overflow in Arabic and English alike (older than TAS-730). This test
/// is about the language only, so it skips those layout reports.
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

Future<void> _drain(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 30));
}

/// Every visible text, tooltip and hint on screen.
List<String> _allText(WidgetTester tester) => [
  for (final r in tester.widgetList<RichText>(find.byType(RichText)))
    r.text.toPlainText(),
  for (final t in tester.widgetList<Tooltip>(find.byType(Tooltip))) ?t.message,
];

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

  for (final (label, size) in [
    ('phone cards', const Size(400, 900)),
    ('wide table', const Size(1440, 900)),
  ]) {
    testWidgets(
      'English $label: no Arabic letter on Live Tracking',
      (tester) async => _quietOverflow(() async {
        await _pump(tester, locale: const Locale('en'), size: size);

        expect(find.text('Fake Delegate Alpha'), findsWidgets);
        expect(find.text('Unknown delegate'), findsWidgets);
        expect(find.text('Stop tracking for all (4)'), findsOneWidget);
        final arabic = _allText(tester).where(_arabic.hasMatch).toList();
        expect(arabic, isEmpty, reason: 'Arabic left in English: $arabic');

        // The bulk confirm dialog too.
        await tester.tap(find.text('Stop tracking for all (4)'));
        await tester.pumpAndSettle();
        expect(
          find.text('Stop field tracking for all present delegates (4)?'),
          findsOneWidget,
        );
        final dialogArabic = _allText(tester).where(_arabic.hasMatch).toList();
        expect(
          dialogArabic,
          isEmpty,
          reason: 'Arabic in dialog: $dialogArabic',
        );
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await _drain(tester);
      }),
    );
  }

  testWidgets(
    'Arabic keeps the same copy',
    (tester) async => _quietOverflow(() async {
      await _pump(
        tester,
        locale: const Locale('ar'),
        size: const Size(400, 900),
      );
      expect(find.text('إيقاف التتبع للجميع (4)'), findsOneWidget);
      expect(
        find.text('بحث باسم المندوب أو الفرع أو الهاتف...'),
        findsOneWidget,
      );
      expect(find.text('مندوب غير محدد'), findsWidgets);
      expect(find.text('الإجمالي'), findsOneWidget);
      await _drain(tester);
    }),
  );
}
