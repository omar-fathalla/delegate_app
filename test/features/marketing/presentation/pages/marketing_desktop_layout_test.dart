// TAS-1161: branch marketing on a desktop browser gets the navigation rail
// and two panes. The app (any width) and narrow browser windows keep the
// phone layout. Run with SHOTS=<dir> to also write PNGs of each screen.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:bloc_test/bloc_test.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/design/widgets/navigation.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/marketing/data/datasources/marketing_remote_data_source.dart';
import 'package:delegate_app/features/marketing/data/models/floor_verification_model.dart';
import 'package:delegate_app/features/marketing/data/services/branch_preference_service.dart';
import 'package:delegate_app/features/marketing/data/services/floor_verification_service.dart';
import 'package:delegate_app/features/marketing/presentation/bloc/marketing_bloc.dart';
import 'package:delegate_app/features/marketing/presentation/pages/branch_home_screen.dart';
import 'package:delegate_app/features/marketing/presentation/pages/marketing_main_screen.dart';
import 'package:delegate_app/features/marketing/presentation/widgets/branch_desktop_list.dart';
import 'package:delegate_app/features/marketing/presentation/widgets/marketing_home_desktop.dart';
import 'package:delegate_app/features/notifications/presentation/bloc/notification_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NotificationBloc extends MockBloc<NotificationEvent, NotificationState>
    implements NotificationBloc {}

class _MarketingBloc extends MockBloc<MarketingEvent, MarketingState>
    implements MarketingBloc {}

class _PhotoBloc extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _Floor extends Mock implements FloorVerificationService {}

class _Prefs extends Mock implements BranchPreferenceService {}

class _DataSource extends Mock implements MarketingRemoteDataSource {}

DelegateModel _user(UserRole role) => DelegateModel(
  uid: 'marketing123',
  firstName: 'رانيا',
  middleName: 'م',
  lastName: 'تسويق',
  fullName: 'رانيا تسويق',
  nationalityID: '12345678901234',
  motherName: 'Mother',
  city: 'Alexandria',
  phoneNumber: '+201000000000',
  gender: DelegateGender.female,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1995),
  organizationUID: 'org1',
  companyUID: 'comp1',
  organizationName: 'سلسلة تجريبية',
  companyName: 'شركة تجريبية',
  status: DelegateStatus.active,
  delegatePublicId: 'pub123',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'superAdmin',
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

const _a = 'فرع سموحة';
const _b = 'فرع سيدي جابر';

Map<String, dynamic> _row(
  String id,
  String name,
  String branch, {
  bool out = false,
}) => {
  'delegateId': id,
  'fullName': name,
  'companyName': 'شركة ألفا للأغذية',
  'branchName': branch,
  'checkInTime': Timestamp.fromDate(DateTime(2026, 12, 30, 9, 5)),
  if (out) 'checkOutTime': Timestamp.fromDate(DateTime(2026, 12, 30, 13, 10)),
};

final _data = {
  _a: [
    _row('a1', 'أحمد سمير', _a),
    _row('a2', 'منى عادل', _a),
    _row('a3', 'كريم حسن', _a, out: true),
  ],
  _b: [_row('b1', 'هدى فؤاد', _b), _row('b2', 'عمرو خالد', _b)],
};

FloorVerificationItem _check(String id, String branch, String status) =>
    FloorVerificationItem(
      delegateId: id,
      branchName: branch,
      date: '2026-12-30',
      status: status,
      timestamp: DateTime(2026, 12, 30, 10),
      verifiedBy: 'marketing123',
      verifierName: 'رانيا',
    );

void main() {
  late _MarketingBloc bloc;
  late _Prefs prefs;
  late _DataSource ds;
  final shot = GlobalKey();
  final shots = Platform.environment['SHOTS'];

  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
    registerFallbackValue(DateTime(2026));
    registerFallbackValue(LoadBranchPreferences(userId: 'fallback'));
    if (shots != null) {
      final font = File(
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/'
        'material_fonts/MaterialIcons-Regular.otf',
      ).readAsBytesSync();
      final loader = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(font)));
      await loader.load();
    }
  });

  setUp(() async {
    await di.sl.reset();
    SharedPreferences.setMockInitialValues({});
    WebRuntimePolicy.debugIsWebOverride = true;
    bloc = _MarketingBloc();
    whenListen(
      bloc,
      const Stream<MarketingState>.empty(),
      initialState: AllBranchesAttendanceLoaded(
        data: _data,
        favoriteBranches: const [_a, _b],
      ),
    );
    final notifications = _NotificationBloc();
    whenListen(
      notifications,
      const Stream<NotificationState>.empty(),
      initialState: NotificationInitial(),
    );
    final photos = _PhotoBloc();
    whenListen(
      photos,
      const Stream<PhotoPermissionState>.empty(),
      initialState: PhotoPermissionInitial(),
    );
    final checks = {
      'a3': _check('a3', _a, 'verified'),
      'b1': _check('b1', _b, 'verified'),
      'b2': _check('b2', _b, 'missing'),
    };
    final floor = _Floor();
    when(() => floor.getLocalVerifications(any())).thenReturn(checks);
    when(
      () => floor.fetchCloudVerifications(
        date: any(named: 'date'),
        branchNames: any(named: 'branchNames'),
      ),
    ).thenAnswer((_) async => checks);
    prefs = _Prefs();
    when(() => prefs.getFavoriteBranches(any())).thenReturn(const [_a, _b]);
    when(() => prefs.getActiveBranch(any())).thenReturn(null);
    ds = _DataSource();
    when(
      () => ds.watchTodayAttendanceChanges(
        branchNames: any(named: 'branchNames'),
        organizationId: any(named: 'organizationId'),
        date: any(named: 'date'),
      ),
    ).thenAnswer((_) => const Stream.empty());
    when(
      () => ds.getTodayAttendanceForBranches(
        branchNames: any(named: 'branchNames'),
        organizationId: any(named: 'organizationId'),
        date: any(named: 'date'),
        onFirstPaint: any(named: 'onFirstPaint'),
      ),
    ).thenAnswer((_) async => _data);
    di.sl
      ..registerFactory<NotificationBloc>(() => notifications)
      ..registerFactory<MarketingBloc>(() => bloc)
      ..registerFactory<PhotoPermissionBloc>(() => photos)
      ..registerSingleton<FloorVerificationService>(floor)
      ..registerSingleton<BranchPreferenceService>(prefs)
      ..registerSingleton<MarketingRemoteDataSource>(ds)
      ..registerSingleton<SharedPreferences>(
        await SharedPreferences.getInstance(),
      );
  });

  tearDown(() async {
    WebRuntimePolicy.debugReset();
    await di.sl.reset();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> pump(
    WidgetTester tester,
    Size size, {
    UserRole role = UserRole.marketing,
    Locale locale = const Locale('ar'),
    double textScale = 1,
    bool dark = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      RepaintBoundary(
        key: shot,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: dark ? AppTheme.darkTheme() : AppTheme.lightTheme(),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('ar'), Locale('en')],
          locale: locale,
          home: MarketingMainScreen(delegate: _user(role)),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> capture(WidgetTester tester, String name) async {
    if (shots == null) return;
    await tester.runAsync(() async {
      final box =
          shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await box.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$shots/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  Finder rail(String label) => find.descendant(
    of: find.byType(TashilNavigationRail),
    matching: find.text(label),
  );

  void expectDesktop() {
    expect(find.byType(TashilNavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  }

  void expectPhone() {
    expect(find.byType(TashilNavigationRail), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(MarketingHomeDesktop), findsNothing);
    expect(find.byType(BranchDesktopList), findsNothing);
  }

  testWidgets('home at 1440: rail on the right, cards, no quick operations', (
    tester,
  ) async {
    await pump(tester, const Size(1440, 900));
    expectDesktop();
    expect(
      tester.getCenter(find.byType(TashilNavigationRail)).dx,
      greaterThan(720),
    );
    expect(find.byKey(const Key('marketing_home_floor_card')), findsOneWidget);
    // 2 of 5 checked, 1 missing, 2 left.
    expect(
      find.byKey(const ValueKey('marketing_home_remaining_a1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('marketing_home_remaining_a2')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('marketing_home_remaining_a3')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('marketing_home_remaining_b2')),
      findsNothing,
    );
    expect(find.text('1 من 3'), findsOneWidget);
    expect(find.text('1 من 2'), findsOneWidget);
    // The duties card is names only: header (2 texts) + 3 duties.
    expect(
      find.descendant(
        of: find.byKey(const Key('marketing_home_duties')),
        matching: find.byType(Text),
      ),
      findsNWidgets(5),
    );
    await capture(tester, '1-home-1440');
  });

  testWidgets('a branch on the home opens that branch in the branches tab', (
    tester,
  ) async {
    await pump(tester, const Size(1440, 900));
    await tester.tap(find.byKey(const ValueKey('marketing_home_branch_$_b')));
    await settle(tester);
    expect(find.byType(BranchDesktopList), findsOneWidget);
    expect(find.byKey(const Key('floor_check_b1')), findsOneWidget);
    expect(find.byKey(const Key('floor_check_a1')), findsNothing);
  });

  testWidgets('branches at 1440: list beside one open branch, no FAB', (
    tester,
  ) async {
    await pump(tester, const Size(1440, 900));
    await tester.tap(rail('الفروع'));
    await settle(tester);
    expect(find.byKey(const Key('branch_home_add_fab')), findsNothing);
    expect(find.byKey(const Key('branch_desktop_add')), findsOneWidget);
    expect(find.byKey(const Key('floor_check_a1')), findsOneWidget);
    await capture(tester, '2-branches-1440');

    await tester.tap(find.byKey(const ValueKey('branch_desktop_$_b')));
    await settle(tester);
    expect(find.byKey(const Key('floor_check_a1')), findsNothing);
    expect(find.byKey(const Key('floor_check_b1')), findsOneWidget);

    // The filter chips work on the open branch.
    await tester.tap(find.byKey(const Key('floor_filter_${_b}_missing')));
    await settle(tester);
    expect(find.byKey(const Key('floor_check_b1')), findsNothing);
    expect(find.byKey(const Key('floor_check_b2')), findsOneWidget);
  });

  testWidgets('add branch opens in a dialog, not a bottom sheet', (
    tester,
  ) async {
    await pump(tester, const Size(1440, 900));
    await tester.tap(rail('الفروع'));
    await settle(tester);
    await tester.tap(find.byKey(const Key('branch_desktop_add')));
    await settle(tester);
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(BranchPickerBottomSheet),
      ),
      findsOneWidget,
    );
    expect(find.byType(BottomSheet), findsNothing);
    // TAS-1168: the open dialog follows the window down to a phone width; an
    // overflow in its header fails the test by itself.
    tester.view.physicalSize = const Size(360, 800);
    await settle(tester);
    expect(find.byType(CloseButton).hitTestable(), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await settle(tester);
    expect(find.byType(BranchPickerBottomSheet), findsNothing);
  });

  // TAS-1168: beside an open side menu the two columns were about 280dp each.
  testWidgets('home at 840: one column once the menu is open', (tester) async {
    await pump(tester, const Size(840, 1400));
    Rect card(String key) => tester.getRect(find.byKey(Key(key)));
    expect(
      card('marketing_home_branches').top,
      lessThan(card('marketing_home_floor_card').bottom),
    );
    await tester.tap(find.byTooltip('فتح قائمة التنقل'));
    await settle(tester);
    expect(
      card('marketing_home_branches').top,
      greaterThan(card('marketing_home_floor_card').bottom),
    );
    expect(
      card('marketing_home_branches').width,
      card('marketing_home_floor_card').width,
    );
  });

  testWidgets('no branches yet: one card and «إضافة فرع»', (tester) async {
    when(() => prefs.getFavoriteBranches(any())).thenReturn(const []);
    await pump(tester, const Size(1440, 900));
    expect(find.byKey(const Key('marketing_home_no_branches')), findsOneWidget);
    expect(find.byKey(const Key('marketing_home_floor_card')), findsNothing);
    expect(find.text('إضافة فرع'), findsOneWidget);
    await capture(tester, '4-home-empty-1440');
  });

  testWidgets('photos tab keeps its content beside the rail', (tester) async {
    await pump(tester, const Size(1440, 900));
    await tester.tap(rail('التصوير'));
    await settle(tester);
    expectDesktop();
    expect(find.text('أذونات التصوير'), findsWidgets);
    await capture(tester, '6-photos-1440');
  });

  testWidgets('account menu: profile first, settings last', (tester) async {
    await pump(tester, const Size(1440, 900));
    await tester.tap(find.byKey(const Key('marketing_account_menu')));
    await settle(tester);
    double y(String v) =>
        tester.getCenter(find.byKey(ValueKey('marketing_account_$v'))).dy;
    expect(y('profile'), lessThan(y('logout')));
    expect(y('logout'), lessThan(y('settings')));
  });

  testWidgets('the tab stays when the window crosses 840', (tester) async {
    await pump(tester, const Size(1440, 900));
    await tester.tap(rail('الفروع'));
    await settle(tester);
    tester.view.physicalSize = const Size(700, 900);
    await settle(tester);
    expectPhone();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    expect(find.byKey(const Key('branch_home_add_fab')), findsOneWidget);
    tester.view.physicalSize = const Size(1440, 900);
    await settle(tester);
    expectDesktop();
    expect(find.byType(BranchDesktopList), findsOneWidget);
    expect(find.byKey(const Key('branch_home_add_fab')), findsNothing);
  });

  group('phone layout kept', () {
    testWidgets('browser under 840', (tester) async {
      await pump(tester, const Size(839, 900));
      expectPhone();
    });

    testWidgets('double text size in an 840 browser', (tester) async {
      await pump(tester, const Size(840, 900), textScale: 2);
      expectPhone();
    });

    testWidgets('the app, even on a wide screen', (tester) async {
      WebRuntimePolicy.debugIsWebOverride = false;
      await pump(tester, const Size(1440, 900));
      expectPhone();
      await tester.tap(find.text('الفروع').last);
      await settle(tester);
      expectPhone();
      expect(find.byKey(const Key('branch_home_add_fab')), findsOneWidget);
    });

    testWidgets('marketing promotion role in a wide browser', (tester) async {
      await pump(
        tester,
        const Size(1440, 900),
        role: UserRole.marketingPromotion,
      );
      expectPhone();
    });
  });

  // An overflow fails the test by itself.
  for (final (width, scale, locale) in const [
    (840.0, 1.0, 'ar'),
    (840.0, 1.4, 'ar'),
    (1024.0, 1.0, 'ar'),
    (1200.0, 1.0, 'en'),
    (1440.0, 2.0, 'ar'),
    (1920.0, 1.0, 'en'),
  ]) {
    testWidgets('no overflow at $width x$scale $locale', (tester) async {
      await pump(
        tester,
        Size(width, 800),
        textScale: scale,
        locale: Locale(locale),
      );
      expectDesktop();
      await capture(tester, 'w$width-x$scale-home');
      await tester.tap(find.byKey(const Key('marketing_home_floor_cta')));
      await settle(tester);
      expect(find.byType(BranchDesktopList), findsOneWidget);
      await capture(tester, 'w$width-x$scale-branches');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('refresh on the home reads the attendance again', (tester) async {
    await pump(tester, const Size(1440, 900));
    clearInteractions(ds);
    await tester.tap(find.byKey(const Key('marketing_home_refresh')));
    await settle(tester);
    verify(
      () => ds.getTodayAttendanceForBranches(
        branchNames: any(named: 'branchNames'),
        organizationId: any(named: 'organizationId'),
        date: any(named: 'date'),
        onFirstPaint: any(named: 'onFirstPaint'),
      ),
    ).called(1);
  });

  for (final scale in const [1.0, 1.4]) {
    testWidgets('840 x$scale: open rail reaches the other pages, and a past '
        'day fits', (tester) async {
      await pump(tester, const Size(840, 900), textScale: scale);
      expect(rail('المهام'), findsNothing);
      await tester.tap(
        find
            .descendant(
              of: find.byType(TashilNavigationRail),
              matching: find.byType(IconButton),
            )
            .first,
      );
      await settle(tester);
      expect(rail('المهام'), findsOneWidget);
      expect(rail('المخالفات والغرامات'), findsOneWidget);
      await capture(tester, 'open-rail-home-$scale');

      await tester.tap(rail('الفروع'));
      await settle(tester);
      expect(find.byKey(const Key('branch_desktop_add')), findsOneWidget);
      await capture(tester, 'open-rail-branches-$scale');

      // Rail closed again, two panes, yesterday picked.
      await tester.tap(
        find
            .descendant(
              of: find.byType(TashilNavigationRail),
              matching: find.byType(IconButton),
            )
            .first,
      );
      await settle(tester);
      await tester.tap(find.byKey(const Key('branch_home_date')));
      await settle(tester);
      final now = DateTime.now();
      final other = now.day > 1 ? now.day - 1 : now.day + 1;
      await tester.tap(
        find
            .descendant(
              of: find.byType(DatePickerDialog),
              matching: find.text('$other'),
            )
            .first,
      );
      await tester.pump();
      await tester.tap(
        find
            .descendant(
              of: find.byType(DatePickerDialog),
              matching: find.byType(TextButton),
            )
            .last,
      );
      await settle(tester);
      expect(find.text('اليوم'), findsOneWidget);
      await capture(tester, 'past-day-$scale');
    });
  }

  testWidgets('opening a branch from the home goes back to today, with no '
      'search or filter', (tester) async {
    await pump(tester, const Size(1440, 900));
    await tester.tap(rail('الفروع'));
    await settle(tester);
    await tester.tap(find.byKey(const Key('floor_filter_${_a}_verified')));
    await tester.enterText(find.byKey(const Key('branch_home_search')), 'كريم');
    await settle(tester);
    expect(find.byKey(const Key('floor_check_a1')), findsNothing);
    await tester.tap(find.byKey(const Key('branch_home_date')));
    await settle(tester);
    final now = DateTime.now();
    final other = now.day > 1 ? now.day - 1 : now.day + 1;
    Finder inPicker(Finder f) =>
        find.descendant(of: find.byType(DatePickerDialog), matching: f);
    await tester.tap(inPicker(find.text('$other')).first);
    await tester.pump();
    await tester.tap(inPicker(find.byType(TextButton)).last);
    await settle(tester);
    expect(find.text('اليوم'), findsOneWidget);

    await tester.tap(rail('الرئيسية'));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('marketing_home_remaining_a1')));
    await settle(tester);
    expect(find.byKey(const Key('floor_check_a1')), findsOneWidget);
    expect(find.text('اليوم'), findsNothing);
  });

  testWidgets('dark theme', (tester) async {
    await pump(tester, const Size(1440, 900), dark: true);
    expectDesktop();
    await capture(tester, '5-home-dark-1440');
  });
}
