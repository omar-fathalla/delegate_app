// TAS-998: a marketing account with no name (seed-fake-tas854-mk) showed
// «Admin» in its home header and wrote «Admin» as the floor-check verifier.
// With no name the header shows the role name from l10n, in the active
// language only, and «Check» writes «مشرف الصالة».
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:delegate_app/features/marketing/data/datasources/marketing_remote_data_source.dart';
import 'package:delegate_app/features/marketing/data/services/branch_preference_service.dart';
import 'package:delegate_app/features/marketing/data/services/floor_verification_service.dart';
import 'package:delegate_app/features/marketing/presentation/pages/branch_home_screen.dart';
import 'package:delegate_app/features/marketing/presentation/pages/branches_marketing_home_screen.dart';
import 'package:delegate_app/features/marketing/presentation/pages/marketing_home_screen.dart';
import 'package:delegate_app/features/marketing/presentation/pages/marketing_promotion_home_screen.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockFloorVerificationService extends Mock
    implements FloorVerificationService {}

class _MockBranchPreferenceService extends Mock
    implements BranchPreferenceService {}

class _MockMarketingRemoteDataSource extends Mock
    implements MarketingRemoteDataSource {}

final _arabic = RegExp(r'[؀-ۿ]');

DelegateModel _noName(UserRole role, {String fullName = ''}) {
  return DelegateModel(
    uid: 'seed-fake-tas998-mk',
    firstName: '',
    middleName: '',
    lastName: '',
    fullName: fullName,
    nationalityID: '__firebase_auth__:mk@example.com',
    motherName: '',
    city: '',
    phoneNumber: '01500000010',
    gender: DelegateGender.male,
    position: DelegatePosition.supervisor,
    birthDate: null,
    organizationUID: 'org1',
    companyUID: 'comp1',
    organizationName: 'Org',
    companyName: 'Co',
    status: DelegateStatus.approved,
    delegatePublicId: '',
    allReceiptCodes: const [],
    createdAt: DateTime(2026, 1, 1),
    createdBy: 'seed',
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

Widget _app(Widget child, String lang) {
  return MaterialApp(
    theme: AppTheme.lightTheme(),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('ar'), Locale('en')],
    locale: Locale(lang),
    home: Scaffold(body: child),
  );
}

String _textOf(WidgetTester tester, Finder finder) =>
    tester.widget<Text>(finder).data ?? '';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final floor = _MockFloorVerificationService();
    final branchPrefs = _MockBranchPreferenceService();
    when(() => floor.getLocalVerifications(any())).thenReturn({});
    when(() => floor.addListener(any())).thenReturn(null);
    when(() => floor.removeListener(any())).thenReturn(null);
    when(() => branchPrefs.getFavoriteBranches(any())).thenReturn([]);
    when(() => branchPrefs.getActiveBranch(any())).thenReturn(null);

    await di.sl.reset();
    di.sl.registerSingleton<FloorVerificationService>(floor);
    di.sl.registerSingleton<BranchPreferenceService>(branchPrefs);
    di.sl.registerSingleton<MarketingRemoteDataSource>(
      _MockMarketingRemoteDataSource(),
    );
    di.sl.registerSingleton<SharedPreferences>(prefs);
  });

  tearDown(() => di.sl.reset());

  // TAS-1176: with large text on a phone the role label, the date, a section
  // title and the quick tools ran out of their boxes.
  for (final lang in ['ar', 'en']) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('branches marketing home fits 360 x$scale $lang', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 6000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          _app(
            MediaQuery.withClampedTextScaling(
              minScaleFactor: scale,
              maxScaleFactor: scale,
              child: BranchesMarketingHomeScreen(
                delegate: _noName(UserRole.branchesMarketingManager),
                firestore: FakeFirebaseFirestore(),
                onNavigateTab: (_) {},
              ),
            ),
            lang,
          ),
        );
        await tester.pump();
        expect(find.byType(GridView), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  // TAS-1168: the phone ratio made the quick tools as tall as the window.
  for (final (width, perRow) in const [(390.0, 2), (700.0, 2), (1440.0, 4)]) {
    testWidgets('branches marketing home: quick tools at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          BranchesMarketingHomeScreen(
            delegate: _noName(UserRole.branchesMarketingManager),
            firestore: FakeFirebaseFirestore(),
            onNavigateTab: (_) {},
          ),
          'ar',
        ),
      );
      await tester.pump();
      final tiles = find.descendant(
        of: find.byType(GridView),
        matching: find.byType(InkWell),
      );
      expect(tiles, findsNWidgets(4));
      final rects = [for (var i = 0; i < 4; i++) tester.getRect(tiles.at(i))];
      expect(rects.where((r) => r.top == rects.first.top), hasLength(perRow));
      for (final r in rects) {
        expect(r.height, lessThan(170));
      }
    });
  }

  for (final lang in ['en', 'ar']) {
    group('empty name, $lang', () {
      testWidgets('marketing home greets with the role name', (tester) async {
        await tester.pumpWidget(
          _app(
            MarketingHomeScreen(
              delegate: _noName(UserRole.marketing),
              onNavigateTab: (_) {},
            ),
            lang,
          ),
        );
        await tester.pumpAndSettle();

        final greeting = find.textContaining(
          lang == 'en' ? 'Welcome, ' : 'أهلاً بك، ',
        );
        expect(greeting, findsOneWidget);
        final text = _textOf(tester, greeting);
        expect(text, contains(lang == 'en' ? 'Marketing' : 'تسويق'));
        expect(text, isNot(contains('Admin')));
        if (lang == 'en') expect(_arabic.hasMatch(text), isFalse, reason: text);
      });

      testWidgets('marketing promotion home greets with the role name', (
        tester,
      ) async {
        await tester.pumpWidget(
          _app(
            MarketingPromotionHomeScreen(
              delegate: _noName(UserRole.marketingPromotion),
              firestore: FakeFirebaseFirestore(),
              onNavigateTab: (_) {},
            ),
            lang,
          ),
        );
        await tester.pump();

        final greeting = find.textContaining(
          lang == 'en' ? 'Welcome, ' : 'مرحباً بك، ',
        );
        expect(greeting, findsOneWidget);
        final text = _textOf(tester, greeting);
        expect(
          text,
          contains(lang == 'en' ? 'Marketing Promotion' : 'تسويق العروض'),
        );
        expect(text, isNot(contains('Admin')));
        if (lang == 'en') expect(_arabic.hasMatch(text), isFalse, reason: text);
      });

      testWidgets('branches marketing home shows the role name', (
        tester,
      ) async {
        await tester.pumpWidget(
          _app(
            BranchesMarketingHomeScreen(
              delegate: _noName(UserRole.branchesMarketingManager),
              firestore: FakeFirebaseFirestore(),
              onNavigateTab: (_) {},
            ),
            lang,
          ),
        );
        await tester.pump();

        final role = lang == 'en'
            ? 'Branches Marketing Manager'
            : 'مدير تسويق الفروع';
        expect(find.text(role), findsWidgets);
        // The old hard-coded Arabic fallback is gone in both languages.
        expect(find.text('مدير التسويق'), findsNothing);
        expect(find.text('Admin'), findsNothing);
        if (lang == 'en') {
          expect(find.text('Welcome,'), findsOneWidget);
          for (final t in tester.widgetList<Text>(find.text(role))) {
            expect(_arabic.hasMatch(t.data ?? ''), isFalse);
          }
        }
      });
    });
  }

  group('floor check verifier name', () {
    test('an account with no name writes «مشرف الصالة»', () {
      expect(
        floorCheckVerifierName(_noName(UserRole.marketing)),
        'مشرف الصالة',
      );
      expect(
        floorCheckVerifierName(_noName(UserRole.marketing, fullName: '  ')),
        'مشرف الصالة',
      );
    });

    test('a named account writes its own name', () {
      expect(
        floorCheckVerifierName(
          _noName(UserRole.marketing, fullName: 'Mona Adel'),
        ),
        'Mona Adel',
      );
    });
  });
}
