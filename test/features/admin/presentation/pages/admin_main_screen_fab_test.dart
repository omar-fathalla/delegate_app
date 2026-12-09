// TAS-627: the tabs of AdminMainScreen (company supervisor, organization
// admin, super admin) draw their FAB on the shell Scaffold, like the
// delegate shell after TAS-619. A snackbar that stays until closed (TAS-593)
// is drawn by the outer Scaffold only, and lifted above that Scaffold's FAB
// only, so with the FAB on the inner tab Scaffold it covered it.
//
// The shell is the real AdminMainScreen; the FAB tabs are the real pages
// (fake blocs / FakeFirebaseFirestore). The other tabs are placeholders
// (AdminMainScreen.debugScreens) so the test needs no Firebase data.
import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart' show Right;
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/widgets/shell_fab.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_bloc.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_event.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_state.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_delegates_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_main_screen.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_leaves_and_excuses_screen.dart';
import 'package:delegate_app/features/notifications/presentation/bloc/notification_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_event.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_state.dart';
import 'package:delegate_app/features/penalties/presentation/pages/admin_penalties_list_page.dart';
import 'package:delegate_app/features/penalties/presentation/pages/company_penalties_settings_page.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/domain/usecases/delete_task.dart';
import 'package:delegate_app/features/tasks/domain/usecases/get_admin_tasks.dart';
import 'package:delegate_app/features/tasks/domain/usecases/update_task.dart';
import 'package:delegate_app/features/tasks/domain/usecases/update_task_status.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/pages/admin_tasks_screen.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
// Transitive test helper of firebase_core (fake Firebase app, no network).
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDelegatesBloc
    extends MockBloc<AdminDelegatesEvent, AdminDelegatesState>
    implements AdminDelegatesBloc {}

class _FakeNotificationBloc
    extends MockBloc<NotificationEvent, NotificationState>
    implements NotificationBloc {}

class _FakePenaltyBloc extends MockBloc<PenaltyEvent, PenaltyState>
    implements PenaltyBloc {}

class _MockGetAdminTasks extends Mock implements GetAdminTasks {}

class _MockUpdateTaskStatus extends Mock implements UpdateTaskStatus {}

class _MockUpdateTask extends Mock implements UpdateTask {}

class _MockDeleteTask extends Mock implements DeleteTask {}

Delegate _person(UserRole role, {String companyUID = 'seed-fake-co-alpha'}) =>
    Delegate(
      uid: 'seed-fake-tas627-${role.name}',
      firstName: 'Fake',
      middleName: '',
      lastName: 'Staff',
      fullName: 'Fake Staff TAS-627',
      nationalityID: '',
      motherName: '',
      city: '',
      phoneNumber: '01000000627',
      gender: DelegateGender.male,
      position: DelegatePosition.supervisor,
      birthDate: DateTime(1990),
      organizationUID: 'seed-fake-hr-org',
      organizationName: 'Fake Test Organization',
      companyUID: companyUID,
      companyName: 'Fake Company Alpha',
      status: DelegateStatus.active,
      delegatePublicId: '',
      allReceiptCodes: const [],
      createdAt: DateTime(2026),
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

Widget _placeholder(String name) => Center(child: Text('placeholder $name'));

/// A placeholder tab with a button that shows a snackbar that stays until
/// closed, from inside the tab (like the real approve / logout messages).
class _SnackTab extends StatelessWidget {
  const _SnackTab();

  @override
  Widget build(BuildContext context) => Center(
    child: TextButton(
      key: const Key('showSnack'),
      onPressed: () => showTashilSnackBar(context, 'رسالة ثابتة TAS-627'),
      child: const Text('snack'),
    ),
  );
}

/// A tab whose FAB action awaits and then uses the screen's own context,
/// the way the real tabs do (Navigator.of(context) / context.read).
class _AwaitingTab extends StatefulWidget {
  const _AwaitingTab({required this.gate, required this.done});

  final Completer<void> gate;
  final void Function(bool screenMounted) done;

  @override
  State<_AwaitingTab> createState() => _AwaitingTabState();
}

class _AwaitingTabState extends State<_AwaitingTab> {
  @override
  Widget build(BuildContext context) {
    final fab = FloatingActionButton.extended(
      key: const Key('awaitFab'),
      onPressed: () async {
        await widget.gate.future;
        widget.done(context.mounted);
        if (context.mounted) {
          showTashilSnackBar(context, 'بعد الانتظار');
        }
      },
      icon: const Icon(Icons.add_rounded),
      label: const Text('انتظار'),
    );
    final hosted = ShellFabHost.maybeOf(context) != null;
    return ShellFab(
      fab: hosted ? fab : null,
      child: Scaffold(
        body: const SizedBox.expand(),
        floatingActionButton: hosted ? null : fab,
      ),
    );
  }
}

late FakeFirebaseFirestore _firestore;
late _FakePenaltyBloc _penaltyBloc;

List<Widget> Function(Delegate) _screensFor(UserRole role) => (d) {
  switch (role) {
    case UserRole.admin:
      return [
        const _SnackTab(),
        AdminDelegatesScreen(adminDelegate: d),
        _placeholder('attendance'),
        HRLeavesAndExcusesScreen(
          hrDelegate: d,
          showAppBar: false,
          firestore: _firestore,
        ),
      ];
    case UserRole.organizationAdmin:
      return [
        const _SnackTab(),
        AdminTasksScreen(adminDelegate: d),
        _placeholder('permissions'),
        BlocProvider<PenaltyBloc>.value(
          value: _penaltyBloc,
          child: CompanyPenaltiesSettingsPage(delegate: d),
        ),
      ];
    case UserRole.superAdmin:
      return [
        const _SnackTab(),
        _placeholder('anti fraud'),
        _placeholder('notifications'),
        BlocProvider<PenaltyBloc>.value(
          value: _penaltyBloc,
          child: AdminPenaltiesListPage(adminDelegate: d, showAppBar: false),
        ),
      ];
    default:
      throw UnimplementedError('$role');
  }
};

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// The test font draws every glyph as a full square, so some filter rows
/// overflow at 360dp in tests only; that is not what this file checks.
void _ignoreOverflow() {
  final original = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('overflowed')) return;
    original?.call(details);
  };
  addTearDown(() => FlutterError.onError = original);
}

Future<void> _pumpShell(
  WidgetTester t, {
  required UserRole role,
  required double width,
  List<Widget> Function(Delegate)? screens,
}) async {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  _ignoreOverflow();
  AdminMainScreen.debugScreens = screens ?? _screensFor(role);
  addTearDown(() => AdminMainScreen.debugScreens = null);
  await t.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: AdminMainScreen(delegate: _person(role)),
    ),
  );
  await _settle(t);
}

Future<void> _selectTab(WidgetTester t, int index) async {
  await t.tap(find.byType(NavigationDestination).at(index));
  await _settle(t);
}

Future<void> _showStickySnack(WidgetTester t) async {
  await _selectTab(t, 0);
  await t.tap(find.byKey(const Key('showSnack')));
  await _settle(t);
}

/// The FAB with [label] is the shell's (inside ShellFabOutlet), is not
/// under the snackbar, and takes the tap. (The shell Scaffold places the
/// two apart; which one goes on top depends on the snackbar behaviour.)
void _expectShellFabClearOfSnack(WidgetTester t, String label) {
  final fab = find.ancestor(
    of: find.text(label),
    matching: find.byType(FloatingActionButton),
  );
  expect(fab, findsOneWidget, reason: '$label FAB');
  expect(
    find.ancestor(of: fab, matching: find.byType(ShellFabOutlet)),
    findsOneWidget,
    reason: '$label must be drawn on the shell Scaffold',
  );
  final snack = find.byType(SnackBar);
  expect(snack, findsOneWidget, reason: 'the sticky snackbar stays');
  final fabRect = t.getRect(fab);
  final snackRect = t.getRect(snack);
  expect(
    fabRect.overlaps(snackRect),
    isFalse,
    reason: 'snackbar $snackRect covers $label $fabRect',
  );
  expect(fab.hitTestable(), findsOneWidget, reason: '$label takes the tap');
}

void main() {
  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    registerFallbackValue(
      const LoadCompanyDelegates(organizationUID: '', companyUID: ''),
    );
    registerFallbackValue(const LoadAllPenaltiesEvent());
    registerFallbackValue(TaskStatus.pending);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    WebRuntimePolicy.debugIsWebOverride = false;
    _firestore = FakeFirebaseFirestore();
    sl.allowReassignment = true;

    final delegates = _FakeDelegatesBloc();
    whenListen(
      delegates,
      const Stream<AdminDelegatesState>.empty(),
      initialState: AdminDelegatesLoaded(delegates: const []),
    );
    sl.registerFactory<AdminDelegatesBloc>(() => delegates);

    final notifications = _FakeNotificationBloc();
    whenListen(
      notifications,
      const Stream<NotificationState>.empty(),
      initialState: NotificationInitial(),
    );
    sl.registerFactory<NotificationBloc>(() => notifications);

    final get = _MockGetAdminTasks();
    when(
      () => get(
        any(),
        any(),
        status: any(named: 'status'),
        limit: any(named: 'limit'),
        lastDoc: any(named: 'lastDoc'),
        adminId: any(named: 'adminId'),
        adminRoleName: any(named: 'adminRoleName'),
      ),
    ).thenAnswer((_) async => const Right(<TaskEntity>[]));
    sl.registerFactory<AdminTasksBloc>(
      () => AdminTasksBloc(
        getAdminTasks: get,
        updateTaskStatus: _MockUpdateTaskStatus(),
        updateTask: _MockUpdateTask(),
        deleteTask: _MockDeleteTask(),
      ),
    );

    _penaltyBloc = _FakePenaltyBloc();
    whenListen(
      _penaltyBloc,
      const Stream<PenaltyState>.empty(),
      initialState: const PenaltyLoadedState(
        penalties: [],
        totalFineAmount: 0,
        deductedAmount: 0,
      ),
    );
  });

  tearDown(() {
    WebRuntimePolicy.debugReset();
    for (final unregister in [
      () => sl.unregister<AdminDelegatesBloc>(),
      () => sl.unregister<NotificationBloc>(),
      () => sl.unregister<AdminTasksBloc>(),
    ]) {
      unregister();
    }
  });

  // Role → (tab index, page, FAB label) for every tab with a FAB (ticket
  // table).
  final cases = <UserRole, List<(int, Type, String)>>{
    UserRole.admin: [
      (1, AdminDelegatesScreen, 'إضافة مندوب'),
      (3, HRLeavesAndExcusesScreen, 'تسجيل'),
    ],
    UserRole.organizationAdmin: [
      (1, AdminTasksScreen, 'إنشاء مهمة'),
      (3, CompanyPenaltiesSettingsPage, 'تسجيل مخالفة'),
    ],
    UserRole.superAdmin: [(3, AdminPenaltiesListPage, 'تسجيل غرامة جديدة')],
  };

  for (final width in [360.0, 800.0]) {
    for (final entry in cases.entries) {
      final role = entry.key;
      testWidgets(
        '${role.name} @ ${width.toInt()}: each tab FAB is on the shell and '
        'stays above the sticky snackbar',
        (t) async {
          await _pumpShell(t, role: role, width: width);
          // Tab 0 first: tabs not opened yet (lazy) publish no FAB.
          expect(find.byType(FloatingActionButton), findsNothing);

          // The ticket's case: the tab shows a message that stays (e.g.
          // approving a leave) while its FAB is up.
          for (final (index, page, label) in entry.value) {
            await _selectTab(t, index);
            final pageContext = t.element(find.byType(page));
            showTashilSnackBar(pageContext, 'رسالة من التاب TAS-627');
            await _settle(t);
            await t.pump(const Duration(minutes: 1));
            await _settle(t);
            _expectShellFabClearOfSnack(t, label);
            // Only the current tab's FAB, never an old one.
            expect(find.byType(FloatingActionButton), findsOneWidget);
            ScaffoldMessenger.of(pageContext).removeCurrentSnackBar();
            await _settle(t);
          }

          // A message from another tab that is still up when the FAB tab
          // opens.
          await _showStickySnack(t);
          for (final (index, _, label) in entry.value) {
            await _selectTab(t, index);
            _expectShellFabClearOfSnack(t, label);
            expect(find.byType(FloatingActionButton), findsOneWidget);
          }

          // Back to a tab without a FAB: the shell FAB goes away.
          await _selectTab(t, 0);
          expect(find.byType(FloatingActionButton), findsNothing);
          expect(find.byType(SnackBar), findsOneWidget);
        },
      );
    }
  }

  testWidgets('company supervisor: switching between the two FAB tabs swaps '
      'the FAB', (t) async {
    await _pumpShell(t, role: UserRole.admin, width: 360);
    await _selectTab(t, 1);
    expect(find.text('إضافة مندوب'), findsOneWidget);
    await _selectTab(t, 3);
    expect(find.text('إضافة مندوب'), findsNothing);
    expect(
      find.ancestor(
        of: find.text('تسجيل'),
        matching: find.byType(ShellFabOutlet),
      ),
      findsOneWidget,
    );
    await _selectTab(t, 1);
    expect(find.text('تسجيل'), findsNothing);
    expect(find.text('إضافة مندوب'), findsOneWidget);
  });

  testWidgets('web (all supervisor tools): Delegates FAB on the shell, no FAB '
      'on Requests', (t) async {
    WebRuntimePolicy.debugIsWebOverride = true;
    await _pumpShell(t, role: UserRole.admin, width: 1280);
    await _selectTab(t, 1);
    expect(
      find.ancestor(
        of: find.text('إضافة مندوب'),
        matching: find.byType(ShellFabOutlet),
      ),
      findsOneWidget,
    );
    await _selectTab(t, 3);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('FAB action awaiting while the tab changes still has the '
      'screen context', (t) async {
    final gate = Completer<void>();
    bool? mountedAfterAwait;
    await _pumpShell(
      t,
      role: UserRole.admin,
      width: 360,
      screens: (_) => [
        const _SnackTab(),
        _AwaitingTab(gate: gate, done: (m) => mountedAfterAwait = m),
        _placeholder('attendance'),
        _placeholder('requests'),
      ],
    );
    await _selectTab(t, 1);
    await t.tap(find.byKey(const Key('awaitFab')));
    await t.pump();
    await _selectTab(t, 2);
    expect(find.byKey(const Key('awaitFab')), findsNothing);

    gate.complete();
    await _settle(t);
    expect(mountedAfterAwait, isTrue);
    expect(t.takeException(), isNull);
    expect(find.text('بعد الانتظار'), findsOneWidget);
  });

  testWidgets('a FAB page opened on its own keeps the FAB on its Scaffold', (
    t,
  ) async {
    t.view.physicalSize = const Size(360, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    _ignoreOverflow();
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HRLeavesAndExcusesScreen(
          hrDelegate: _person(UserRole.admin),
          showAppBar: true,
          firestore: _firestore,
        ),
      ),
    );
    await _settle(t);
    final fab = find.ancestor(
      of: find.text('تسجيل'),
      matching: find.byType(FloatingActionButton),
    );
    expect(fab, findsOneWidget);
    expect(
      find.ancestor(of: fab, matching: find.byType(ShellFabOutlet)),
      findsNothing,
    );
  });
}
