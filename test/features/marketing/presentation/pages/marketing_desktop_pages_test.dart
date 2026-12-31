import 'package:delegate_app/features/admin/presentation/pages/admin_main_screen.dart';
// TAS-1162: on a desktop browser every branch marketing page opens beside the
// rail, not over it. The phone still pushes them as routes. Run with
// SHOTS=<dir> to also write PNGs of each page.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart' show Left, Right;
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/cubit/theme_cubit.dart';
import 'package:delegate_app/core/design/widgets/navigation.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/providers/locale_provider.dart';
import 'package:delegate_app/core/widgets/header_notifications_button.dart';
import 'package:delegate_app/features/admin/domain/entities/company.dart';
import 'package:delegate_app/features/marketing/data/datasources/marketing_remote_data_source.dart';
import 'package:delegate_app/features/marketing/data/services/branch_preference_service.dart';
import 'package:delegate_app/features/marketing/data/services/floor_verification_service.dart';
import 'package:delegate_app/features/marketing/presentation/bloc/marketing_bloc.dart';
import 'package:delegate_app/features/marketing/presentation/pages/marketing_main_screen.dart';
import 'package:delegate_app/features/marketing_search/presentation/bloc/marketing_search_bloc.dart';
import 'package:delegate_app/features/marketing_search/presentation/bloc/marketing_search_event.dart';
import 'package:delegate_app/features/marketing_search/presentation/bloc/marketing_search_state.dart';
import 'package:delegate_app/features/marketing_search/presentation/pages/marketing_search_screen.dart';
import 'package:delegate_app/features/marketing_search/presentation/widgets/company_result_card.dart';
import 'package:delegate_app/features/notifications/domain/entities/notification_entity.dart';
import 'package:delegate_app/features/notifications/presentation/bloc/notification_bloc.dart';
import 'package:delegate_app/features/notifications/presentation/pages/notifications_page.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_event.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_state.dart';
import 'package:delegate_app/features/penalties/presentation/pages/company_penalties_settings_page.dart';
import 'package:delegate_app/features/penalties/presentation/widgets/penalty_branches_dialog.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/settings/presentation/pages/settings_screen.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/domain/usecases/delete_task.dart';
import 'package:delegate_app/features/tasks/domain/usecases/get_admin_tasks.dart';
import 'package:delegate_app/features/tasks/domain/usecases/update_task.dart';
import 'package:delegate_app/features/tasks/domain/usecases/update_task_status.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/create_task_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/create_task_event.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/create_task_state.dart';
import 'package:delegate_app/features/tasks/presentation/pages/admin_tasks_screen.dart';
import 'package:delegate_app/features/tasks/presentation/pages/create_task_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/super_admin_permissions_report_screen.dart';
import 'package:delegate_app/features/marketing/presentation/widgets/branches_marketing_home_desktop.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_event.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_state.dart';
import 'package:delegate_app/features/tasks/presentation/pages/delegate_tasks_screen.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/main.dart' show localeProvider;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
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

class _SearchBloc extends MockBloc<MarketingSearchEvent, MarketingSearchState>
    implements MarketingSearchBloc {}

class _TasksBloc extends MockBloc<DelegateTasksEvent, DelegateTasksState>
    implements DelegateTasksBloc {}

class _PenaltyBloc extends MockBloc<PenaltyEvent, PenaltyState>
    implements PenaltyBloc {}

class _GetAdminTasks extends Mock implements GetAdminTasks {}

class _UpdateTaskStatus extends Mock implements UpdateTaskStatus {}

class _UpdateTask extends Mock implements UpdateTask {}

class _DeleteTask extends Mock implements DeleteTask {}

class _CreateTaskBloc extends MockBloc<CreateTaskEvent, CreateTaskState>
    implements CreateTaskBloc {}

class _PhotoEvent extends Fake implements PhotoPermissionEvent {}

class _NotificationEvent extends Fake implements NotificationEvent {}

class _TasksEvent extends Fake implements DelegateTasksEvent {}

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

final _now = DateTime.now();

TaskEntity _task(int i, {TaskStatus status = TaskStatus.pending}) => TaskEntity(
  uid: 't$i',
  title: 'مراجعة رف العروض رقم $i',
  description: 'راجع أماكن العروض وصوّرها',
  priority: TaskPriority.medium,
  status: status,
  assignedTo: 'marketing123',
  assignedToName: 'رانيا تسويق',
  companyId: 'comp1',
  createdBy: 'bmm',
  createdByName: 'مدير تسويق الفروع',
  dueDate: _now.add(Duration(days: i - 1)),
  createdAt: _now.subtract(const Duration(days: 3)),
);

NotificationEntity _notice(int i) => NotificationEntity(
  id: 'n$i',
  delegateUid: 'marketing123',
  organizationId: 'org1',
  companyId: 'comp1',
  title: 'مهمة جديدة $i',
  body: 'عندك مهمة جديدة في فرع سموحة',
  type: 'task',
  isRead: i > 2,
  createdAt: _now.subtract(Duration(hours: i)),
);

PenaltyEntity _penalty(
  int i,
  String company, {
  PenaltyStatus? status,
  double? fine,
  bool secret = false,
}) => PenaltyEntity(
  isConfidential: secret,
  penaltyId: 'p$i',
  companyId: company,
  companyName: company,
  createdById: 'marketing123',
  createdByName: 'رانيا تسويق',
  title: 'التأخر عن موعد الحضور في الفرع $i',
  category: ViolationCategory.dataMissing,
  incidentDescription: 'تأخر ساعة كاملة',
  fineAmount: fine ?? 100.0 * i,
  currency: 'EGP',
  status: status ?? (i == 1 ? PenaltyStatus.deducted : PenaltyStatus.issued),
  evidenceFiles: const [],
  organizationId: 'org1',
  targetDelegateName: 'أحمد سمير',
  branchName: 'فرع سموحة',
  createdAt: _now.subtract(Duration(days: i)),
  updatedAt: _now,
);

PhotoPermission _permission(int i, {String status = 'approved'}) =>
    PhotoPermission(
      uid: 'pp$i',
      organizationUID: 'org1',
      companyUID: 'comp1',
      companyName: 'شركة ألفا للأغذية $i',
      companyCode: 7,
      branchIds: const ['b1', 'b2'],
      branchNames: const ['فرع سموحة', 'فرع سيدي جابر'],
      startDate: _now.subtract(const Duration(days: 1)),
      endDate: _now.add(const Duration(days: 13)),
      status: status,
      requestedBy: 'd1',
      createdAt: _now,
      updatedAt: _now,
      isSupervisorEnabled: true,
      department: 'معلبات',
    );

Company _company(int i) => Company(
  uid: 'c$i',
  name: 'شركة ألفا للأغذية $i',
  companyCodeInOrg: 'AL-$i',
  organizationUID: 'org1',
  type: '',
  status: 'active',
  createdAt: _now,
  updatedAt: _now,
  admins: 1,
  delegates: 12,
  deferredPayment: false,
);

void main() {
  late _NotificationBloc notifications;
  late _PhotoBloc photos;
  late _PenaltyBloc penalties;
  late _TasksBloc tasks;
  final shot = GlobalKey();
  final shots = Platform.environment['SHOTS'];

  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
    registerFallbackValue(DateTime(2026));
    registerFallbackValue(const LoadAllPenaltiesEvent());
    registerFallbackValue(_PhotoEvent());
    registerFallbackValue(_NotificationEvent());
    registerFallbackValue(_TasksEvent());
    // The app's global can only be set once.
    SharedPreferences.setMockInitialValues({});
    localeProvider = LocaleProvider(await SharedPreferences.getInstance());
    if (shots != null) {
      final manifest =
          jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
      for (final family in manifest.cast<Map<String, dynamic>>()) {
        final loader = FontLoader(family['family'] as String);
        for (final font in family['fonts'] as List) {
          loader.addFont(rootBundle.load((font as Map)['asset'] as String));
        }
        await loader.load();
      }
    }
  });

  setUp(() async {
    await di.sl.reset();
    SharedPreferences.setMockInitialValues({});
    WebRuntimePolicy.debugIsWebOverride = true;
    final marketing = _MarketingBloc();
    whenListen(
      marketing,
      const Stream<MarketingState>.empty(),
      initialState: const AllBranchesAttendanceLoaded(
        data: {},
        favoriteBranches: [],
      ),
    );
    notifications = _NotificationBloc();
    whenListen(
      notifications,
      const Stream<NotificationState>.empty(),
      initialState: NotificationLoaded(
        notifications: [for (var i = 1; i <= 5; i++) _notice(i)],
        unreadCount: 2,
      ),
    );
    photos = _PhotoBloc();
    whenListen(
      photos,
      const Stream<PhotoPermissionState>.empty(),
      initialState: PhotoPermissionsLoaded(
        permissions: [for (var i = 1; i <= 3; i++) _permission(i)],
      ),
    );
    final search = _SearchBloc();
    whenListen(
      search,
      const Stream<MarketingSearchState>.empty(),
      initialState: CompanySearchSuccess(
        companies: [for (var i = 1; i <= 3; i++) _company(i)],
        searchQuery: 'ألفا',
      ),
    );
    tasks = _TasksBloc();
    whenListen(
      tasks,
      const Stream<DelegateTasksState>.empty(),
      initialState: DelegateTasksLoaded(
        tasks: [
          for (var i = 0; i < 5; i++) _task(i),
          _task(9, status: TaskStatus.completed),
        ],
        hasReachedMax: true,
      ),
    );
    penalties = _PenaltyBloc();
    whenListen(
      penalties,
      const Stream<PenaltyState>.empty(),
      initialState: PenaltyLoadedState(
        penalties: [for (var i = 1; i <= 5; i++) _penalty(i, 'شركة ألفا')],
        totalFineAmount: 1500,
        deductedAmount: 100,
      ),
    );
    for (final BlocBase<Object?> b in [
      marketing,
      notifications,
      photos,
      search,
      tasks,
      penalties,
    ]) {
      when(() => b.isClosed).thenReturn(false);
      when(b.close).thenAnswer((_) async {});
    }
    final floor = _Floor();
    when(() => floor.getLocalVerifications(any())).thenReturn({});
    final prefs = _Prefs();
    when(() => prefs.getFavoriteBranches(any())).thenReturn(const []);
    when(() => prefs.getActiveBranch(any())).thenReturn(null);
    final store = await SharedPreferences.getInstance();
    di.sl
      ..registerFactory<NotificationBloc>(() => notifications)
      ..registerFactory<MarketingBloc>(() => marketing)
      ..registerFactory<PhotoPermissionBloc>(() => photos)
      ..registerFactory<MarketingSearchBloc>(() => search)
      ..registerFactory<DelegateTasksBloc>(() => tasks)
      ..registerFactory<PenaltyBloc>(() => penalties)
      ..registerSingleton<FloorVerificationService>(floor)
      ..registerSingleton<BranchPreferenceService>(prefs)
      ..registerSingleton<MarketingRemoteDataSource>(_DataSource())
      ..registerSingleton<SharedPreferences>(store);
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
    Locale locale = const Locale('ar'),
    double textScale = 1,
    bool dark = false,
    Widget? home,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final theme = ThemeCubit(di.sl<SharedPreferences>());
    addTearDown(theme.close);
    await tester.pumpWidget(
      RepaintBoundary(
        key: shot,
        child: BlocProvider<ThemeCubit>.value(
          value: theme,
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
            home:
                home ??
                MarketingMainScreen(delegate: _user(UserRole.marketing)),
          ),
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

  TashilNavigationRail railWidget(WidgetTester tester) =>
      tester.widget(find.byType(TashilNavigationRail));

  /// Rail items: home 0, branches 1, photos 2, search 3, tasks 4, penalties 5.
  Future<void> goTo(WidgetTester tester, int index) async {
    railWidget(tester).onDestinationSelected(index);
    await settle(tester);
  }

  Future<void> openNotifications(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.notifications_rounded));
    await settle(tester);
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('marketing_account_menu')));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('marketing_account_settings')));
    await settle(tester);
  }

  void expectInShell(WidgetTester tester) {
    expect(find.byType(TashilNavigationRail), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    // The shell's app bar is the only one.
    expect(find.byType(AppBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  }

  /// Table lines: same width, one directly under the other.
  void expectStacked(WidgetTester tester, Finder a, Finder b) {
    final (first, second) = (tester.getRect(a), tester.getRect(b));
    expect(second.left, first.left);
    expect(second.width, first.width);
    expect(second.top, closeTo(first.bottom, 1));
  }

  bool sameRow(WidgetTester tester, Finder a, Finder b) =>
      (tester.getTopLeft(a).dy - tester.getTopLeft(b).dy).abs() < 1;

  testWidgets('every page opens beside the rail and closes with a tab', (
    tester,
  ) async {
    await pump(tester, const Size(1440, 900));
    for (final (index, page, name) in [
      (3, MarketingSearchScreen, 'search'),
      (4, DelegateTasksScreen, 'tasks'),
      (5, CompanyPenaltiesSettingsPage, 'penalties'),
    ]) {
      await goTo(tester, index);
      expect(find.byType(page), findsOneWidget);
      expect(railWidget(tester).selectedIndex, index);
      expectInShell(tester);
      await capture(tester, '$name-1440');
    }
    await openNotifications(tester);
    expect(find.byType(NotificationsPage), findsOneWidget);
    expect(find.byType(CompanyPenaltiesSettingsPage), findsNothing);
    expectInShell(tester);
    await capture(tester, 'notifications-1440');

    await openSettings(tester);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expectInShell(tester);
    await capture(tester, 'settings-1440');

    await goTo(tester, 2);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(railWidget(tester).selectedIndex, 2);
    expectInShell(tester);
    await capture(tester, 'photos-1440');
  });

  testWidgets('leaving the notifications reads the unread count again '
      '(TAS-825)', (tester) async {
    await pump(tester, const Size(1440, 900));
    await openNotifications(tester);
    clearInteractions(notifications);
    await goTo(tester, 0);
    verify(() => notifications.add(any())).called(1);
  });

  testWidgets('the bell follows the open notifications page (TAS-1166)', (
    tester,
  ) async {
    final page = StreamController<NotificationState>.broadcast();
    addTearDown(page.close);
    final read = NotificationLoaded(
      notifications: [for (var i = 1; i <= 5; i++) _notice(i)],
      unreadCount: 0,
    );
    whenListen(notifications, page.stream, initialState: notifications.state);
    await pump(tester, const Size(1440, 900));
    await openNotifications(tester);
    clearInteractions(notifications);
    // «تعليم الكل كمقروء» in the page: the bell hears it at once.
    page.add(read);
    await settle(tester);
    verify(() => notifications.add(const UnreadCountUpdated(0))).called(1);
  });

  testWidgets('a narrow window shows the tab, a wide one the page again', (
    tester,
  ) async {
    await pump(tester, const Size(1440, 900));
    await goTo(tester, 4);
    tester.view.physicalSize = const Size(700, 900);
    await settle(tester);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(DelegateTasksScreen), findsNothing);
    tester.view.physicalSize = const Size(1440, 900);
    await settle(tester);
    expect(find.byType(DelegateTasksScreen), findsOneWidget);
  });

  testWidgets('a resize keeps what was typed in the open page', (tester) async {
    await pump(tester, const Size(1440, 900));
    await goTo(tester, 3);
    await tester.enterText(find.byType(TextField).first, '9001');
    tester.view.physicalSize = const Size(400, 900);
    await settle(tester);
    expect(find.byType(MarketingSearchScreen), findsNothing);
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(1440, 900);
    await settle(tester);
    expect(find.text('9001'), findsOneWidget);
  });

  testWidgets('a tab picked in a narrow window stays when it widens', (
    tester,
  ) async {
    await pump(tester, const Size(1440, 900));
    await goTo(tester, 4);
    tester.view.physicalSize = const Size(700, 900);
    await settle(tester);
    await tester.tap(find.byType(NavigationDestination).at(2));
    await settle(tester);
    tester.view.physicalSize = const Size(1440, 900);
    await settle(tester);
    expect(find.byType(DelegateTasksScreen), findsNothing);
    expect(railWidget(tester).selectedIndex, 2);
  });

  testWidgets('the phone still pushes a page with its own app bar', (
    tester,
  ) async {
    WebRuntimePolicy.debugIsWebOverride = false;
    await pump(tester, const Size(412, 900));
    await tester.tap(find.text('التصوير').last);
    await settle(tester);
    expect(find.byKey(const Key('permissions_desktop_list')), findsNothing);
    expect(find.text('أذونات التصوير النشطة'), findsOneWidget);
    expect(find.byType(TashilNavigationRail), findsNothing);
  });

  testWidgets('search: mode, field and button on one row, results in columns', (
    tester,
  ) async {
    await pump(tester, const Size(1440, 900));
    await goTo(tester, 3);
    expect(
      (tester.getCenter(find.byKey(const Key('marketing_search_mode'))).dy -
              tester.getCenter(find.byType(FilledButton)).dy)
          .abs(),
      lessThan(4),
    );
    expect(tester.getSize(find.byType(FilledButton)).width, lessThan(260));
    final cards = find.byType(CompanyResultCard);
    expect(cards, findsNWidgets(3));
    expect(sameRow(tester, cards.at(0), cards.at(1)), isTrue);
    expect(sameRow(tester, cards.at(0), cards.at(2)), isFalse);

    await tester.tap(find.byKey(const Key('marketing_search_mode_delegate')));
    await settle(tester);
    expect(find.byType(TextField), findsNWidgets(2));
    await capture(tester, 'search-delegate-1440');
  });

  testWidgets('search follows the English app language', (tester) async {
    await pump(tester, const Size(1440, 900), locale: const Locale('en'));
    await goTo(tester, 3);
    for (final text in [
      'Company code',
      'Find company',
      'Results: \u20663\u2069',
    ]) {
      expect(find.text(text), findsWidgets, reason: text);
    }
    expect(find.text('12 delegates'), findsNWidgets(3));
  });

  testWidgets('tasks: the filter works and refresh loads again', (
    tester,
  ) async {
    await pump(tester, const Size(1440, 900));
    await goTo(tester, 4);
    expect(find.text('مراجعة رف العروض رقم 9'), findsNothing);
    await tester.tap(find.byKey(const Key('tasks_filter_done')));
    await settle(tester);
    expect(find.text('مراجعة رف العروض رقم 9'), findsOneWidget);
    clearInteractions(tasks);
    await tester.tap(find.byKey(const Key('tasks_desktop_refresh')));
    await settle(tester);
    verify(() => tasks.add(any())).called(1);
  });

  testWidgets(
    'penalties: one main action, no FAB, a company opens and closes',
    (tester) async {
      await pump(tester, const Size(1440, 900));
      await goTo(tester, 5);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.byKey(const Key('penalties_create')), findsOneWidget);
      expect(
        find.byKey(const Key('penalties_desktop_summary')),
        findsOneWidget,
      );
      // One company: its penalties are open, one line each (TAS-1166).
      final first = find.byKey(const ValueKey('penalty_row_p1'));
      expectStacked(
        tester,
        first,
        find.byKey(const ValueKey('penalty_row_p2')),
      );
      await tester.tap(
        find.byKey(const ValueKey('penalties_company_شركة ألفا')),
      );
      await settle(tester);
      expect(first, findsNothing);
    },
  );

  testWidgets('penalties: a line opens every detail', (tester) async {
    await pump(tester, const Size(1440, 900));
    await goTo(tester, 5);
    expect(find.text('تأخر ساعة كاملة'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('penalty_row_p1')));
    await settle(tester);
    final dialog = find.byKey(const Key('penalty_details_dialog'));
    expect(dialog, findsOneWidget);
    expect(find.text('تأخر ساعة كاملة'), findsOneWidget);
    await capture(tester, 'penalty-details-1440');
    await tester.tap(
      find.descendant(of: dialog, matching: find.byType(TextButton)).last,
    );
    await settle(tester);
    expect(dialog, findsNothing);
  });

  group('penalties: the branches marketing manager decides on the line', () {
    // The tab as AdminMainScreen, the manager's shell, shows it.
    Widget managerTab() => Scaffold(
      body: BlocProvider<PenaltyBloc>.value(
        value: penalties,
        child: ManagerPenaltiesTab(
          delegate: _user(UserRole.branchesMarketingManager),
        ),
      ),
    );

    void pending(List<PenaltyEntity> list) => whenListen(
      penalties,
      const Stream<PenaltyState>.empty(),
      initialState: PenaltyLoadedState(
        penalties: list,
        totalFineAmount: 0,
        deductedAmount: 0,
      ),
    );

    // Up to 1000 is final, more goes on to the general manager.
    for (final (fine, next) in const [
      (1000.0, PenaltyStatus.issued),
      (1000.5, PenaltyStatus.pendingGeneralManager),
    ]) {
      testWidgets('approve $fine gives ${next.name}', (tester) async {
        pending([
          _penalty(
            1,
            'شركة ألفا',
            status: PenaltyStatus.pendingBranchesMarketing,
            fine: fine,
          ),
          _penalty(2, 'شركة ألفا'),
        ]);
        await pump(tester, const Size(1440, 900), home: managerTab());
        await capture(tester, 'penalties-manager-1440');
        expect(find.byKey(const ValueKey('penalty_approve_p2')), findsNothing);
        clearInteractions(penalties);
        await tester.tap(find.byKey(const ValueKey('penalty_approve_p1')));
        await settle(tester);
        final sent =
            verify(() => penalties.add(captureAny())).captured.single
                as UpdatePenaltyStatusEvent;
        expect(sent.penaltyId, 'p1');
        expect(sent.status, next);
        // The button did not open the line's details too.
        expect(find.byKey(const Key('penalty_details_dialog')), findsNothing);
      });
    }

    // TAS-1168: at 1024 the names were cut for the date and attachments.
    testWidgets('at 1024 the date and attachments make room', (tester) async {
      pending([
        _penalty(
          1,
          'شركة ألفا',
          status: PenaltyStatus.pendingBranchesMarketing,
        ),
      ]);
      await pump(tester, const Size(1024, 900), home: managerTab());
      expect(find.byKey(const ValueKey('penalty_approve_p1')), findsOneWidget);
      expect(find.text('المندوب'), findsOneWidget);
      expect(find.text('التاريخ'), findsNothing);
      await pump(tester, const Size(1440, 900), home: managerTab());
      expect(find.text('التاريخ'), findsOneWidget);
    });

    testWidgets('reject asks for the reason first', (tester) async {
      pending([
        _penalty(
          1,
          'شركة ألفا',
          status: PenaltyStatus.pendingBranchesMarketing,
        ),
      ]);
      await pump(tester, const Size(1440, 900), home: managerTab());
      clearInteractions(penalties);
      await tester.tap(find.byKey(const ValueKey('penalty_reject_p1')));
      await settle(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      verifyNever(() => penalties.add(any()));
    });

    for (final (width, web) in const [(1440.0, false), (800.0, true)]) {
      testWidgets('the cards stay at $width, browser: $web', (tester) async {
        WebRuntimePolicy.debugIsWebOverride = web;
        pending([
          _penalty(
            1,
            'شركة ألفا',
            status: PenaltyStatus.pendingBranchesMarketing,
          ),
        ]);
        await pump(tester, Size(width, 900), home: managerTab());
        expect(find.byType(CompanyPenaltiesSettingsPage), findsOneWidget);
        expect(find.byKey(const ValueKey('penalty_row_p1')), findsNothing);
      });
    }
  });

  group('the branches marketing manager (TAS-1167)', () {
    late _GetAdminTasks getTasks;

    setUp(() {
      getTasks = _GetAdminTasks();
      when(
        () => getTasks(
          any(),
          any(),
          status: any(named: 'status'),
          limit: any(named: 'limit'),
          lastDoc: any(named: 'lastDoc'),
          adminId: any(named: 'adminId'),
          adminRoleName: any(named: 'adminRoleName'),
        ),
      ).thenAnswer((call) async {
        final status = call.namedArguments[#status] as TaskStatus?;
        return Right([
          for (final (i, s) in TaskStatus.values.indexed)
            if (status == null || s == status) _task(i, status: s),
        ]);
      });
      final create = _CreateTaskBloc();
      whenListen(
        create,
        const Stream<CreateTaskState>.empty(),
        initialState: const CreateTaskInitial(),
      );
      when(create.close).thenAnswer((_) async {});
      di.sl
        ..registerFactory<CreateTaskBloc>(() => create)
        ..registerSingleton<GetAdminTasks>(getTasks)
        ..registerFactory<AdminTasksBloc>(
          () => AdminTasksBloc(
            getAdminTasks: getTasks,
            updateTaskStatus: _UpdateTaskStatus(),
            updateTask: _UpdateTask(),
            deleteTask: _DeleteTask(),
          ),
        );
      final all = PhotoPermissionsLoaded(
        permissions: [
          for (var i = 1; i <= 3; i++) _permission(i),
          for (var i = 4; i <= 5; i++) _permission(i, status: 'pending'),
        ],
      );
      whenListen(photos, Stream.value(all), initialState: all);
      final waiting = PenaltyLoadedState(
        penalties: [
          _penalty(1, 'c1'),
          _penalty(
            2,
            'c1',
            status: PenaltyStatus.pendingBranchesMarketing,
            fine: 1000,
          ),
          _penalty(
            3,
            'c1',
            status: PenaltyStatus.pendingBranchesMarketing,
            fine: 2000,
          ),
        ],
        totalFineAmount: 3100,
        deductedAmount: 0,
      );
      whenListen(
        penalties,
        Stream.value(waiting).asBroadcastStream(),
        initialState: waiting,
      );
    });

    Widget manager() =>
        AdminMainScreen(delegate: _user(UserRole.branchesMarketingManager));

    Future<void> open(
      WidgetTester tester,
      Size size, {
      Locale locale = const Locale('ar'),
      double textScale = 1,
      bool dark = false,
    }) => pump(
      tester,
      size,
      locale: locale,
      textScale: textScale,
      dark: dark,
      home: manager(),
    );

    Finder inCard(String card, Finder what) => find.descendant(
      of: find.byKey(Key('manager_home_$card')),
      matching: what,
    );

    List<UpdatePenaltyStatusEvent> decisions() => verify(
      () => penalties.add(captureAny()),
    ).captured.whereType<UpdatePenaltyStatusEvent>().toList();

    testWidgets('home lists what waits, photo requests are read only', (
      tester,
    ) async {
      await open(tester, const Size(1440, 900));
      expectInShell(tester);
      expect(inCard('photos', find.byType(ListTile)), findsNWidgets(2));
      expect(inCard('photos', find.text('طلبين')), findsOneWidget);
      expect(inCard('photos', find.byType(FilledButton)), findsNothing);
      expect(inCard('penalties', find.byType(FilledButton)), findsNWidgets(2));
      // In progress first, finished and cancelled left out.
      expect(inCard('tasks', find.byType(ListTile)), findsNWidgets(2));
      expect(
        tester.getTopLeft(find.byKey(const Key('manager_home_photos'))).dy,
        tester.getTopLeft(find.byKey(const Key('manager_home_tasks'))).dy,
      );
      await capture(tester, 'manager-home-1440');
    });

    testWidgets('home approves and rejects a penalty', (tester) async {
      await open(tester, const Size(1440, 900));
      await tester.tap(find.byKey(const Key('manager_home_approve_p3')));
      await tester.pump();
      final approved = decisions().single;
      expect(approved.status, PenaltyStatus.pendingGeneralManager);
      expect(approved.penaltyId, 'p3');
      // One decision at a time: a second tap sends nothing.
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('manager_home_approve_p2')),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('home never shows a confidential penalty (TAS-1177)', (
      tester,
    ) async {
      final shown = penalties.state as PenaltyLoadedState;
      final states = StreamController<PenaltyState>.broadcast();
      addTearDown(states.close);
      whenListen(penalties, states.stream, initialState: shown);
      await open(tester, const Size(1440, 900));
      states.add(
        PenaltyLoadedState(
          penalties: [
            ...shown.penalties,
            _penalty(
              9,
              'co',
              status: PenaltyStatus.pendingBranchesMarketing,
              secret: true,
            ),
          ],
          totalFineAmount: 0,
          deductedAmount: 0,
        ),
      );
      await settle(tester);
      expect(find.byKey(const Key('manager_home_approve_p2')), findsOneWidget);
      expect(find.byKey(const Key('manager_home_approve_p9')), findsNothing);
    });

    testWidgets('home asks why before it rejects', (tester) async {
      await open(tester, const Size(1440, 900));
      await tester.tap(find.byKey(const Key('manager_home_reject_p2')));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'الصورة مش واضحة');
      await tester.pump();
      await tester.tap(find.text('تأكيد الرفض'));
      await settle(tester);
      final rejected = decisions().single;
      expect(rejected.status, PenaltyStatus.rejectedByBranchesMarketing);
      expect(rejected.rejectionReason, 'الصورة مش واضحة');
    });

    testWidgets('a saved decision leaves the list, a failed one keeps it', (
      tester,
    ) async {
      final states = StreamController<PenaltyState>.broadcast();
      addTearDown(states.close);
      whenListen(penalties, states.stream, initialState: penalties.state);
      final loaded = penalties.state;
      await open(tester, const Size(1440, 900));
      states.add(loaded);
      await settle(tester);

      await tester.tap(find.byKey(const Key('manager_home_approve_p2')));
      states.add(const PenaltyErrorState('مفيش نت'));
      await settle(tester);
      expect(find.text('مفيش نت'), findsOneWidget);
      expect(find.byKey(const Key('manager_home_approve_p2')), findsOneWidget);

      await tester.tap(find.byKey(const Key('manager_home_approve_p2')));
      states.add(const PenaltyActionSuccessState('تم'));
      await settle(tester);
      expect(find.byKey(const Key('manager_home_approve_p2')), findsNothing);
      expect(find.byKey(const Key('manager_home_approve_p3')), findsOneWidget);
    });

    testWidgets('a failed tasks read offers a retry', (tester) async {
      when(
        () => getTasks(
          any(),
          any(),
          status: any(named: 'status'),
          limit: any(named: 'limit'),
          lastDoc: any(named: 'lastDoc'),
          adminId: any(named: 'adminId'),
          adminRoleName: any(named: 'adminRoleName'),
        ),
      ).thenAnswer((_) async => const Left(ServerFailure('x')));
      await open(tester, const Size(1440, 900));
      expect(inCard('tasks', find.text('إعادة المحاولة')), findsOneWidget);
    });

    testWidgets('every page opens beside the rail', (tester) async {
      await open(tester, const Size(1440, 900));
      // home 0, photos 1, branches 2, penalties 3, tasks 4, search 5,
      // send 6 (needs Firebase), report 7.
      for (final (index, page, name) in [
        (2, null, 'branches'),
        (3, CompanyPenaltiesSettingsPage, 'penalties'),
        (4, AdminTasksScreen, 'tasks'),
        (5, MarketingSearchScreen, 'search'),
        (7, SuperAdminPermissionsReportScreen, 'report'),
      ]) {
        await goTo(tester, index);
        if (page != null) expect(find.byType(page), findsOneWidget);
        expect(railWidget(tester).selectedIndex, index);
        expectInShell(tester);
        await capture(tester, 'manager-$name-1440');
      }
      await tester.tap(find.byType(HeaderNotificationsButton));
      await settle(tester);
      expect(find.byType(NotificationsPage), findsOneWidget);
      expectInShell(tester);
      await openSettings(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expectInShell(tester);
      await goTo(tester, 0);
      expect(find.byType(BranchesMarketingHomeDesktop), findsOneWidget);
    });

    testWidgets('photos: pending and ongoing tables without decisions', (
      tester,
    ) async {
      await open(tester, const Size(1440, 900));
      await goTo(tester, 1);
      expect(find.byKey(const Key('permission_row_pp4')), findsOneWidget);
      expect(find.byKey(const Key('permission_row_pp1')), findsNothing);
      expect(find.text('وافق عليه'), findsNothing);
      expect(find.text('اعتماد'), findsNothing);
      expect(find.byType(Switch), findsNothing);
      expectInShell(tester);
      await capture(tester, 'manager-photos-pending-1440');

      await tester.tap(find.text('الأذونات الجارية'));
      await settle(tester);
      expect(find.byKey(const Key('permission_row_pp1')), findsOneWidget);
      expect(find.byKey(const Key('permission_row_pp4')), findsNothing);
      expect(find.byKey(const Key('permission_menu_pp1')), findsOneWidget);
      expect(find.byType(Switch), findsNothing);
      await capture(tester, 'manager-photos-ongoing-1440');
    });

    testWidgets('tasks: the filter stays, creating opens in a dialog', (
      tester,
    ) async {
      await open(tester, const Size(1440, 900));
      await goTo(tester, 4);
      expect(find.byKey(const Key('admin_task_row_t2')), findsOneWidget);
      await tester.tap(find.text('معلقة').first);
      await settle(tester);
      expect(find.byKey(const Key('admin_task_row_t0')), findsOneWidget);
      expect(find.byKey(const Key('admin_task_row_t2')), findsNothing);

      await tester.tap(find.byKey(const Key('admin_tasks_create_button')));
      await settle(tester);
      expect(find.byType(CreateTaskScreen), findsOneWidget);
      expect(find.byType(TashilNavigationRail), findsOneWidget);
      await capture(tester, 'manager-task-create-1440');
      await tester.tap(find.byType(CloseButton));
      await settle(tester);
      expect(find.byType(CreateTaskScreen), findsNothing);
      expect(find.byKey(const Key('admin_task_row_t0')), findsOneWidget);
      expect(find.byKey(const Key('admin_task_row_t2')), findsNothing);
    });

    // The scroll listener read the bloc from above its provider, and an old
    // answer could replace the list of a newer filter.
    for (final height in [900.0, 2000.0]) {
      testWidgets('tasks: the next page is read at height $height', (
        tester,
      ) async {
        final first = [
          for (var i = 0; i < 20; i++) _task(i, status: TaskStatus.pending),
        ];
        when(
          () => getTasks(
            any(),
            any(),
            status: any(named: 'status'),
            limit: 20,
            lastDoc: any(named: 'lastDoc'),
            adminId: any(named: 'adminId'),
            adminRoleName: any(named: 'adminRoleName'),
          ),
        ).thenAnswer(
          (call) async => Right(
            call.namedArguments[#lastDoc] == null
                ? first
                : [_task(20, status: TaskStatus.pending)],
          ),
        );
        await open(tester, Size(1440, height));
        await goTo(tester, 4);
        if (height < 1000) {
          await tester.drag(find.byType(ListView).last, const Offset(0, -900));
          await settle(tester);
          await tester.drag(find.byType(ListView).last, const Offset(0, -900));
          await settle(tester);
        }
        expect(find.byKey(const Key('admin_task_row_t20')), findsOneWidget);
        verify(
          () => getTasks(
            any(),
            any(),
            status: any(named: 'status'),
            limit: 20,
            lastDoc: first.last.createdAt,
            adminId: any(named: 'adminId'),
            adminRoleName: any(named: 'adminRoleName'),
          ),
        ).called(1);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('tasks: a late answer does not replace a newer filter', (
      tester,
    ) async {
      final late = Completer<Right<Failure, List<TaskEntity>>>();
      when(
        () => getTasks(
          any(),
          any(),
          status: TaskStatus.completed,
          limit: any(named: 'limit'),
          lastDoc: any(named: 'lastDoc'),
          adminId: any(named: 'adminId'),
          adminRoleName: any(named: 'adminRoleName'),
        ),
      ).thenAnswer((_) => late.future);
      await open(tester, const Size(1440, 900));
      await goTo(tester, 4);
      await tester.tap(find.text('منجزة').first);
      await tester.pump();
      await tester.tap(find.text('ملغاة').first);
      await settle(tester);
      late.complete(Right([_task(2, status: TaskStatus.completed)]));
      await settle(tester);
      expect(find.byKey(const Key('admin_task_row_t3')), findsOneWidget);
      expect(find.byKey(const Key('admin_task_row_t2')), findsNothing);
    });

    for (final (size, web) in [
      (const Size(360, 800), true),
      (const Size(1440, 900), false),
    ]) {
      testWidgets('the phone shell stays at ${size.width}, browser: $web', (
        tester,
      ) async {
        WebRuntimePolicy.debugIsWebOverride = web;
        AdminMainScreen.debugScreens = (_) => [
          for (var i = 0; i < 4; i++) Text('tab $i'),
        ];
        addTearDown(() => AdminMainScreen.debugScreens = null);
        await open(tester, size);
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.byType(TashilNavigationRail), findsNothing);
      });
    }

    for (final (width, scale, locale, dark) in [
      (840.0, 1.0, 'ar', false),
      (1024.0, 1.0, 'ar', false),
      (1024.0, 1.6, 'ar', false),
      (1440.0, 1.0, 'en', false),
      (1440.0, 1.3, 'ar', true),
      (1920.0, 1.0, 'ar', false),
    ]) {
      testWidgets('no overflow at $width x$scale $locale dark:$dark', (
        tester,
      ) async {
        await open(
          tester,
          Size(width, 900),
          locale: Locale(locale),
          textScale: scale,
          dark: dark,
        );
        for (final (index, name) in [
          (0, 'home'),
          (1, 'photos'),
          (3, 'penalties'),
          (4, 'tasks'),
          (7, 'report'),
        ]) {
          await goTo(tester, index);
          expect(tester.takeException(), isNull, reason: name);
          await capture(
            tester,
            'manager-$name-${width.toInt()}-$scale-$locale${dark ? '-dark' : ''}',
          );
        }
      });
    }
  });

  testWidgets('tasks: lines with the action on them', (tester) async {
    await pump(tester, const Size(1440, 900));
    await goTo(tester, 4);
    final row = find.byKey(const ValueKey('task_row_t1'));
    final start = find.byKey(const ValueKey('task_quick_inProgress_t1'));
    expect(find.descendant(of: row, matching: start), findsOneWidget);
    clearInteractions(tasks);
    await tester.tap(start);
    await settle(tester);
    verify(() => tasks.add(any())).called(1);
  });

  testWidgets('a window too narrow for the tables keeps the cards', (
    tester,
  ) async {
    await pump(tester, const Size(860, 900));
    await goTo(tester, 2);
    expect(find.byKey(const ValueKey('permission_card_pp1')), findsOneWidget);
    await goTo(tester, 4);
    expect(find.byKey(const ValueKey('task_card_t1')), findsOneWidget);
    await goTo(tester, 5);
    expect(find.byKey(const ValueKey('p1')), findsOneWidget);
    expect(find.byKey(const ValueKey('penalty_row_p1')), findsNothing);
  });

  testWidgets('penalties: recording opens in a dialog a stray click keeps', (
    tester,
  ) async {
    await pump(tester, const Size(1440, 900));
    await goTo(tester, 5);
    await tester.tap(find.byKey(const Key('penalties_create')));
    await settle(tester);
    expect(find.byType(Dialog), findsOneWidget);
    await capture(tester, 'penalty-create-1440');
    await tester.tapAt(const Offset(20, 450));
    await settle(tester);
    expect(find.byType(Dialog), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await settle(tester);
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(TashilNavigationRail), findsOneWidget);
  });

  testWidgets('penalty branches dialog: search, pick, apply', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    Set<String>? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('ar')],
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showPenaltyBranchesDialog(
              context,
              branches: const [
                {'id': 'b1', 'name': 'فرع سموحة'},
                {'id': 'b2', 'name': 'فرع سيدي جابر'},
              ],
              selected: const {'b1'},
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'جابر');
    await settle(tester);
    expect(find.byKey(const ValueKey('penalty_branch_b1')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('penalty_branch_b2')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('penalty_branches_apply')));
    await settle(tester);
    expect(result, {'b1', 'b2'});
  });

  group('photos', () {
    testWidgets('toolbar on one row, a table under it', (tester) async {
      await pump(tester, const Size(1440, 900));
      await goTo(tester, 2);
      final search = tester.getCenter(find.byType(SearchBar)).dy;
      for (final key in [
        'permissions_department_filter',
        'permissions_pin_filter',
        'permissions_desktop_refresh',
      ]) {
        expect(tester.getCenter(find.byKey(Key(key))).dy, closeTo(search, 4));
      }
      final row = find.byKey(const ValueKey('permission_row_pp1'));
      expectStacked(
        tester,
        row,
        find.byKey(const ValueKey('permission_row_pp2')),
      );
      // Every option is on the line.
      for (final key in ['permission_photos_pp1', 'permission_menu_pp1']) {
        expect(
          find.descendant(of: row, matching: find.byKey(ValueKey(key))),
          findsOneWidget,
        );
      }
    });

    testWidgets('the branches link is a 48dp target', (tester) async {
      await pump(tester, const Size(1440, 900));
      await goTo(tester, 2);
      final link = find.ancestor(
        of: find.text('2 فروع'),
        matching: find.byType(InkWell),
      );
      expect(link, findsWidgets);
      expect(tester.getSize(link.first).height, greaterThanOrEqualTo(48));
    });

    testWidgets('departments: apply filters the list', (tester) async {
      await pump(tester, const Size(1440, 900));
      await goTo(tester, 2);
      await tester.tap(find.byKey(const Key('permissions_department_filter')));
      await settle(tester);
      final dialog = find.byKey(const Key('permission_departments_dialog'));
      await capture(tester, 'photos-departments-1440');
      await tester.tap(
        find.descendant(of: dialog, matching: find.byType(FilterChip)).at(1),
      );
      await settle(tester);
      await tester.tap(find.byKey(const Key('permission_departments_apply')));
      await settle(tester);
      expect(dialog, findsNothing);
      expect(
        tester
            .widget<FilterChip>(
              find.byKey(const Key('permissions_department_filter')),
            )
            .selected,
        isTrue,
      );
    });

    testWidgets('dates: a preset is saved from the dialog', (tester) async {
      await pump(tester, const Size(1440, 900));
      await goTo(tester, 2);
      await tester.tap(find.byKey(const ValueKey('permission_menu_pp1')));
      await settle(tester);
      await tester.tap(find.text('تعديل المدة'));
      await settle(tester);
      final dialog = find.byKey(const Key('permission_dates_dialog'));
      expect(dialog, findsOneWidget);
      await capture(tester, 'photos-dates-1440');
      await tester.tap(
        find.descendant(of: dialog, matching: find.byType(FilterChip)).first,
      );
      await settle(tester);
      clearInteractions(photos);
      await tester.tap(find.byKey(const Key('permission_dates_save')));
      await settle(tester);
      final sent =
          verify(() => photos.add(captureAny())).captured.single
              as UpdatePhotoPermissionDatesRequested;
      expect(sent.permissionId, 'pp1');
      expect(sent.endDate.difference(sent.startDate).inDays, 30);
    });
  });

  // An overflow fails the test by itself.
  for (final (width, scale, locale, dark) in const [
    (840.0, 1.0, 'ar', false),
    (840.0, 1.4, 'en', false),
    (1024.0, 1.0, 'en', false),
    (1440.0, 2.0, 'ar', false),
    (1440.0, 1.0, 'ar', true),
    (1920.0, 1.0, 'en', false),
  ]) {
    testWidgets('no overflow at $width x$scale $locale dark:$dark', (
      tester,
    ) async {
      await pump(
        tester,
        Size(width, 800),
        textScale: scale,
        locale: Locale(locale),
        dark: dark,
      );
      final tag = 'w${width.toInt()}-x$scale${dark ? '-dark' : ''}';
      for (final (index, name) in const [
        (2, 'photos'),
        (3, 'search'),
        (4, 'tasks'),
        (5, 'penalties'),
      ]) {
        await goTo(tester, index);
        expectInShell(tester);
        await capture(tester, '$tag-$name');
      }
      await openNotifications(tester);
      expectInShell(tester);
      await capture(tester, '$tag-notifications');
      await openSettings(tester);
      expectInShell(tester);
      await capture(tester, '$tag-settings');
    });
  }
}
