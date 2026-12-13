// TAS-888: the chains in the supervisor home welcome card follow the app
// language. The list is cached (memory + SharedPreferences
// `supervisor_orgs_<key>`) in the language of the first load, so the chips
// localize each name again when drawn: a language switch in the same tree,
// or an old cache written in the other language, shows the current language.
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/providers/locale_provider.dart';
import 'package:delegate_app/features/admin/domain/entities/dashboard_summary.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/domain/repositories/delegate_subscription_repository.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_dashboard_bloc.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_dashboard_event.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_dashboard_state.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_home_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:firebase_core/firebase_core.dart';
// Transitive test helper of firebase_core (fake Firebase app, no network).
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDashboardBloc
    extends MockBloc<AdminDashboardEvent, AdminDashboardState>
    implements AdminDashboardBloc {}

class _MockRepo extends Mock implements DelegateSubscriptionRepository {}

// No organizationName and no companyUID, so the background refresh finds
// nothing and the cached list stays on screen.
final _sup = Delegate(
  uid: 'seed-fake-supervisor-alpha',
  firstName: 'Khalid',
  middleName: '',
  lastName: 'Rahman',
  fullName: 'Khalid Rahman',
  nationalityID: '',
  motherName: '',
  city: 'Cairo',
  phoneNumber: '',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1990),
  organizationUID: 'org',
  organizationName: '',
  companyUID: '',
  companyName: 'tas888-co',
  status: DelegateStatus.active,
  delegatePublicId: 'X',
  allReceiptCodes: const [],
  createdAt: DateTime(2024),
  createdBy: 't',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: UserRole.admin,
);

Widget _app(Locale locale, Widget home) => MaterialApp(
  theme: AppTheme.lightTheme(),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: locale,
  home: Scaffold(body: home),
);

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Finder _chip(String text) => find.descendant(
  of: find.byKey(const Key('admin_home_chains')),
  matching: find.text(text),
);

void main() {
  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    for (final m in ['registerIdTokenListener', 'registerAuthStateListener']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(
            'dev.flutter.pigeon.firebase_auth_platform_interface.FirebaseAuthHostApi.$m',
            (_) async =>
                const StandardMessageCodec().encodeMessage(<Object?>['noop']),
          );
    }
    // Cache written while the app was English.
    SharedPreferences.setMockInitialValues({
      'supervisor_orgs_tas888-co': [
        'Fathalla Market',
        'Carrefour',
        'Fake Test Organization',
      ],
    });
    final prefs = await SharedPreferences.getInstance();
    if (!sl.isRegistered<LocaleProvider>()) {
      sl.registerSingleton<LocaleProvider>(LocaleProvider(prefs));
    }
    final repo = _MockRepo();
    when(
      () => repo.getSubscriptionRequestsStream(
        statusFilter: any(named: 'statusFilter'),
        organizationUID: any(named: 'organizationUID'),
        companyUID: any(named: 'companyUID'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) => Stream.value(<DelegateSubscriptionRequest>[]));
    if (!sl.isRegistered<DelegateSubscriptionRepository>()) {
      sl.registerSingleton<DelegateSubscriptionRepository>(repo);
    }
    registerFallbackValue(
      const LoadDashboard(organizationUID: '', companyUID: ''),
    );
  });

  setUp(() {
    final bloc = _FakeDashboardBloc();
    whenListen(
      bloc,
      const Stream<AdminDashboardState>.empty(),
      initialState: const AdminDashboardLoaded(
        summary: DashboardSummary(
          totalDelegates: 1,
          checkedInToday: 1,
          absentToday: 0,
        ),
      ),
    );
    if (sl.isRegistered<AdminDashboardBloc>()) {
      sl.unregister<AdminDashboardBloc>();
    }
    sl.registerFactory<AdminDashboardBloc>(() => bloc);
  });

  testWidgets('home: an English cache shows Arabic chains in Arabic, and a '
      'switch to English in the same tree shows English', (t) async {
    t.view.physicalSize = const Size(390, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);

    final home = AdminHomeScreen(adminDelegate: _sup);
    await t.pumpWidget(_app(const Locale('ar'), home));
    await _settle(t);
    expect(_chip('فتح الله ماركت'), findsOneWidget);
    expect(_chip('كارفور'), findsOneWidget);
    expect(_chip('Fake Test Organization'), findsOneWidget);
    expect(_chip('Fathalla Market'), findsNothing);
    expect(_chip('Carrefour'), findsNothing);

    await t.pumpWidget(_app(const Locale('en'), home));
    await _settle(t);
    expect(_chip('Fathalla Market'), findsOneWidget);
    expect(_chip('Carrefour'), findsOneWidget);
    expect(_chip('Fake Test Organization'), findsOneWidget);
    expect(_chip('فتح الله ماركت'), findsNothing);

    await t.pumpWidget(_app(const Locale('ar'), home));
    await _settle(t);
    expect(_chip('فتح الله ماركت'), findsOneWidget);
    expect(_chip('Fathalla Market'), findsNothing);
  });

  testWidgets('chips: the same chain in both languages shows once', (t) async {
    await t.pumpWidget(
      _app(
        const Locale('en'),
        AdminHomeChainChips(
          organizations: const ['فتح الله ماركت', 'Fathalla Market', 'زهران'],
          foreground: Colors.black,
          adminDelegate: _sup,
        ),
      ),
    );
    expect(_chip('Fathalla Market'), findsOneWidget);
    expect(_chip('Zahran Market'), findsOneWidget);
    expect(_chip('فتح الله ماركت'), findsNothing);
  });
}
