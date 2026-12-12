// TAS-527 (Grok review of PR #687, point 2): a task opened from a push
// (`appRouter.go`) is the only page on the stack. The loaded task, not just
// the «missing» / error states, needs a way back: a «back to home» button in
// the app bar and system back going home instead of closing the app. Deleting
// the task from that page goes home too, instead of popping the last page.
// Opened from the list (something under it) nothing changes.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_remote_data_source.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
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
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockAdminBloc extends Mock implements AdminTasksBloc {}

class _MockDelegateBloc extends Mock implements DelegateTasksBloc {}

class _MockProofs extends Mock implements TaskRemoteDataSource {}

class _MockDeleteTask extends Mock implements DeleteTask {}

Delegate _delegate() => Delegate(
  uid: 'd1',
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
  organizationUID: 'org1',
  companyUID: 'comp1',
  organizationName: 'منظمة',
  companyName: 'شركة',
  status: DelegateStatus.active,
  delegatePublicId: 'pub1',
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
  role: UserRole.delegate,
);

Widget _app(GoRouter router) => MaterialApp.router(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  routerConfig: router,
);

/// Lets the loader's read and the page transitions finish without
/// `pumpAndSettle` (the details page may keep a progress indicator running).
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  final sl = GetIt.instance;
  late _MockDeleteTask deleteTask;

  setUp(() async {
    // Awaited: an unawaited reset can finish after the registrations below
    // and drop them.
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
    deleteTask = _MockDeleteTask();
    when(
      () => deleteTask(any(), any()),
    ).thenAnswer((_) async => const Right<Failure, void>(null));
    sl.registerLazySingleton<DeleteTask>(() => deleteTask);
  });

  tearDown(sl.reset);

  group('loaded task opened by the loader', () {
    late FakeFirebaseFirestore db;

    setUp(() async {
      db = FakeFirebaseFirestore();
      await db
          .collection('organizations')
          .doc('org1')
          .collection('tasks')
          .doc('t1')
          .set({
            'title': 'زيارة الفرع',
            'description': 'Body',
            'priority': 'medium',
            'status': 'pending',
            'assignedTo': 'd1',
            'assignedToName': 'مندوب تجريبي',
            'companyId': 'comp1',
            'createdBy': 'sup-1',
            'createdByName': 'Sup',
            'dueDate': Timestamp.fromDate(DateTime(2030, 1, 1)),
            'createdAt': Timestamp.fromDate(DateTime(2026, 11, 2)),
          });
    });

    Widget loader() => TaskDetailsLoaderScreen(
      taskId: 't1',
      delegate: _delegate(),
      firestore: db,
      fetchTask: (ref) => ref.get(),
    );

    GoRouter pushRouter() => GoRouter(
      initialLocation: '/tasks/t1',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('splash')),
        GoRoute(path: '/tasks/:taskId', builder: (_, _) => loader()),
      ],
    );

    testWidgets('from a push: «back to home» in the app bar goes to /', (
      tester,
    ) async {
      final router = pushRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(_app(router));
      await _settle(tester);

      expect(find.byType(TaskDetailsScreen), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      final home = find.byKey(const Key('task_details_home'));
      expect(home, findsOneWidget);
      expect(
        find.descendant(of: find.byType(AppBar), matching: home),
        findsOneWidget,
      );

      await tester.tap(home);
      await _settle(tester);
      expect(find.text('splash'), findsOneWidget);
      expect(find.byType(TaskDetailsScreen), findsNothing);
    });

    testWidgets('from a push: system back goes to /, app stays open', (
      tester,
    ) async {
      final router = pushRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(_app(router));
      await _settle(tester);
      expect(find.byType(TaskDetailsScreen), findsOneWidget);

      final handled = await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(handled, isTrue);
      expect(find.text('splash'), findsOneWidget);
    });

    testWidgets('from the list (can pop): back arrow, no home button', (
      tester,
    ) async {
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Text('list')),
          GoRoute(path: '/tasks/:taskId', builder: (_, _) => loader()),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(_app(router));
      await _settle(tester);
      router.push('/tasks/t1');
      await _settle(tester);

      expect(find.byType(TaskDetailsScreen), findsOneWidget);
      expect(find.byKey(const Key('task_details_home')), findsNothing);
      expect(find.byType(BackButton), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await _settle(tester);
      expect(find.text('list'), findsOneWidget);
    });
  });

  group('sender deletes the task', () {
    TaskEntity task() => TaskEntity(
      uid: 't1',
      title: 'Title',
      description: 'Body',
      priority: TaskPriority.medium,
      status: TaskStatus.pending,
      assignedTo: 'del-1',
      assignedToName: 'Del',
      companyId: 'c1',
      createdBy: 'sup-1',
      createdByName: 'Sup',
      dueDate: DateTime(2030, 1, 1),
      createdAt: DateTime(2026, 11, 2),
    );

    Widget details() => TaskDetailsScreen(
      task: task(),
      isAdmin: true,
      organizationId: 'o1',
      authUidOverride: 'sup-1',
    );

    Future<void> deleteFromMenu(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('task-more-actions')));
      await _settle(tester);
      await tester.tap(find.text('Delete'));
      await _settle(tester);
      final dialog = find.byKey(const Key('deleteTaskDialog'));
      expect(dialog, findsOneWidget);
      await tester.tap(
        find.descendant(of: dialog, matching: find.text('Delete')),
      );
      await _settle(tester);
      verify(() => deleteTask('o1', 't1')).called(1);
    }

    testWidgets('page opened from a push: goes home, nothing popped off', (
      tester,
    ) async {
      final router = GoRouter(
        initialLocation: '/tasks/t1',
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Text('splash')),
          GoRoute(path: '/tasks/:taskId', builder: (_, _) => details()),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(_app(router));
      await _settle(tester);

      await deleteFromMenu(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('splash'), findsOneWidget);
      expect(find.byType(TaskDetailsScreen), findsNothing);
    });

    testWidgets('page opened from the list: pops back to the list', (
      tester,
    ) async {
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Text('list')),
          GoRoute(path: '/tasks/:taskId', builder: (_, _) => details()),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(_app(router));
      await _settle(tester);
      final result = router.push<bool>('/tasks/t1');
      await _settle(tester);

      await deleteFromMenu(tester);

      expect(find.text('list'), findsOneWidget);
      expect(await result, isTrue);
    });
  });
}
