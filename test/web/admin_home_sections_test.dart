import 'dart:io';
// Mobile home (unchanged order) + web-only desktop home grid, with fake data.
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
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
import 'package:delegate_app/web/admin_desktop/admin_desktop_home_web.dart';
import 'package:firebase_core/firebase_core.dart';
// Transitive test helper of firebase_core (fake Firebase app, no network).
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'web_golden.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';

class FakeAdminDashboardBloc
    extends MockBloc<AdminDashboardEvent, AdminDashboardState>
    implements AdminDashboardBloc {}

class _MockRepo extends Mock implements DelegateSubscriptionRepository {}

final sup = Delegate(
  uid: 'test_sup',
  firstName: 'مشرف',
  middleName: '',
  lastName: 'تجريبي',
  fullName: 'مشرف تجريبي',
  nationalityID: '',
  motherName: '',
  city: 'Cairo',
  phoneNumber: '',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1990),
  organizationUID: 'org',
  organizationName: 'فتح الله ماركت',
  companyUID: '',
  companyName: 'energizer',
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

const _orgs = [
  'فتح الله ماركت',
  'جملة ماركت',
  'كارفور',
  'زهران ماركت',
  'سبينس',
];

Future<void> _fonts() async {
  final cairo = FontLoader('Cairo')
    ..addFont(rootBundle.load('assets/fonts/Cairo/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo/Cairo-Bold.ttf'));
  await cairo.load();
  final mi = FontLoader('MaterialIcons')
    ..addFont(
      Future.value(
        ByteData.sublistView(
          File(
            '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ).readAsBytesSync(),
        ),
      ),
    );
  await mi.load();
  final sym =
      FontLoader(
        'packages/material_symbols_icons/MaterialSymbolsRounded',
      )..addFont(
        rootBundle.load(
          'packages/material_symbols_icons/lib/fonts/MaterialSymbolsRounded.ttf',
        ),
      );
  await sym.load();
}

late FakeAdminDashboardBloc bloc;

Widget _app(Widget home, {bool dark = false}) {
  final t = dark ? AppTheme.darkTheme() : AppTheme.lightTheme();
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: t.copyWith(textTheme: t.textTheme.apply(fontFamily: 'Cairo')),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('ar'),
    home: Scaffold(body: home),
  );
}

void _size(WidgetTester t, Size s) {
  t.view.physicalSize = s;
  t.view.devicePixelRatio = 1;
}

void main() {
  setUpAll(() async {
    await _fonts();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    // Silence firebase_auth listener registration (no native side in tests).
    for (final m in ['registerIdTokenListener', 'registerAuthStateListener']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(
            'dev.flutter.pigeon.firebase_auth_platform_interface.FirebaseAuthHostApi.$m',
            (_) async =>
                const StandardMessageCodec().encodeMessage(<Object?>['noop']),
          );
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('noop'),
          (_) async => null,
        );
    SharedPreferences.setMockInitialValues({
      'supervisor_orgs_energizer': _orgs,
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
    bloc = FakeAdminDashboardBloc();
    whenListen(
      bloc,
      const Stream<AdminDashboardState>.empty(),
      initialState: const AdminDashboardLoaded(
        summary: DashboardSummary(
          totalDelegates: 12,
          checkedInToday: 9,
          absentToday: 3,
        ),
      ),
    );
    if (sl.isRegistered<AdminDashboardBloc>())
      sl.unregister<AdminDashboardBloc>();
    sl.registerFactory<AdminDashboardBloc>(() => bloc);
  });

  tearDown(() {
    WebRuntimePolicy.debugReset();
    final v = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    v.resetPhysicalSize();
    v.resetDevicePixelRatio();
  });

  // TAS-600: the mobile home follows the kit like the delegate and the
  // marketing homes: hero (chains inside), today, quick access, promo, then
  // the collapsed duties guide.
  for (final dark in [false, true]) {
    testWidgets('mobile home renders all sections in order (dark=$dark)', (
      t,
    ) async {
      _size(t, const Size(390, 1800));
      await t.pumpWidget(_app(AdminHomeScreen(adminDelegate: sup), dark: dark));
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      final hero = find.byType(AdminHomeHeroCard);
      final chips = find.byType(AdminHomeChainChips);
      final today = find.byType(AdminHomeTodayOverview);
      final quick = find.byType(AdminHomeQuickActions);
      final promo = find.byType(AdminHomePromoCard);
      final duties = find.byType(AdminHomeDutiesGuide);
      for (final f in [hero, chips, today, quick, promo, duties]) {
        expect(f, findsOneWidget);
      }
      double y(Finder f) => t.getTopLeft(f).dy;
      expect(find.descendant(of: hero, matching: chips), findsOneWidget);
      expect(find.descendant(of: hero, matching: duties), findsNothing);
      expect(y(hero) < y(today), isTrue);
      expect(y(today) < y(quick), isTrue);
      expect(y(quick) < y(promo), isTrue);
      expect(y(promo) < y(duties), isTrue);
      // Duties start collapsed so the day's numbers come first.
      expect(find.byType(ExpansionTile), findsOneWidget);
      expect(
        find.text(adminHomeDuties(sup, isArabic: true).first.desc),
        findsNothing,
      );
      await expectWebGolden(
        find.byType(MaterialApp),
        'goldens/home_mobile_390_${dark ? 'dark' : 'light'}.png',
      );
    });
  }

  testWidgets('today card shows the facts as values, absence not in error', (
    t,
  ) async {
    _size(t, const Size(390, 1800));
    await t.pumpWidget(_app(AdminHomeScreen(adminDelegate: sup)));
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    final cs = AppTheme.lightTheme().colorScheme;
    expect(find.byKey(const Key('admin_home_fact_total')), findsOneWidget);
    expect(find.byKey(const Key('admin_home_fact_present')), findsOneWidget);
    final absent = find.byKey(const Key('admin_home_fact_absent'));
    expect(absent, findsOneWidget);
    for (final text in t.widgetList<Text>(
      find.descendant(of: absent, matching: find.byType(Text)),
    )) {
      expect(text.style?.color, isNot(cs.error));
    }
    // 9 of 12 present = 75%.
    expect(find.textContaining('75%'), findsOneWidget);
  });

  testWidgets('quick access cards use primary icons and one card style', (
    t,
  ) async {
    _size(t, const Size(390, 1800));
    await t.pumpWidget(_app(AdminHomeScreen(adminDelegate: sup)));
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    final cs = AppTheme.lightTheme().colorScheme;
    final icons = t.widgetList<AdminHomePrimaryIcon>(
      find.descendant(
        of: find.byType(AdminHomeQuickActions),
        matching: find.byType(AdminHomePrimaryIcon),
      ),
    );
    expect(icons.length, 5);
    final box = t.widget<Container>(
      find.descendant(
        of: find.byType(AdminHomePrimaryIcon).first,
        matching: find.byType(Container),
      ),
    );
    expect((box.decoration as BoxDecoration).color, cs.primary);
  });

  testWidgets('quick access titles fit at 360dp with text scale 1.3', (
    t,
  ) async {
    _size(t, const Size(360, 2000));
    await t.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 2000),
          textScaler: TextScaler.linear(1.3),
        ),
        child: _app(AdminHomeScreen(adminDelegate: sup)),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(t.takeException(), isNull);
    for (final title in ['طلبات المناديب', 'أذونات التصوير', 'تقارير الصور']) {
      final text = find.text(title);
      expect(text, findsOneWidget);
      final painter = TextPainter(
        text: TextSpan(text: title, style: t.widget<Text>(text).style),
        textDirection: TextDirection.rtl,
        textScaler: const TextScaler.linear(1.3),
        maxLines: 2,
      )..layout(maxWidth: t.getSize(text).width);
      expect(painter.didExceedMaxLines, isFalse, reason: '$title is cut');
    }
  });

  for (final web in [false, true]) {
    testWidgets(
      'hero dark mode uses primaryContainer with readable contrast (web=$web)',
      (t) async {
        if (web) WebRuntimePolicy.debugIsWebOverride = true;
        _size(t, const Size(390, 1800));
        await t.pumpWidget(
          _app(AdminHomeScreen(adminDelegate: sup), dark: true),
        );
        for (var i = 0; i < 20; i++) {
          await t.pump(const Duration(milliseconds: 200));
        }
        final cs = AppTheme.darkTheme().colorScheme;
        final box = t.widget<Container>(
          find.byKey(const Key('admin_home_hero')),
        );
        final deco = box.decoration as BoxDecoration;
        expect(deco.color, cs.primaryContainer);
        expect(deco.gradient, isNull);
        final title = t.widget<Text>(find.textContaining('أهلاً بك'));
        expect(title.style!.color, cs.onPrimaryContainer);
        double lum(Color c) => c.computeLuminance();
        final a = lum(cs.onPrimaryContainer), b = lum(cs.primaryContainer);
        final ratio = (a > b ? a + .05 : b + .05) / (a > b ? b + .05 : a + .05);
        expect(ratio, greaterThanOrEqualTo(4.5));
      },
    );
  }

  testWidgets('hero light mode is primary with onPrimary text, no gradient', (
    t,
  ) async {
    _size(t, const Size(390, 1800));
    await t.pumpWidget(_app(AdminHomeScreen(adminDelegate: sup)));
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    final cs = AppTheme.lightTheme().colorScheme;
    final box = t.widget<Container>(find.byKey(const Key('admin_home_hero')));
    expect((box.decoration as BoxDecoration).gradient, isNull);
    expect((box.decoration as BoxDecoration).color, cs.primary);
    expect(
      t.widget<Text>(find.textContaining('أهلاً بك')).style!.color,
      cs.onPrimary,
    );
  });

  final cases = <(Size, bool, String)>[
    (const Size(1280, 1100), false, 'home_desktop_1280_light'),
    (const Size(1600, 1100), true, 'home_desktop_1600_dark'),
    (const Size(1000, 1700), false, 'home_desktop_1000_light'),
  ];
  for (final c in cases) {
    testWidgets('desktop home grid ${c.$3}', (t) async {
      WebRuntimePolicy.debugIsWebOverride = true;
      _size(t, c.$1);
      await t.pumpWidget(_app(AdminDesktopHomeWeb(delegate: sup), dark: c.$2));
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(find.byType(AdminDesktopHomeGridWeb), findsOneWidget);
      expect(find.byType(AdminHomeChainChips), findsOneWidget);
      final hero = t.getRect(find.byType(AdminHomeHeroCard));
      final ov = t.getRect(find.byType(AdminHomeTodayOverview));
      if (c.$1.width >= 1200) {
        expect((hero.top - ov.top).abs() < 30, isTrue, reason: 'same row');
      } else {
        expect(ov.top > hero.bottom, isTrue, reason: 'overview below');
      }
      await expectWebGolden(find.byType(MaterialApp), 'goldens/${c.$3}.png');
    });
  }
}
