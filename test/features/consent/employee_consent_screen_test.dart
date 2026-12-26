// TAS-850: «خصوصيتك في العمل» in Arabic and English, the buttons, the gate
// around the delegate home and the banners.
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/consent/employee_consent_screen.dart';
import 'package:delegate_app/features/consent/employee_consent_service.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_engine.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_ar.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRemote implements ConsentRemote {
  final List<Map<String, Object?>> added = [];
  ConsentRecord? latestRecord;

  @override
  Future<void> add(Map<String, Object?> data) async => added.add(data);

  @override
  Future<ConsentRecord?> latest(String uid) async => latestRecord;
}

Delegate _delegate() => Delegate(
  uid: 'd1',
  firstName: 'A',
  middleName: 'B',
  lastName: 'C',
  fullName: 'A B C',
  nationalityID: '1',
  motherName: 'M',
  city: 'Cairo',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990),
  organizationUID: 'org1',
  organizationName: 'Org',
  companyUID: 'co1',
  companyName: 'Co',
  status: DelegateStatus.active,
  delegatePublicId: 'DEL-1',
  allReceiptCodes: const [],
  createdAt: DateTime(2024),
  createdBy: 'admin',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: UserRole.delegate,
);

Widget _app(Widget home, {Locale locale = const Locale('ar')}) => MaterialApp(
  theme: AppTheme.lightTheme(),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: locale,
  home: home,
);

final _arabicLetters = RegExp(r'[\u0600-\u06FF]');

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    EmployeeConsentGate.debugAllowTracking = null;
  });
  tearDown(() => EmployeeConsentGate.debugAllowTracking = true);

  // The long Arabic text on a 360dp phone (M31 / SUNMI width).
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(360 * 3, 760 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  for (final locale in const [Locale('ar'), Locale('en')]) {
    testWidgets(
      'verbatim text in ${locale.languageCode}, accept needs boxes 1 and 3',
      (tester) async {
        phone(tester);
        bool? accepted;
        await tester.pumpWidget(
          _app(
            EmployeeConsentScreen(
              onAccept: (box2) => accepted = box2,
              onNotNow: () {},
              onReadPolicy: () {},
            ),
            locale: locale,
          ),
        );
        final l10n = locale.languageCode == 'ar'
            ? AppLocalizationsAr()
            : AppLocalizationsEn();
        expect(find.text(l10n.employeeConsentTitle), findsOneWidget);
        expect(find.text(l10n.employeeConsentBody), findsOneWidget);
        expect(find.text(l10n.employeeConsentBox1), findsOneWidget);
        expect(find.text(l10n.employeeConsentBox2), findsOneWidget);
        expect(find.text(l10n.employeeConsentBox3), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'no overflow at 360dp');

        if (locale.languageCode == 'en') {
          final texts = tester
              .widgetList<Text>(find.byType(Text))
              .map((t) => t.data ?? '')
              .where(_arabicLetters.hasMatch);
          expect(texts, isEmpty);
        } else {
          expect(l10n.employeeConsentBody, contains('خوادم Google Cloud'));
        }

        final accept = find.byKey(const Key('employee_consent_accept'));
        expect(tester.widget<FilledButton>(accept).onPressed, isNull);
        await tester.tap(find.byKey(const Key('employee_consent_box1')));
        await tester.pump();
        expect(
          tester.widget<FilledButton>(accept).onPressed,
          isNull,
          reason: 'box 3 is required too',
        );
        await tester.ensureVisible(
          find.byKey(const Key('employee_consent_box3')),
        );
        await tester.tap(find.byKey(const Key('employee_consent_box3')));
        await tester.pump();
        expect(tester.widget<FilledButton>(accept).onPressed, isNotNull);
        await tester.tap(accept);
        expect(accepted, isFalse, reason: 'box 2 left off: no GPS');
      },
    );
  }

  testWidgets('gate: not now opens the limited screen and writes nothing', (
    tester,
  ) async {
    phone(tester);
    final remote = _FakeRemote();
    final svc = EmployeeConsentService(remote: remote);
    await tester.pumpWidget(
      _app(
        EmployeeConsentGateView(
          delegate: _delegate(),
          service: svc,
          uid: 'uidA',
          child: const Text('HOME'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsNothing);
    expect(find.byType(EmployeeConsentScreen), findsOneWidget);

    await tester.tap(find.byKey(const Key('employee_consent_not_now')));
    await tester.pumpAndSettle();
    expect(find.byType(EmployeeConsentLimitedScreen), findsOneWidget);
    expect(find.text('HOME'), findsNothing);
    expect(remote.added, isEmpty);
    expect(svc.allowsApp, isFalse);

    await tester.tap(find.byKey(const Key('employee_consent_review')));
    await tester.pumpAndSettle();
    expect(find.byType(EmployeeConsentScreen), findsOneWidget);
  });

  testWidgets('gate: a valid server consent shows the home at once', (
    tester,
  ) async {
    final remote = _FakeRemote()
      ..latestRecord = const ConsentRecord(
        event: ConsentEvent.accept,
        version: kEmployeeConsentVersion,
        readPolicy: true,
        locationDuringWork: false,
        storageAbroad: true,
      );
    final svc = EmployeeConsentService(remote: remote);
    await tester.pumpWidget(
      _app(
        EmployeeConsentGateView(
          delegate: _delegate(),
          service: svc,
          uid: 'uidA',
          child: const Text('HOME'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
    expect(svc.allowsGps, isFalse);
  });

  testWidgets('GPS paused card shows only when box 2 is missing', (
    tester,
  ) async {
    final svc = EmployeeConsentService(remote: _FakeRemote());
    await tester.pumpWidget(
      _app(Scaffold(body: GpsConsentPausedCard(service: svc))),
    );
    expect(
      find.text(AppLocalizationsAr().employeeConsentGpsPaused),
      findsNothing,
    );
    svc.debugSet(
      'u',
      const ConsentRecord(
        event: ConsentEvent.accept,
        version: kEmployeeConsentVersion,
        readPolicy: true,
        locationDuringWork: false,
        storageAbroad: true,
      ),
    );
    await tester.pump();
    expect(
      find.text(AppLocalizationsAr().employeeConsentGpsPaused),
      findsOneWidget,
    );
  });

  testWidgets('live tracking banner: on, off, and hidden outside a session', (
    tester,
  ) async {
    final state = ValueNotifier(const LiveTrackingUiState());
    await tester.pumpWidget(
      _app(
        Scaffold(body: LiveTrackingStatusBanner(state: state)),
        locale: const Locale('en'),
      ),
    );
    final en = AppLocalizationsEn();
    expect(find.text(en.liveTrackingOnBanner), findsNothing);
    expect(find.text(en.liveTrackingOffBanner), findsNothing);
    state.value = const LiveTrackingUiState(sessionActive: true, liveOn: true);
    await tester.pump();
    expect(find.text(en.liveTrackingOnBanner), findsOneWidget);
    state.value = const LiveTrackingUiState(sessionActive: true);
    await tester.pump();
    expect(find.text(en.liveTrackingOffBanner), findsOneWidget);
  });

  // TAS-1082: the version is Latin text inside an Arabic sentence; without an
  // LTR isolate the bidi algorithm showed «v1-12-2026».
  testWidgets('settings: the consent version is an LTR isolate (TAS-1082)', (
    tester,
  ) async {
    final svc = EmployeeConsentService.instance;
    svc.debugSet(
      'd1',
      const ConsentRecord(
        event: ConsentEvent.accept,
        version: kEmployeeConsentVersion,
        readPolicy: true,
        locationDuringWork: true,
        storageAbroad: true,
      ),
    );
    addTearDown(() => svc.debugSet(null, null));
    await tester.pumpWidget(
      _app(EmployeeConsentSettingsPage(delegate: _delegate())),
    );
    final ar = AppLocalizationsAr();
    expect(
      find.text(
        ar.employeeConsentStatusGiven('\u2066$kEmployeeConsentVersion\u2069'),
      ),
      findsOneWidget,
    );
    expect(
      find.text(ar.employeeConsentStatusGiven(kEmployeeConsentVersion)),
      findsNothing,
    );
  });
}
