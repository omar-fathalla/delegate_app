import 'dart:math' as math;

// TAS-1038: «إزالة الفرع من القائمة» confirm. The old sheet painted the
// confirm label and icon in `error` on an `error` fill, so the button looked
// empty. Now an M3 AlertDialog with readable text buttons on every width.
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:delegate_app/features/marketing/presentation/bloc/marketing_bloc.dart';
import 'package:delegate_app/features/marketing/presentation/pages/branch_home_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/marketing/data/services/floor_verification_service.dart';
import 'package:delegate_app/features/marketing/data/services/branch_preference_service.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/injection_container.dart' as di;

class MockFloorVerificationService extends Mock
    implements FloorVerificationService {}

class MockBranchPreferenceService extends Mock
    implements BranchPreferenceService {}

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

Widget _buildTestApp(
  Widget child, {
  Locale locale = const Locale('ar'),
  ThemeData? theme,
}) {
  return MaterialApp(
    theme: theme ?? AppTheme.lightTheme(),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('ar'), Locale('en')],
    locale: locale,
    home: Scaffold(body: child),
  );
}

class MockMarketingBloc extends MockBloc<MarketingEvent, MarketingState>
    implements MarketingBloc {}

void main() {
  const branch = 'فرع الاختبار';
  late MockMarketingBloc bloc;

  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
    registerFallbackValue(DateTime(2026));
    registerFallbackValue(
      const RemoveFavoriteBranch(userId: 'x', branchName: 'x'),
    );
  });

  setUp(() async {
    await di.sl.reset();
    bloc = MockMarketingBloc();
    whenListen(
      bloc,
      const Stream<MarketingState>.empty(),
      initialState: AllBranchesAttendanceLoaded(
        data: {
          branch: [
            {
              'delegateId': 'd1',
              'fullName': 'مندوب تجريبي',
              'branchName': branch,
            },
          ],
        },
        favoriteBranches: const [branch],
      ),
    );
    final floor = MockFloorVerificationService();
    when(() => floor.getLocalVerifications(any())).thenReturn({});
    when(
      () => floor.fetchCloudVerifications(
        date: any(named: 'date'),
        branchNames: any(named: 'branchNames'),
      ),
    ).thenAnswer((_) async => {});
    final prefs = MockBranchPreferenceService();
    when(() => prefs.getFavoriteBranches(any())).thenReturn(const [branch]);
    when(() => prefs.getActiveBranch(any())).thenReturn(null);
    di.sl.registerFactory<MarketingBloc>(() => bloc);
    di.sl.registerSingleton<FloorVerificationService>(floor);
    di.sl.registerSingleton<BranchPreferenceService>(prefs);
  });

  tearDown(() async => di.sl.reset());

  Future<void> openConfirm(
    WidgetTester tester, {
    Locale locale = const Locale('ar'),
    ThemeData? theme,
    Size size = const Size(1080, 2340),
    double dpr = 3,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
    final originalOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      // Ahem renders Arabic much wider than Cairo; only overflow is ignored.
      if (details.exceptionAsString().contains('RenderFlex overflowed')) {
        return;
      }
      originalOnError?.call(details);
    };
    addTearDown(() => FlutterError.onError = originalOnError);

    await tester.pumpWidget(
      _buildTestApp(
        BranchHomeScreen(
          marketingUser: _createDelegate(role: UserRole.marketing),
        ),
        locale: locale,
        theme: theme,
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('branch_menu_$branch')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.text(
        locale.languageCode == 'ar'
            ? 'إزالة الفرع من القائمة'
            : 'Remove branch from list',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  }

  Finder confirm() =>
      find.byKey(const ValueKey('branchHome.confirmRemoveBranch'));
  Finder cancel() =>
      find.byKey(const ValueKey('branchHome.cancelRemoveBranch'));

  void expectReadable(WidgetTester tester, Finder button) {
    final dialogBg = Theme.of(tester.element(button)).colorScheme;
    final text = tester.widget<Text>(
      find.descendant(of: button, matching: find.byType(Text)),
    );
    final style = DefaultTextStyle.of(
      tester.element(find.descendant(of: button, matching: find.byType(Text))),
    ).style.merge(text.style);
    final fg = style.color!;
    // The confirm label must not be drawn in the colour of what it sits on.
    expect(fg, isNot(dialogBg.surfaceContainerHigh));
    expect(fg, isNot(dialogBg.surface));
    final ratio = _contrast(fg, dialogBg.surfaceContainerHigh);
    expect(ratio, greaterThanOrEqualTo(3.0), reason: 'contrast $ratio');
  }

  for (final dark in [false, true]) {
    testWidgets('Arabic: readable «إلغاء» and «إزالة» (dark: $dark)', (
      tester,
    ) async {
      await openConfirm(
        tester,
        theme: dark ? AppTheme.darkTheme() : AppTheme.lightTheme(),
      );
      expect(find.text('إزالة الفرع من القائمة'), findsWidgets);
      expect(
        find.text('هل تريد إزالة "$branch" من قائمة فروعك المتابعة؟'),
        findsOneWidget,
      );
      expect(
        find.descendant(of: confirm(), matching: find.text('إزالة')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: cancel(), matching: find.text('إلغاء')),
        findsOneWidget,
      );
      // Not «حذف»: the branch stays in the system.
      expect(find.text('حذف'), findsNothing);
      expectReadable(tester, confirm());
    });
  }

  testWidgets('English: «Cancel» and «Remove»', (tester) async {
    await openConfirm(tester, locale: const Locale('en'));
    expect(
      find.descendant(of: confirm(), matching: find.text('Remove')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cancel(), matching: find.text('Cancel')),
      findsOneWidget,
    );
    expectReadable(tester, confirm());
  });

  testWidgets('confirm sends RemoveFavoriteBranch for this user and branch', (
    tester,
  ) async {
    await openConfirm(tester);
    await tester.tap(confirm());
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    final sent = verify(
      () => bloc.add(captureAny()),
    ).captured.whereType<RemoveFavoriteBranch>().toList();
    expect(sent, hasLength(1));
    expect(sent.single.userId, 'marketing123');
    expect(sent.single.branchName, branch);
  });

  testWidgets('cancel sends nothing', (tester) async {
    await openConfirm(tester);
    await tester.tap(cancel());
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    verifyNever(() => bloc.add(any(that: isA<RemoveFavoriteBranch>())));
  });

  testWidgets('tapping outside the dialog sends nothing', (tester) async {
    await openConfirm(tester);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    verifyNever(() => bloc.add(any(that: isA<RemoveFavoriteBranch>())));
  });

  testWidgets('wide screen (web / tablet) uses the same dialog', (
    tester,
  ) async {
    await openConfirm(tester, size: const Size(1400, 1000), dpr: 1);
    expect(
      find.descendant(of: confirm(), matching: find.text('إزالة')),
      findsOneWidget,
    );
    expect(find.byType(BottomSheet), findsNothing);
  });
}

double _lum(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double _contrast(Color a, Color b) {
  final la = _lum(a), lb = _lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}
