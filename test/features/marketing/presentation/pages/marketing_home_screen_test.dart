import 'dart:async';

import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/widgets/skeleton.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/marketing/presentation/pages/marketing_home_screen.dart';
import 'package:delegate_app/features/marketing/data/services/floor_verification_service.dart';
import 'package:delegate_app/features/marketing/data/services/branch_preference_service.dart';
import 'package:delegate_app/features/marketing/data/datasources/marketing_remote_data_source.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/injection_container.dart' as di;

class MockFloorVerificationService extends Mock
    implements FloorVerificationService {}

class MockBranchPreferenceService extends Mock
    implements BranchPreferenceService {}

class MockMarketingRemoteDataSource extends Mock
    implements MarketingRemoteDataSource {}

DelegateModel _createDelegate({
  required UserRole role,
  String uid = 'marketing123',
  String name = 'رانيا',
}) {
  return DelegateModel(
    uid: uid,
    firstName: 'رانيا',
    middleName: 'M',
    lastName: 'تسويق',
    fullName: name,
    nationalityID: '12345678901234',
    motherName: 'Mother',
    city: 'Alexandria',
    phoneNumber: '+201000000000',
    gender: DelegateGender.female,
    position: DelegatePosition.promoter,
    birthDate: DateTime(1995, 1, 1),
    organizationUID: 'org1',
    companyUID: 'comp1',
    organizationName: 'سوبر ماركت فتح الله',
    companyName: 'شركة تجريبية',
    status: DelegateStatus.active,
    delegatePublicId: 'pub123',
    allReceiptCodes: const [],
    createdAt: DateTime(2026, 1, 1),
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
}

Widget _buildTestApp(Widget child) {
  return MaterialApp(
    theme: AppTheme.lightTheme(),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('ar'), Locale('en')],
    locale: const Locale('ar'),
    home: Scaffold(body: child),
  );
}

void main() {
  late MockFloorVerificationService mockFloorService;
  late MockBranchPreferenceService mockPrefService;
  late MockMarketingRemoteDataSource mockRemoteDataSource;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();

    mockFloorService = MockFloorVerificationService();
    mockPrefService = MockBranchPreferenceService();
    mockRemoteDataSource = MockMarketingRemoteDataSource();

    when(() => mockFloorService.getLocalVerifications(any())).thenReturn({});
    when(() => mockFloorService.addListener(any())).thenReturn(null);
    when(() => mockFloorService.removeListener(any())).thenReturn(null);
    when(() => mockPrefService.getFavoriteBranches(any())).thenReturn([]);
    when(() => mockPrefService.getActiveBranch(any())).thenReturn(null);

    if (di.sl.isRegistered<FloorVerificationService>()) {
      di.sl.unregister<FloorVerificationService>();
    }
    if (di.sl.isRegistered<BranchPreferenceService>()) {
      di.sl.unregister<BranchPreferenceService>();
    }
    if (di.sl.isRegistered<MarketingRemoteDataSource>()) {
      di.sl.unregister<MarketingRemoteDataSource>();
    }
    if (di.sl.isRegistered<SharedPreferences>()) {
      di.sl.unregister<SharedPreferences>();
    }

    di.sl.registerSingleton<FloorVerificationService>(mockFloorService);
    di.sl.registerSingleton<BranchPreferenceService>(mockPrefService);
    di.sl.registerSingleton<MarketingRemoteDataSource>(mockRemoteDataSource);
    di.sl.registerSingleton<SharedPreferences>(prefs);
  });

  tearDown(() {
    if (di.sl.isRegistered<FloorVerificationService>()) {
      di.sl.unregister<FloorVerificationService>();
    }
    if (di.sl.isRegistered<BranchPreferenceService>()) {
      di.sl.unregister<BranchPreferenceService>();
    }
    if (di.sl.isRegistered<MarketingRemoteDataSource>()) {
      di.sl.unregister<MarketingRemoteDataSource>();
    }
    if (di.sl.isRegistered<SharedPreferences>()) {
      di.sl.unregister<SharedPreferences>();
    }
  });

  testWidgets(
    'MarketingHomeScreen quick access: permissions card opens tab 2, no Private Label card',
    (tester) async {
      int? navigatedTab;
      final delegate = _createDelegate(role: UserRole.marketing);

      await tester.pumpWidget(
        _buildTestApp(
          MarketingHomeScreen(
            delegate: delegate,
            onNavigateTab: (tab) => navigatedTab = tab,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Welcome banner
      expect(find.textContaining('أهلاً بك، رانيا'), findsOneWidget);

      // TAS-1132: Private Label moved out of the app.
      expect(find.text('Private Label'), findsNothing);

      final permissions = find.byKey(const Key('marketing_quick_permissions'));
      await tester.ensureVisible(permissions);
      await tester.tap(permissions);
      await tester.pumpAndSettle();
      expect(navigatedTab, equals(2));
    },
  );

  testWidgets(
    'MarketingHomeScreen quick action card "تسجيل مخالفة" exists and does not switch tabs',
    (tester) async {
      int? navigatedTab;
      final delegate = _createDelegate(role: UserRole.marketing);

      await tester.pumpWidget(
        _buildTestApp(
          MarketingHomeScreen(
            delegate: delegate,
            onNavigateTab: (tab) => navigatedTab = tab,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('المخالفات'), findsOneWidget);
      expect(find.text('تسجيل ومتابعة'), findsOneWidget);

      // Navigated tab should remain null when tapping the penalties card
      // (since it pushes CompanyPenaltiesSettingsPage rather than tab switching)
      expect(navigatedTab, isNull);
    },
  );

  group('back on the home tab after the branches changed (TAS-1133)', () {
    late List<String> favorites;
    late List<
      (List<String>, Completer<Map<String, List<Map<String, dynamic>>>>)
    >
    calls;

    Map<String, List<Map<String, dynamic>>> records(String branch, int n) => {
      branch: [
        for (var i = 0; i < n; i++)
          {
            'delegateId': '$branch-$i',
            'fullName': 'مندوب $i',
            'branchName': branch,
          },
      ],
    };

    Future<void> show(WidgetTester tester, {required bool isActive}) async {
      await tester.pumpWidget(
        _buildTestApp(
          MarketingHomeScreen(
            delegate: _createDelegate(role: UserRole.marketing),
            onNavigateTab: (_) {},
            isActive: isActive,
          ),
        ),
      );
      await tester.pump();
    }

    /// Leaves the tab, picks [branches] there and comes back.
    Future<void> pickAndReturn(
      WidgetTester tester,
      List<String> branches,
    ) async {
      await show(tester, isActive: false);
      favorites = branches;
      await show(tester, isActive: true);
    }

    Finder inCard(String number) => find.descendant(
      of: find.byKey(const Key('marketing_home_floor_card')),
      matching: find.text(Bidi.ltr(number)),
    );
    final skeleton = find.descendant(
      of: find.byKey(const Key('marketing_home_floor_card')),
      matching: find.byWidgetPredicate(
        (w) => w is SkeletonSwitcher && w.loading,
      ),
    );
    const none = 'مفيش حضور متسجل النهارده في فروعك';

    setUp(() {
      registerFallbackValue(DateTime(2026));
      favorites = [];
      calls = [];
      when(
        () => mockPrefService.getFavoriteBranches(any()),
      ).thenAnswer((_) => [...favorites]);
      when(
        () => mockFloorService.fetchCloudVerifications(
          date: any(named: 'date'),
          branchNames: any(named: 'branchNames'),
        ),
      ).thenAnswer((_) async => {});
      when(
        () => mockRemoteDataSource.getTodayAttendanceForBranches(
          branchNames: any(named: 'branchNames'),
          organizationId: any(named: 'organizationId'),
          date: any(named: 'date'),
          onFirstPaint: any(named: 'onFirstPaint'),
        ),
      ).thenAnswer((i) {
        final c = Completer<Map<String, List<Map<String, dynamic>>>>();
        calls.add((i.namedArguments[#branchNames] as List<String>, c));
        return c.future;
      });
    });

    testWidgets('first branch: skeleton, then its attendance', (tester) async {
      await show(tester, isActive: true);
      expect(find.textContaining(none), findsOneWidget);

      await pickAndReturn(tester, ['A']);
      expect(calls.single.$1, ['A']);
      expect(skeleton, findsWidgets);

      calls.single.$2.complete(records('A', 7));
      await tester.pumpAndSettle();
      expect(inCard('7'), findsWidgets);
      expect(find.textContaining(none), findsNothing);
    });

    testWidgets('other branch: the old numbers and cache are not shown', (
      tester,
    ) async {
      favorites = ['A'];
      await show(tester, isActive: true);
      calls.single.$2.complete(records('A', 7));
      await tester.pumpAndSettle();

      await pickAndReturn(tester, ['B']);
      // Past the switcher's fade; the skeleton itself never settles.
      await tester.pump(const Duration(seconds: 1));
      expect(inCard('7'), findsNothing);
      expect(skeleton, findsWidgets);
      calls.last.$2.complete(records('B', 4));
      await tester.pumpAndSettle();
      expect(inCard('4'), findsWidgets);
    });

    testWidgets('last branch removed: no attendance left', (tester) async {
      favorites = ['A'];
      await show(tester, isActive: true);
      calls.single.$2.complete(records('A', 7));
      await tester.pumpAndSettle();

      await pickAndReturn(tester, []);
      await tester.pumpAndSettle();
      expect(calls, hasLength(1));
      expect(inCard('7'), findsNothing);
      expect(find.textContaining(none), findsOneWidget);
    });

    testWidgets('same branches: no new read', (tester) async {
      favorites = ['A'];
      await show(tester, isActive: true);
      calls.single.$2.complete(records('A', 7));
      await tester.pumpAndSettle();

      await pickAndReturn(tester, ['A']);
      expect(calls, hasLength(1));
      expect(inCard('7'), findsWidgets);
    });

    testWidgets('a failed read says so and is retried on the next return', (
      tester,
    ) async {
      await show(tester, isActive: true);
      await pickAndReturn(tester, ['A']);
      calls.single.$2.completeError(Exception('offline'));
      await tester.pumpAndSettle();
      expect(find.textContaining(none), findsNothing);
      expect(find.textContaining('تعذّر تحميل الحضور'), findsOneWidget);

      await pickAndReturn(tester, ['A']);
      expect(calls, hasLength(2));
      calls.last.$2.complete(records('A', 7));
      await tester.pumpAndSettle();
      expect(inCard('7'), findsWidgets);
    });

    testWidgets('a slow older read never replaces the newer one', (
      tester,
    ) async {
      favorites = ['A'];
      await show(tester, isActive: true);
      await pickAndReturn(tester, ['B']);
      calls.last.$2.complete(records('B', 4));
      await tester.pumpAndSettle();
      calls.first.$2.complete(records('A', 7));
      await tester.pumpAndSettle();
      expect(inCard('4'), findsWidgets);
      expect(inCard('7'), findsNothing);
      final cache = prefs.getKeys().singleWhere(
        (k) => k.startsWith('mkt_today_records_'),
      );
      expect(prefs.getString(cache), contains('"branches":["B"]'));
    });
  });
}
