import 'package:delegate_app/core/design/app_theme.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delegate_app/core/cubit/theme_cubit.dart';
import 'package:delegate_app/core/services/analytics_service.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/providers/locale_provider.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/settings/presentation/pages/settings_screen.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/main.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';

Delegate _user(UserRole role) => Delegate(
  uid: '1',
  firstName: 'Ahmed',
  middleName: 'Ali',
  lastName: 'Hassan',
  fullName: 'Ahmed Ali Hassan',
  nationalityID: '12345',
  motherName: 'Mother',
  city: 'Cairo',
  phoneNumber: '01234567890',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990, 1, 1),
  organizationUID: 'org1',
  organizationName: 'Org',
  companyUID: 'comp1',
  companyName: 'Comp',
  status: DelegateStatus.active,
  delegatePublicId: 'DEL-1',
  allReceiptCodes: const [],
  createdAt: DateTime(2024, 1, 1),
  createdBy: 'admin',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
);

final tDelegate = _user(UserRole.delegate);

Future<void> setupDI() async {
  sl.allowReassignment = true;
  if (!sl.isRegistered<SharedPreferences>()) {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    sl.registerLazySingleton<SharedPreferences>(() => prefs);
  }
  if (!sl.isRegistered<LocaleProvider>()) {
    sl.registerLazySingleton(() => LocaleProvider(sl<SharedPreferences>()));
    localeProvider = sl<LocaleProvider>();
  }
  if (!sl.isRegistered<ThemeCubit>()) {
    sl.registerLazySingleton(() => ThemeCubit(sl<SharedPreferences>()));
  }
}

/// TAS-358: the logout row stays for staff roles; the field delegate logs
/// out from the navigation menu instead. Tests that use the row run as HR.
final tStaff = _user(UserRole.hr);

Widget buildSettingsScreen({Delegate? who}) {
  return BlocProvider<ThemeCubit>.value(
    value: sl<ThemeCubit>(),
    child: MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: SettingsScreen(delegate: who ?? tStaff),
    ),
  );
}

void main() {
  setUpAll(() async {
    await setupDI();
  });

  group('SettingsScreen', () {
    // The list is lazy; a tall view builds every row (TAS-387 layout).
    setUp(() {
      final binding = TestWidgetsFlutterBinding.ensureInitialized();
      binding.platformDispatcher.views.first.physicalSize = const Size(
        800,
        2600,
      );
      binding.platformDispatcher.views.first.devicePixelRatio = 1;
    });
    tearDown(() {
      TestWidgetsFlutterBinding.ensureInitialized()
          .platformDispatcher
          .views
          .first
          .resetPhysicalSize();
    });

    testWidgets('renders settings screen with key elements', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildSettingsScreen());
      await tester.pumpAndSettle();

      // TAS-387: language, theme mode, contrast and colour on the page.
      expect(find.byKey(const Key('settings_language')), findsOneWidget);
      expect(find.byKey(const Key('settings_theme_mode')), findsOneWidget);
      expect(find.byKey(const Key('settings_contrast')), findsOneWidget);
      expect(find.byKey(const Key('settings_colors')), findsOneWidget);
      // Logout tile is visible
      expect(find.byKey(const Key('settings_logout')), findsOneWidget);
    });

    testWidgets('usage statistics switch: on by default, saved off (TAS-683)', (
      tester,
    ) async {
      AnalyticsService.debugReset();
      addTearDown(AnalyticsService.debugReset);
      await tester.pumpWidget(buildSettingsScreen(who: tDelegate));
      await tester.pumpAndSettle();
      final tile = find.byKey(const Key('settings_usage_analytics'));
      await tester.ensureVisible(tile);
      expect(find.text('Share usage statistics'), findsOneWidget);
      expect(tester.widget<SwitchListTile>(tile).value, isTrue);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(tile).value, isFalse);
      expect(AnalyticsService.userOptIn.value, isFalse);
      expect(
        sl<SharedPreferences>().getBool(AnalyticsService.prefsKey),
        isFalse,
      );
    });

    testWidgets('renders AppBar with back button by default', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildSettingsScreen());
      await tester.pumpAndSettle();

      expect(find.byType(AppBar), findsOneWidget);
      // TAS-358 (F-18): the official BackButton (named for screen readers).
      expect(find.byType(BackButton), findsOneWidget);
    });

    testWidgets('theme mode is chosen on the page (TAS-387)', (tester) async {
      await tester.pumpWidget(buildSettingsScreen());
      await tester.pumpAndSettle();
      final themeCubit = sl<ThemeCubit>();
      for (final (m, icon) in [
        (ThemeMode.dark, Symbols.dark_mode_rounded),
        (ThemeMode.light, Symbols.light_mode_rounded),
        (ThemeMode.system, Symbols.brightness_auto_rounded),
      ]) {
        final item = find.descendant(
          of: find.byKey(const Key('settings_theme_mode')),
          matching: find.byIcon(icon),
        );
        await tester.ensureVisible(item);
        await tester.tap(item);
        await tester.pumpAndSettle();
        expect(themeCubit.state.themeMode, m);
      }
      // No sheet or dialog any more.
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('contrast is saved on the cubit (TAS-387)', (tester) async {
      await tester.pumpWidget(buildSettingsScreen());
      await tester.pumpAndSettle();
      final themeCubit = sl<ThemeCubit>();
      final high = find.descendant(
        of: find.byKey(const Key('settings_contrast')),
        matching: find.text('High'),
      );
      await tester.ensureVisible(high);
      await tester.tap(high);
      await tester.pumpAndSettle();
      expect(themeCubit.state.contrast, TashilContrast.high);
      themeCubit.setContrast(TashilContrast.standard);
    });

    testWidgets('tapping logout shows confirmation dialog', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildSettingsScreen());
      await tester.pumpAndSettle();

      final logoutTile = find.byKey(const Key('settings_logout'));
      await tester.ensureVisible(logoutTile);
      await tester.pumpAndSettle();

      // Tap the logout tile
      await tester.tap(logoutTile);
      await tester.pumpAndSettle();

      // Confirmation modal should appear
      expect(find.textContaining('Log out?'), findsOneWidget);
    });

    testWidgets('logout dialog has cancel and confirm buttons', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildSettingsScreen());
      await tester.pumpAndSettle();

      final logoutTile = find.byKey(const Key('settings_logout'));
      await tester.ensureVisible(logoutTile);
      await tester.pumpAndSettle();

      await tester.tap(logoutTile);
      await tester.pumpAndSettle();

      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Log out'), findsWidgets);
    });

    testWidgets('tapping cancel closes logout dialog', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildSettingsScreen());
      await tester.pumpAndSettle();

      final logoutTile = find.byKey(const Key('settings_logout'));
      await tester.ensureVisible(logoutTile);
      await tester.pumpAndSettle();

      await tester.tap(logoutTile);
      await tester.pumpAndSettle();

      expect(find.textContaining('Log out?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Log out?'), findsNothing);
    });

    testWidgets('color picker circles are rendered', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildSettingsScreen());
      await tester.pumpAndSettle();

      // Five seed colours as 48dp icon buttons.
      expect(
        find.descendant(
          of: find.byKey(const Key('settings_colors')),
          matching: find.byType(IconButton),
        ),
        findsNWidgets(5),
      );
    });

    testWidgets('TAS-358: no logout row for the field delegate', (
      tester,
    ) async {
      await tester.pumpWidget(buildSettingsScreen(who: tDelegate));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings_logout')), findsNothing);
      expect(find.byIcon(Icons.logout_rounded), findsNothing);
    });

    testWidgets('TAS-358: staff roles keep the logout row', (tester) async {
      for (final role in [
        UserRole.hr,
        UserRole.admin,
        UserRole.accountant,
        UserRole.marketing,
        UserRole.superAdmin,
      ]) {
        await tester.pumpWidget(buildSettingsScreen(who: _user(role)));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('settings_logout')),
          findsOneWidget,
          reason: '$role',
        );
      }
    });

    testWidgets('TAS-358: language is a connected ButtonGroup and rows are '
        'ListTiles', (tester) async {
      await tester.pumpWidget(buildSettingsScreen());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings_language')), findsOneWidget);
      expect(find.byType(ListTile), findsWidgets);
    });
  });

  // TAS-844: a snackbar shown on another tab stays when Settings opens
  // (TAS-593) and floats over the bottom of the page. The logout row is the
  // last item, so it must scroll clear of the bar and stay tappable.
  group('TAS-844: logout row under a snackbar', () {
    const short = 'تم تحديث بيانات الغرامات';
    const long =
        'تعذّر تحديث بيانات الغرامات دلوقتي، اتأكد من الاتصال بالإنترنت '
        'وجرّب تاني بعد شوية، ولو المشكلة فضلت كلّم الدعم الفني';

    // A phone (411x914dp, like the M31), tall enough that Settings scrolls.
    Future<void> openSettingsFromTab(
      WidgetTester t, {
      String? message,
      double textScale = 1,
    }) async {
      t.view.physicalSize = const Size(411, 914);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        BlocProvider<ThemeCubit>.value(
          value: sl<ThemeCubit>(),
          child: MaterialApp(
            theme: TashilTheme.light(),
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(
                c,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (c) => Center(
                  child: TextButton(
                    onPressed: () {
                      if (message != null) showTashilSnackBar(c, message);
                      Navigator.of(c).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SettingsScreen(delegate: tStaff),
                        ),
                      );
                    },
                    child: const Text('tab'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('tab'));
      await t.pumpAndSettle();
      // Scroll to the end of the page.
      await t.drag(
        find.byKey(const Key('settings_list')),
        const Offset(0, -4000),
      );
      await t.pumpAndSettle();
    }

    Future<void> expectLogoutClearAndTappable(WidgetTester t) async {
      final tile = find.byKey(const Key('settings_logout'));
      expect(tile, findsOneWidget);
      final tileRect = t.getRect(tile);
      final screen = Offset.zero & t.view.physicalSize;
      expect(screen.contains(tileRect.bottomCenter), isTrue);
      final bar = find.byType(SnackBar);
      if (bar.evaluate().isNotEmpty) {
        final barRect = t.getRect(bar);
        expect(
          tileRect.bottom,
          lessThanOrEqualTo(barRect.top),
          reason: 'logout $tileRect must end above the snackbar $barRect',
        );
      }
      // The tap must reach the row, not the snackbar on top of it.
      final hit = t.hitTestOnBinding(tileRect.center);
      final rowBox = t.renderObject(
        find.descendant(of: tile, matching: find.byType(InkWell)).first,
      );
      expect(
        hit.path.any((e) => identical(e.target, rowBox)),
        isTrue,
        reason: 'hit test at the row centre must reach the row',
      );
      await t.tap(tile);
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
    }

    Future<void> closeSnackBar(WidgetTester t) async {
      Navigator.of(t.element(find.byType(AlertDialog))).pop();
      await t.pumpAndSettle();
      await t.tap(find.byIcon(Icons.close_rounded));
      await t.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
    }

    testWidgets('one-line snackbar from another tab', (t) async {
      await openSettingsFromTab(t, message: short);
      expect(find.text(short), findsOneWidget, reason: 'it stays (TAS-593)');
      await expectLogoutClearAndTappable(t);
      await closeSnackBar(t);
    });

    testWidgets('long (three-line) snackbar from another tab', (t) async {
      await openSettingsFromTab(t, message: long);
      expect(find.text(long), findsOneWidget);
      // Taller than the one-line bar: the clearance covers it too.
      expect(
        t.getSize(find.text(long)).height,
        greaterThan(t.getSize(find.byIcon(Icons.close_rounded)).height * 2),
      );
      await expectLogoutClearAndTappable(t);
      await closeSnackBar(t);
    });

    testWidgets('long snackbar with large text (150%)', (t) async {
      await openSettingsFromTab(t, message: long, textScale: 1.5);
      expect(find.text(long), findsOneWidget);
      await expectLogoutClearAndTappable(t);
      await closeSnackBar(t);
    });

    testWidgets('snackbar shown while already at the end of Settings', (
      t,
    ) async {
      await openSettingsFromTab(t);
      expect(find.byType(SnackBar), findsNothing);
      // E.g. a setting on this page that confirms with a snackbar.
      showTashilSnackBar(
        t.element(find.byKey(const Key('settings_list'))),
        short,
      );
      await t.pumpAndSettle();
      expect(find.text(short), findsOneWidget);
      await expectLogoutClearAndTappable(t);
      await closeSnackBar(t);
    });

    testWidgets('no snackbar: no extra room, row tappable', (t) async {
      await openSettingsFromTab(t);
      expect(find.byType(SnackBar), findsNothing);
      final list = t.widget<ListView>(find.byKey(const Key('settings_list')));
      expect((list.padding! as EdgeInsetsDirectional).bottom, TashilSpacing.xl);
      await expectLogoutClearAndTappable(t);
    });

    testWidgets('room goes away when the snackbar is closed', (t) async {
      await openSettingsFromTab(t, message: short);
      ListView list() =>
          t.widget<ListView>(find.byKey(const Key('settings_list')));
      expect(
        (list().padding! as EdgeInsetsDirectional).bottom,
        TashilSpacing.xl + kTashilSnackBarClearance,
      );
      await t.tap(find.byIcon(Icons.close_rounded));
      await t.pumpAndSettle();
      expect(
        (list().padding! as EdgeInsetsDirectional).bottom,
        TashilSpacing.xl,
      );
    });
  });
}
