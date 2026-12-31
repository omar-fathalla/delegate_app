import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_completions.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_remote_data_source.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/domain/usecases/get_delegate_tasks.dart';
import 'package:delegate_app/features/tasks/domain/usecases/update_task.dart';
import 'package:delegate_app/features/tasks/domain/usecases/update_task_status.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_state.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/pages/task_details_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockAdminBloc extends Mock implements AdminTasksBloc {}

class _MockGet extends Mock implements GetDelegateTasks {}

class _MockStatus extends Mock implements UpdateTaskStatus {}

class _MockUpdate extends Mock implements UpdateTask {}

class _MockProofs extends Mock implements TaskRemoteDataSource {}

/// TAS-650: the details screen has its own DelegateTasksBloc. Every save
/// must reach the screen: «Task updated successfully» after each successful
/// save (start then notes, notes twice, notes after «done»), and a revert
/// after each failed one, even when the status or the message is the same
/// as the save before.
void main() {
  final sl = GetIt.instance;
  late _MockUpdate update;

  TaskEntity task({TaskStatus status = TaskStatus.pending}) => TaskEntity(
    uid: 't1',
    title: 'Title',
    description: 'Body',
    priority: TaskPriority.medium,
    status: status,
    assignedTo: 'del-1',
    assignedToName: 'Del',
    companyId: 'c1',
    createdBy: 'sup-1',
    createdByName: 'Sup',
    dueDate: DateTime(2026, 12, 20),
    createdAt: DateTime(2026, 12, 1),
  );

  setUpAll(() => registerFallbackValue(task()));

  setUp(() {
    sl.reset();
    update = _MockUpdate();
    sl.registerFactory<AdminTasksBloc>(() {
      final b = _MockAdminBloc();
      when(() => b.state).thenReturn(AdminTasksInitial());
      when(() => b.stream).thenAnswer((_) => const Stream.empty());
      when(() => b.close()).thenAnswer((_) async {});
      return b;
    });
    // The real bloc, so its states (and their equality) reach the screen.
    sl.registerFactory<DelegateTasksBloc>(
      () => DelegateTasksBloc(
        getDelegateTasks: _MockGet(),
        updateTaskStatus: _MockStatus(),
        updateTask: update,
        completions: TaskCompletions(FakeFirebaseFirestore()),
        selfId: () => 'del-1',
      ),
    );
  });

  Future<void> pump(WidgetTester tester, TaskEntity t) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final proofs = _MockProofs();
    when(
      () => proofs.getTaskProof(any(), any(), any()),
    ).thenAnswer((_) async => null);
    when(
      () => proofs.listTaskProofs(any(), any()),
    ).thenAnswer((_) async => const []);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: TaskDetailsScreen(
          task: t,
          isAdmin: false,
          organizationId: 'o1',
          authUidOverride: 'del-1',
          currentUserId: 'del-1',
          currentUserRole: 'delegate',
          currentUserCompanyId: 'c1',
          proofSource: proofs,
        ),
      ),
    );
    await tester.pump();
  }

  final saved = find.text('Task updated successfully');
  final start = find.byKey(const Key('taskStartButton'));
  final finish = find.byKey(const Key('taskCompleteButton'));

  /// Closes the snackbar, so the next one is a new one.
  Future<void> clearSnack(WidgetTester tester) async {
    ScaffoldMessenger.of(
      tester.element(find.byType(Scaffold).first),
    ).removeCurrentSnackBar();
    await tester.pumpAndSettle();
    expect(saved, findsNothing);
  }

  Future<void> tapAndSettle(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> saveNotes(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const Key('task_notes_field')), text);
    await tester.pump();
    await tapAndSettle(tester, find.byKey(const Key('task_save_button')));
  }

  void succeed() => when(
    () => update(any(), any()),
  ).thenAnswer((_) async => const Right(null));

  testWidgets('start, then a save with the same status: saved twice', (
    tester,
  ) async {
    succeed();
    await pump(tester, task());
    await tapAndSettle(tester, start);
    expect(saved, findsOneWidget);
    expect(finish, findsOneWidget);
    await clearSnack(tester);

    await saveNotes(tester, 'first');
    expect(saved, findsOneWidget);
    await clearSnack(tester);

    // A second save in a row, still in progress.
    await saveNotes(tester, 'second');
    expect(saved, findsOneWidget);
    verify(() => update(any(), any())).called(3);
  });

  testWidgets('a save after «done» (done = done): saved again', (tester) async {
    succeed();
    await pump(tester, task(status: TaskStatus.inProgress));
    await tapAndSettle(tester, finish);
    expect(saved, findsOneWidget);
    await clearSnack(tester);

    await saveNotes(tester, 'after done');
    expect(saved, findsOneWidget);
  });

  testWidgets('start fails twice with the same message: reverted twice', (
    tester,
  ) async {
    when(
      () => update(any(), any()),
    ).thenAnswer((_) async => const Left(ServerFailure('offline')));
    await pump(tester, task());

    for (var i = 0; i < 2; i++) {
      await tapAndSettle(tester, start);
      expect(find.text('offline'), findsOneWidget, reason: 'attempt $i');
      expect(start, findsOneWidget, reason: 'attempt $i: back to start');
      expect(finish, findsNothing, reason: 'attempt $i');
      ScaffoldMessenger.of(
        tester.element(find.byType(Scaffold).first),
      ).removeCurrentSnackBar();
      await tester.pumpAndSettle();
    }
    verify(() => update(any(), any())).called(2);
  });

  // TAS-1182: Finish takes the place of Start at once.
  testWidgets('a double press on start saves once and does not finish', (
    tester,
  ) async {
    succeed();
    await pump(tester, task());
    await tester.ensureVisible(start);
    final at = tester.getCenter(start);
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(at);
    await tester.pumpAndSettle();
    final sent = verify(() => update(any(), captureAny())).captured;
    expect(sent, hasLength(1));
    expect((sent.single as TaskEntity).status, TaskStatus.inProgress);
    expect(finish, findsOneWidget);

    // A deliberate press later still finishes.
    await tester.pump(const Duration(seconds: 2));
    await tapAndSettle(tester, finish);
    verify(() => update(any(), any())).called(1);
  });
}
