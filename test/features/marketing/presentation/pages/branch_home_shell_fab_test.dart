// TAS-820: the branch tab's «إضافة فرع» FAB is drawn on the shell's
// Scaffold (AdminMainScreen for the branches marketing manager,
// MarketingMainScreen for marketing) through ShellFab, like the tabs of
// TAS-627. A snackbar that stays until closed (TAS-593) is drawn by the
// outer Scaffold only and lifted above that Scaffold's FAB only, so the old
// FAB (a Positioned inside the tab's Stack) sat under it.
//
// The shell here is a Scaffold with ShellFabHost per tab and a
// ShellFabOutlet, the same wiring as both real shells (AdminMainScreen's
// debugScreens skips the real BranchHomeScreen, TAS-627 note 6).
import 'dart:async';

import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/widgets/shell_fab.dart';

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
import 'package:delegate_app/features/marketing/data/datasources/marketing_remote_data_source.dart';

class MockFloorVerificationService extends Mock
    implements FloorVerificationService {}

class MockMarketingRemoteDataSource extends Mock
    implements MarketingRemoteDataSource {}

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

Widget _buildTestApp(Widget child, {Locale locale = const Locale('ar')}) {
  return MaterialApp(
    theme: AppTheme.lightTheme(),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('ar'), Locale('en')],
    locale: locale,
    home: child,
  );
}

/// Two tabs (branches, other) like a real shell: one FAB slot per tab, the
/// current tab's FAB on this Scaffold.
class _Shell extends StatefulWidget {
  const _Shell({required this.branches});

  final Widget branches;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  final _slots = [ShellFabSlot(), ShellFabSlot()];
  var _index = 0;

  @override
  void dispose() {
    for (final s in _slots) {
      s.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _index,
      children: [
        ShellFabHost(slot: _slots[0], child: widget.branches),
        ShellFabHost(
          slot: _slots[1],
          child: const Center(child: Text('other tab')),
        ),
      ],
    ),
    floatingActionButton: ShellFabOutlet(
      key: ValueKey('shellFab$_index'),
      slot: _slots[_index],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _index,
      onDestinationSelected: (i) => setState(() => _index = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.store_rounded), label: 'b'),
        NavigationDestination(icon: Icon(Icons.home_rounded), label: 'o'),
      ],
    ),
  );
}

class MockMarketingBloc extends MockBloc<MarketingEvent, MarketingState>
    implements MarketingBloc {}

void main() {
  const branch = 'فرع الاختبار';
  late MockMarketingBloc bloc;
  late StreamController<void> changes;

  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
    registerFallbackValue(DateTime(2026));
    registerFallbackValue(LoadBranchPreferences(userId: 'fallback'));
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
    changes = StreamController<void>.broadcast();
    final ds = MockMarketingRemoteDataSource();
    when(
      () => ds.watchTodayAttendanceChanges(
        branchNames: any(named: 'branchNames'),
        organizationId: any(named: 'organizationId'),
        date: any(named: 'date'),
      ),
    ).thenAnswer((_) => changes.stream);
    di.sl.registerSingleton<MarketingRemoteDataSource>(ds);
    di.sl.registerFactory<MarketingBloc>(() => bloc);
    di.sl.registerSingleton<FloorVerificationService>(floor);
    di.sl.registerSingleton<BranchPreferenceService>(prefs);
  });

  tearDown(() async {
    await changes.close();
    await di.sl.reset();
  });

  final fab = find.byKey(const Key('branch_home_add_fab'));

  Future<void> pump(WidgetTester tester, Widget home, double width) async {
    tester.view.physicalSize = Size(width, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final originalOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('RenderFlex overflowed')) {
        return;
      }
      originalOnError?.call(details);
    };
    addTearDown(() => FlutterError.onError = originalOnError);
    await tester.pumpWidget(_buildTestApp(home));
    await tester.pump();
    await tester.pump();
  }

  Widget branches({bool showAppBar = false}) => BranchHomeScreen(
    marketingUser: _createDelegate(role: UserRole.branchesMarketingManager),
    showAppBar: showAppBar,
  );

  /// The FAB the given Scaffold draws as its floatingActionButton.
  Finder fabOf(Finder scaffold) => find.descendant(of: scaffold, matching: fab);

  double fabScale(WidgetTester tester) => tester
      .widget<AnimatedScale>(find.byKey(const Key('branch_home_add_fab_scale')))
      .scale;

  for (final width in const [360.0, 800.0]) {
    testWidgets('in a shell the FAB is on the shell Scaffold, above a '
        'snackbar that stays, and opens the branch picker (${width}dp)', (
      tester,
    ) async {
      await pump(tester, _Shell(branches: branches()), width);

      expect(fab, findsOneWidget);
      expect(
        find.descendant(of: find.byType(ShellFabOutlet), matching: fab),
        findsOneWidget,
        reason: 'drawn by the shell Scaffold, not inside the tab',
      );
      expect(
        find.byType(Stack).evaluate().where((e) {
          final w = e.widget as Stack;
          return w.children.any((c) => c is Positioned);
        }),
        isEmpty,
        reason: 'no Positioned FAB left in the tab',
      );

      showTashilSnackBar(
        tester.element(find.byType(BranchHomeScreen)),
        'رسالة ثابتة TAS-820',
      );
      await tester.pumpAndSettle();
      final snack = tester.getRect(find.byType(SnackBar));
      final fabRect = tester.getRect(fab);
      expect(
        snack.overlaps(fabRect),
        isFalse,
        reason: 'the snackbar floats above the FAB ($snack / $fabRect)',
      );

      await tester.tap(fab);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'no ProviderNotFound');
      expect(find.byType(BranchPickerBottomSheet), findsOneWidget);
    });
  }

  testWidgets('in a shell the FAB hides while the keyboard is open', (
    tester,
  ) async {
    await pump(tester, _Shell(branches: branches()), 360);
    expect(fabScale(tester), 1);

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(fabScale(tester), 0);
    expect(
      tester
          .widget<IgnorePointer>(
            find
                .ancestor(
                  of: find.byKey(const Key('branch_home_add_fab_scale')),
                  matching: find.byType(IgnorePointer),
                )
                .first,
          )
          .ignoring,
      isTrue,
    );

    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(fabScale(tester), 1);
  });

  testWidgets('another tab has no add-branch FAB; coming back shows it', (
    tester,
  ) async {
    await pump(tester, _Shell(branches: branches()), 360);
    expect(fab, findsOneWidget);

    await tester.tap(find.text('o'));
    await tester.pumpAndSettle();
    expect(fab, findsNothing);

    await tester.tap(find.text('b'));
    await tester.pumpAndSettle();
    expect(fab, findsOneWidget);
  });

  testWidgets('route with an app bar, no shell: FAB on its own Scaffold, '
      'opens the picker', (tester) async {
    await pump(tester, branches(showAppBar: true), 360);
    final own = find.byType(Scaffold);
    expect(own, findsOneWidget);
    expect(
      tester.widget<Scaffold>(own).floatingActionButton,
      isNotNull,
      reason: 'the route Scaffold carries the FAB',
    );
    expect(fabOf(own), findsOneWidget);

    await tester.tap(fab);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(BranchPickerBottomSheet), findsOneWidget);
  });

  testWidgets('bare screen, no shell and no app bar: FAB stays in the Stack', (
    tester,
  ) async {
    await pump(tester, Scaffold(body: branches()), 360);
    expect(fab, findsOneWidget);
    expect(
      find.ancestor(of: fab, matching: find.byType(Positioned)),
      findsOneWidget,
    );
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).floatingActionButton,
      isNull,
    );
  });
}
