// TAS-532: a task notification of another chain. The loader reads the task
// from the chain in `?org=`, finds the phone's copy that owns it, and offers
// a switch to that chain before opening it. The copy in use is the route
// extra, else CurrentSession (a chain switch moves it, not the AuthBloc),
// else the AuthBloc one.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/error/firestore_error_handler.dart';
import 'package:delegate_app/core/services/push_route.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';
import 'package:delegate_app/features/auth/domain/delegate_chain_merge.dart';
import 'package:delegate_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/home/presentation/chain_auto_switch_session.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_remote_data_source.dart';
import 'package:delegate_app/features/tasks/domain/usecases/delete_task.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_state.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_state.dart';
import 'package:delegate_app/features/tasks/presentation/pages/task_details_loader_screen.dart';
import 'package:delegate_app/features/tasks/presentation/pages/task_details_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockAdminBloc extends Mock implements AdminTasksBloc {}

class _MockDelegateBloc extends Mock implements DelegateTasksBloc {}

class _MockProofs extends Mock implements TaskRemoteDataSource {}

class _MockDeleteTask extends Mock implements DeleteTask {}

class _MockRepo extends Mock implements AuthRepository {}

class _MockAuthBloc extends Mock implements AuthBloc {}

Delegate _copy({
  required String uid,
  required String org,
  String company = 'comp1',
  String companyName = 'شركة',
  String orgName = 'سلسلة',
  UserRole role = UserRole.delegate,
}) => Delegate(
  uid: uid,
  firstName: 'مندوب',
  middleName: 'M',
  lastName: 'تجريبي',
  fullName: 'مندوب تجريبي',
  nationalityID: '12345678901234',
  motherName: 'Mother',
  city: 'Alexandria',
  phoneNumber: '+201000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990, 1, 1),
  organizationUID: org,
  companyUID: company,
  organizationName: orgName,
  companyName: companyName,
  status: DelegateStatus.active,
  delegatePublicId: 'pub-$uid',
  allReceiptCodes: const [],
  createdAt: DateTime(2026, 1, 1),
  createdBy: 'system',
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

Map<String, dynamic> _task({
  required String assignedTo,
  String company = 'comp1',
}) => {
  'title': 'زيارة الفرع',
  'description': 'Body',
  'priority': 'medium',
  'status': 'pending',
  'assignedTo': assignedTo,
  'assignedToName': 'مندوب تجريبي',
  'companyId': company,
  'createdBy': 'sup-1',
  'createdByName': 'Sup',
  'dueDate': Timestamp.fromDate(DateTime(2030, 1, 1)),
  'createdAt': Timestamp.fromDate(DateTime(2026, 11, 2)),
};

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

_MockAuthBloc _bloc(AuthState state) {
  final bloc = _MockAuthBloc();
  when(() => bloc.state).thenReturn(state);
  when(() => bloc.stream).thenAnswer((_) => const Stream.empty());
  when(() => bloc.close()).thenAnswer((_) async {});
  return bloc;
}

void main() {
  final sl = GetIt.instance;
  late FakeFirebaseFirestore db;
  late _MockRepo repo;
  late List<Delegate> persisted;
  late bool Function() savedHasUser;
  var persistFails = false;

  setUpAll(() => registerFallbackValue(<Delegate>[]));

  setUp(() async {
    savedHasUser = firestoreHasAuthUser;
    firestoreHasAuthUser = () => true;
    CurrentSession.reset();
    await sl.reset();
    sl.registerFactory<AdminTasksBloc>(() {
      final b = _MockAdminBloc();
      when(() => b.state).thenReturn(AdminTasksInitial());
      when(() => b.stream).thenAnswer((_) => const Stream.empty());
      when(() => b.close()).thenAnswer((_) async {});
      return b;
    });
    sl.registerFactory<DelegateTasksBloc>(() {
      final b = _MockDelegateBloc();
      when(() => b.state).thenReturn(DelegateTasksInitial());
      when(() => b.stream).thenAnswer((_) => const Stream.empty());
      when(() => b.close()).thenAnswer((_) async {});
      return b;
    });
    final proofs = _MockProofs();
    when(
      () => proofs.getTaskProof(any(), any(), any()),
    ).thenAnswer((_) async => null);
    when(
      () => proofs.listTaskProofs(any(), any()),
    ).thenAnswer((_) async => const []);
    sl.registerLazySingleton<TaskRemoteDataSource>(() => proofs);
    final deleteTask = _MockDeleteTask();
    when(
      () => deleteTask(any(), any()),
    ).thenAnswer((_) async => const Right<Failure, void>(null));
    sl.registerLazySingleton<DeleteTask>(() => deleteTask);

    db = FakeFirebaseFirestore();
    repo = _MockRepo();
    when(
      () => repo.getCachedAllDelegates(),
    ).thenAnswer((_) async => const Right(<Delegate>[]));
    when(() => repo.refreshDelegateProfiles(any())).thenAnswer(
      (_) async =>
          const Right(DelegateProfilesRefresh(delegates: [], fromServer: true)),
    );
    when(
      () => repo.cacheAllDelegates(any()),
    ).thenAnswer((_) async => const Right(null));
    persisted = [];
    persistFails = false;
  });

  tearDown(() async {
    firestoreHasAuthUser = savedHasUser;
    CurrentSession.reset();
    await sl.reset();
  });

  Future<void> seed(String org, String id, Map<String, dynamic> data) => db
      .collection('organizations')
      .doc(org)
      .collection('tasks')
      .doc(id)
      .set(data);

  /// Like the app: `/tasks/:taskId?org=` builds the loader; the homes show
  /// which copy they got in `extra`.
  GoRouter router(
    String initial, {
    Object? extra,
    FetchOverride? fetch,
  }) => GoRouter(
    initialLocation: initial,
    initialExtra: extra,
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Text('splash')),
      for (final p in ['/home', '/admin/home'])
        GoRoute(
          path: p,
          builder: (_, s) => Text(
            'at $p extra=${s.extra is Delegate ? (s.extra! as Delegate).uid : 'none'}',
          ),
        ),
      GoRoute(
        path: '/tasks/:taskId',
        builder: (_, state) => TaskDetailsLoaderScreen(
          taskId: state.pathParameters['taskId'] ?? '',
          delegate: state.extra is Delegate ? state.extra! as Delegate : null,
          org: taskOrgParam(state.uri.queryParameters['org']),
          firestore: db,
          fetchTask: fetch ?? (ref) => ref.get(),
          authRepository: repo,
          persistDelegate: (copy) async {
            if (persistFails) throw StateError('save failed');
            persisted.add(copy);
            CurrentSession.set(copy);
          },
        ),
      ),
    ],
  );

  Widget app(GoRouter r, {AuthBloc? bloc}) {
    final a = MaterialApp.router(
      locale: const Locale('ar'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: r,
    );
    return bloc == null
        ? a
        : BlocProvider<AuthBloc>.value(value: bloc, child: a);
  }

  TaskDetailsScreen details(WidgetTester tester) =>
      tester.widget<TaskDetailsScreen>(find.byType(TaskDetailsScreen));

  group('taskOwnerCopy', () {
    final a = _copy(uid: 'a', org: 'o2', company: 'cA');
    final b = _copy(uid: 'b', org: 'o2', company: 'cB');
    final admin = _copy(uid: 'x', org: 'o2', role: UserRole.admin);
    final other = _copy(uid: 'c', org: 'o3');

    test('the copy whose uid is assignedTo, field role, same chain', () {
      final copies = [admin, a, b, other];
      expect(
        taskOwnerCopy(copies, org: 'o2', assignedTo: 'b', companyId: 'cA'),
        same(b),
      );
      expect(
        taskOwnerCopy(copies, org: 'o3', assignedTo: 'b', companyId: ''),
        isNull,
      );
      expect(
        taskOwnerCopy(copies, org: 'o2', assignedTo: 'x', companyId: ''),
        isNull,
        reason: 'only field-delegate copies',
      );
    });

    test('a task for all delegates takes the copy in its company', () {
      final copies = [a, b];
      expect(
        taskOwnerCopy(copies, org: 'o2', assignedTo: 'all', companyId: 'cB'),
        same(b),
      );
      expect(
        taskOwnerCopy(copies, org: 'o2', assignedTo: 'الكل', companyId: 'cZ'),
        isNull,
      );
      expect(
        taskOwnerCopy(
          copies,
          org: 'o2',
          assignedTo: 'all_branch_marketing',
          companyId: 'cA',
        ),
        isNull,
      );
    });
  });

  testWidgets(
    'company staff open their company\'s task of another chain (TAS-1194)',
    (tester) async {
      final sup = _copy(uid: 'sup-1', org: 'o1', role: UserRole.admin);
      await seed('o2', 't1', _task(assignedTo: 'd-o2'));
      final r = router('/tasks/t1?org=o2', extra: sup);
      addTearDown(r.dispose);
      await tester.pumpWidget(app(r));
      await _settle(tester);
      expect(details(tester).organizationId, 'o2');
      expect(details(tester).isAdmin, isTrue);
    },
  );

  testWidgets('staff of another company do not (TAS-1194)', (tester) async {
    final sup = _copy(
      uid: 'sup-2',
      org: 'o1',
      company: 'comp2',
      role: UserRole.admin,
    );
    await seed('o2', 't1', _task(assignedTo: 'd-o2'));
    final r = router('/tasks/t1?org=o2', extra: sup);
    addTearDown(r.dispose);
    await tester.pumpWidget(app(r));
    await _settle(tester);
    expect(find.byType(TaskDetailsScreen), findsNothing);
  });

  testWidgets('bloc on o1, CurrentSession on o2, org=o2: opens at once', (
    tester,
  ) async {
    final o1 = _copy(uid: 'd-o1', org: 'o1');
    final o2 = _copy(uid: 'd-o2', org: 'o2');
    CurrentSession.set(o2);
    await seed('o2', 't1', _task(assignedTo: 'd-o2'));
    final r = router('/tasks/t1?org=o2');
    addTearDown(r.dispose);
    await tester.pumpWidget(
      app(r, bloc: _bloc(AuthAuthenticated(delegate: o1))),
    );
    await _settle(tester);

    expect(find.byKey(const Key('task_loader_switch_chain')), findsNothing);
    expect(details(tester).organizationId, 'o2');
    expect(details(tester).currentUserId, 'd-o2');
    verifyNever(() => repo.getCachedAllDelegates());

    // «back to home» = the session copy's home, not the bloc's.
    await tester.tap(find.byKey(const Key('task_details_home')));
    await _settle(tester);
    expect(find.text('at /home extra=d-o2'), findsOneWidget);
  });

  testWidgets(
    'two copies in o2: the one that owns the task; switch opens it on the new home',
    (tester) async {
      final o1 = _copy(uid: 'd-o1', org: 'o1');
      final o2a = _copy(
        uid: 'd-o2a',
        org: 'o2',
        company: 'cA',
        companyName: 'أ',
      );
      final o2b = _copy(
        uid: 'd-o2b',
        org: 'o2',
        company: 'cB',
        companyName: 'ب',
        orgName: 'سلسلة٢',
      );
      when(
        () => repo.getCachedAllDelegates(),
      ).thenAnswer((_) async => Right([o1, o2a, o2b]));
      await seed('o2', 't2', _task(assignedTo: 'd-o2b', company: 'cB'));
      final r = router('/tasks/t2?org=o2', extra: o1);
      addTearDown(r.dispose);
      await tester.pumpWidget(app(r));
      await _settle(tester);

      expect(find.byType(TaskDetailsScreen), findsNothing);
      expect(find.byKey(const Key('task_loader_switch_chain')), findsOneWidget);
      expect(find.text('المهمة دي في سلسلة سلسلة٢ - ب.'), findsOneWidget);
      verifyNever(() => repo.refreshDelegateProfiles(any()));

      await tester.tap(find.byKey(const Key('task_loader_switch_button')));
      await _settle(tester);

      expect(persisted.map((d) => d.uid), ['d-o2b']);
      expect(ChainAutoSwitchSession.isPaused('d-o2b'), isTrue);
      expect(details(tester).organizationId, 'o2');
      expect(details(tester).currentUserId, 'd-o2b');
      expect(details(tester).currentUserCompanyId, 'cB');

      // The task sits on the new chain's home: back lands there.
      expect(await tester.binding.handlePopRoute(), isTrue);
      await _settle(tester);
      expect(find.text('at /home extra=d-o2b'), findsOneWidget);
    },
  );

  testWidgets('not in the saved copies: the refreshed copy is found', (
    tester,
  ) async {
    final o1 = _copy(uid: 'd-o1', org: 'o1');
    final o3 = _copy(uid: 'd-o3', org: 'o3');
    when(
      () => repo.getCachedAllDelegates(),
    ).thenAnswer((_) async => Right([o1]));
    when(() => repo.refreshDelegateProfiles(any())).thenAnswer(
      (_) async => Right(
        DelegateProfilesRefresh(
          delegates: [o1, o3],
          fromServer: true,
          allowedIds: {'d-o1', 'd-o3'},
        ),
      ),
    );
    await seed('o3', 't3', _task(assignedTo: 'd-o3'));
    final r = router('/tasks/t3?org=o3', extra: o1);
    addTearDown(r.dispose);
    await tester.pumpWidget(app(r));
    await _settle(tester);

    verify(() => repo.refreshDelegateProfiles('+201000000000')).called(1);
    expect(find.byKey(const Key('task_loader_switch_chain')), findsOneWidget);
    // A field delegate keeps the merged list, like MainScreen.
    final saved =
        verify(() => repo.cacheAllDelegates(captureAny())).captured.single
            as List<Delegate>;
    expect(saved.map((d) => d.uid), containsAll(['d-o1', 'd-o3']));
  });

  testWidgets('refresh has no copy either: «not available», no retry', (
    tester,
  ) async {
    final o1 = _copy(uid: 'd-o1', org: 'o1');
    await seed('o3', 't3', _task(assignedTo: 'someone-else'));
    final r = router('/tasks/t3?org=o3', extra: o1);
    addTearDown(r.dispose);
    await tester.pumpWidget(app(r));
    await _settle(tester);

    verify(() => repo.refreshDelegateProfiles(any())).called(1);
    expect(
      find.byKey(const Key('task_loader_chain_unavailable')),
      findsOneWidget,
    );
    expect(find.text('المهمة دي في سلسلة مش متاحة على حسابك.'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('a refreshed copy sign-in did not allow is not used', (
    tester,
  ) async {
    final o1 = _copy(uid: 'd-o1', org: 'o1');
    final o3 = _copy(uid: 'd-o3', org: 'o3');
    when(
      () => repo.getCachedAllDelegates(),
    ).thenAnswer((_) async => Right([o1]));
    when(() => repo.refreshDelegateProfiles(any())).thenAnswer(
      (_) async => Right(
        DelegateProfilesRefresh(
          delegates: [o1, o3],
          fromServer: true,
          allowedIds: {'d-o1'},
        ),
      ),
    );
    await seed('o3', 't3', _task(assignedTo: 'd-o3'));
    final r = router('/tasks/t3?org=o3', extra: o1);
    addTearDown(r.dispose);
    await tester.pumpWidget(app(r));
    await _settle(tester);

    expect(
      find.byKey(const Key('task_loader_chain_unavailable')),
      findsOneWidget,
    );
  });

  testWidgets('staff copy in use: the saved list is not rewritten', (
    tester,
  ) async {
    // Another company: staff open their own company's tasks with no switch.
    final admin = _copy(
      uid: 'a-o1',
      org: 'o1',
      company: 'comp2',
      role: UserRole.admin,
    );
    final o3 = _copy(uid: 'd-o3', org: 'o3');
    when(() => repo.refreshDelegateProfiles(any())).thenAnswer(
      (_) async =>
          Right(DelegateProfilesRefresh(delegates: [o3], fromServer: true)),
    );
    await seed('o3', 't3', _task(assignedTo: 'd-o3'));
    final r = router('/tasks/t3?org=o3', extra: admin);
    addTearDown(r.dispose);
    await tester.pumpWidget(app(r));
    await _settle(tester);

    expect(find.byKey(const Key('task_loader_switch_chain')), findsOneWidget);
    verifyNever(() => repo.cacheAllDelegates(any()));
  });

  testWidgets('saved copies unreadable: the refresh is not written over them', (
    tester,
  ) async {
    final o1 = _copy(uid: 'd-o1', org: 'o1');
    final o3 = _copy(uid: 'd-o3', org: 'o3');
    when(
      () => repo.getCachedAllDelegates(),
    ).thenAnswer((_) async => const Left(CacheFailure('read failed')));
    when(() => repo.refreshDelegateProfiles(any())).thenAnswer(
      (_) async =>
          Right(DelegateProfilesRefresh(delegates: [o3], fromServer: false)),
    );
    await seed('o3', 't3', _task(assignedTo: 'd-o3'));
    final r = router('/tasks/t3?org=o3', extra: o1);
    addTearDown(r.dispose);
    await tester.pumpWidget(app(r));
    await _settle(tester);

    expect(find.byKey(const Key('task_loader_switch_chain')), findsOneWidget);
    verifyNever(() => repo.cacheAllDelegates(any()));
  });

  testWidgets('staff with a copy of the same role there: switch to it', (
    tester,
  ) async {
    // Two companies: the same company opens with no switch (TAS-1194).
    final a1 = _copy(
      uid: 'a-o1',
      org: 'o1',
      company: 'comp2',
      role: UserRole.admin,
    );
    final a2 = _copy(uid: 'a-o2', org: 'o2', role: UserRole.admin);
    when(
      () => repo.getCachedAllDelegates(),
    ).thenAnswer((_) async => Right([a1, a2]));
    await seed('o2', 't2', _task(assignedTo: 'some-delegate'));
    final r = router('/tasks/t2?org=o2', extra: a1);
    addTearDown(r.dispose);
    await tester.pumpWidget(app(r));
    await _settle(tester);

    expect(find.byKey(const Key('task_loader_switch_chain')), findsOneWidget);
    await tester.tap(find.byKey(const Key('task_loader_switch_button')));
    await _settle(tester);
    expect(persisted.map((d) => d.uid), ['a-o2']);
    expect(details(tester).organizationId, 'o2');
    expect(details(tester).isAdmin, isTrue);
  });

  testWidgets('super admin sees every chain: opens from org, no switch', (
    tester,
  ) async {
    final sa = _copy(uid: 'sa', org: 'o1', role: UserRole.superAdmin);
    await seed('o2', 't2', _task(assignedTo: 'some-delegate'));
    final r = router('/tasks/t2?org=o2', extra: sa);
    addTearDown(r.dispose);
    await tester.pumpWidget(app(r));
    await _settle(tester);

    expect(find.byKey(const Key('task_loader_switch_chain')), findsNothing);
    expect(details(tester).organizationId, 'o2');
    verifyNever(() => repo.getCachedAllDelegates());
  });

  testWidgets('the switch fails: error with retry, not a stuck button', (
    tester,
  ) async {
    final o1 = _copy(uid: 'd-o1', org: 'o1');
    final o2 = _copy(uid: 'd-o2', org: 'o2');
    when(
      () => repo.getCachedAllDelegates(),
    ).thenAnswer((_) async => Right([o1, o2]));
    await seed('o2', 't2', _task(assignedTo: 'd-o2'));
    persistFails = true;
    final r = router('/tasks/t2?org=o2', extra: o1);
    addTearDown(r.dispose);
    await tester.pumpWidget(app(r));
    await _settle(tester);

    await tester.tap(find.byKey(const Key('task_loader_switch_button')));
    await _settle(tester);
    expect(find.byKey(const Key('task_loader_error')), findsOneWidget);
    expect(find.byType(TaskDetailsScreen), findsNothing);
    expect(persisted, isEmpty);

    persistFails = false;
    await tester.tap(find.widgetWithText(FilledButton, 'إعادة المحاولة'));
    await _settle(tester);
    expect(find.byKey(const Key('task_loader_switch_chain')), findsOneWidget);
  });

  testWidgets('read refused in the other chain: «not available»', (
    tester,
  ) async {
    final o1 = _copy(uid: 'd-o1', org: 'o1');
    final r = router(
      '/tasks/t9?org=o9',
      extra: o1,
      fetch: (_) async => throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      ),
    );
    addTearDown(r.dispose);
    await tester.pumpWidget(app(r));
    await _settle(tester);

    expect(
      find.byKey(const Key('task_loader_chain_unavailable')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('task_loader_missing')), findsNothing);
  });

  // TAS-1028: a push of chain o2 tapped while the app wakes up from the
  // background: the network is not back yet (`unavailable`), so the first
  // reads fail. The page waits and reads again instead of «حدث خطأ».
  testWidgets('network not back yet: reads again, then offers the switch', (
    tester,
  ) async {
    final o1 = _copy(uid: 'd-o1', org: 'o1');
    final o2 = _copy(uid: 'd-o2', org: 'o2');
    when(
      () => repo.getCachedAllDelegates(),
    ).thenAnswer((_) async => Right([o1, o2]));
    await seed('o2', 't1', _task(assignedTo: 'd-o2'));
    var calls = 0;
    final r = router(
      '/tasks/t1?org=o2',
      extra: o1,
      fetch: (ref) async {
        calls++;
        if (calls <= 2) {
          throw FirebaseException(
            plugin: 'cloud_firestore',
            code: 'unavailable',
          );
        }
        return ref.get();
      },
    );
    addTearDown(r.dispose);
    await tester.pumpWidget(app(r));
    await _settle(tester);

    // Still waiting, no error while the retries run.
    expect(find.byKey(const Key('task_loader_error')), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    await _settle(tester);

    expect(calls, 3);
    expect(find.byKey(const Key('task_loader_error')), findsNothing);
    expect(find.byKey(const Key('task_loader_switch_chain')), findsOneWidget);
  });

  testWidgets('network never comes back: error with retry after the waits', (
    tester,
  ) async {
    final o1 = _copy(uid: 'd-o1', org: 'o1');
    var calls = 0;
    final r = router(
      '/tasks/t1?org=o2',
      extra: o1,
      fetch: (_) async {
        calls++;
        throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
      },
    );
    addTearDown(r.dispose);
    await tester.pumpWidget(app(r));
    await tester.pump(const Duration(seconds: 8));
    await _settle(tester);

    expect(calls, taskLoadRetryDelays.length + 1);
    expect(find.byKey(const Key('task_loader_error')), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
  });

  testWidgets('org in the link but no signed-in copy: error with retry', (
    tester,
  ) async {
    final r = router('/tasks/t1?org=o2');
    addTearDown(r.dispose);
    await tester.pumpWidget(app(r, bloc: _bloc(const AuthUnauthenticated())));
    await _settle(tester);

    expect(find.byKey(const Key('task_loader_error')), findsOneWidget);
    expect(find.byKey(const Key('task_loader_missing')), findsNothing);
    expect(find.byType(FilledButton), findsOneWidget);
    verifyNever(() => repo.getCachedAllDelegates());
  });
}

typedef FetchOverride =
    Future<DocumentSnapshot<Map<String, dynamic>>> Function(
      DocumentReference<Map<String, dynamic>> ref,
    );
