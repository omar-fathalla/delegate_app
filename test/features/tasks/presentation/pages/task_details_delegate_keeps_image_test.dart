import 'package:dartz/dartz.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_completions.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_remote_data_source.dart';
import 'package:delegate_app/features/tasks/data/models/task_model.dart';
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

/// Prod 2026-12-21 (Maha, task «سموحة», problem JZ7JH6): a delegate's save
/// on a task that carries the sender's image. Outside the sender's edit
/// form the screen read the empty edit list as «image removed», so the
/// save cleared imagePath/imagePaths and set editedAt. The rules let a
/// delegate change only status, notes, completedAt and completedBy, so
/// every such save was refused (after the proof photo itself had saved).
void main() {
  final sl = GetIt.instance;
  late _MockUpdate update;
  const image = 'task_images/c1/sup-1/task_sup-1_1797695181062.jpg';

  TaskEntity task({TaskStatus status = TaskStatus.pending}) => TaskEntity(
    uid: 't1',
    title: 'سموحة',
    description: 'Body',
    priority: TaskPriority.medium,
    status: status,
    assignedTo: 'del-1',
    assignedToName: 'Del',
    companyId: 'c1',
    createdBy: 'sup-1',
    createdByName: 'Sup',
    dueDate: DateTime(2026, 12, 20),
    createdAt: DateTime(2026, 12, 19),
    imagePath: image,
    imagePaths: const [image],
  );

  setUpAll(() => registerFallbackValue(task()));

  setUp(() {
    sl.reset();
    update = _MockUpdate();
    when(() => update(any(), any())).thenAnswer((_) async => const Right(null));
    sl.registerFactory<AdminTasksBloc>(() {
      final b = _MockAdminBloc();
      when(() => b.state).thenReturn(AdminTasksInitial());
      when(() => b.stream).thenAnswer((_) => const Stream.empty());
      when(() => b.close()).thenAnswer((_) async {});
      return b;
    });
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

  Future<void> tapAndSettle(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// The fields the delegate's whole-doc save changes, compared the way
  /// the rules do (request.resource.data.diff(resource.data)).
  Set<String> changedKeys(TaskEntity before, TaskEntity after) {
    final a = TaskModel.fromEntity(before).toFirestore();
    final b = TaskModel.fromEntity(after).toFirestore();
    return {
      for (final k in {...a.keys, ...b.keys})
        if ('${a[k]}' != '${b[k]}') k,
    };
  }

  const delegateKeys = {'status', 'notes', 'completedAt', 'completedBy'};

  testWidgets('«ابدأ» on a task with the sender image keeps the image', (
    tester,
  ) async {
    final t = task();
    await pump(tester, t);
    await tapAndSettle(tester, find.byKey(const Key('taskStartButton')));

    final sent =
        verify(() => update('o1', captureAny())).captured.single as TaskEntity;
    expect(sent.status, TaskStatus.inProgress);
    expect(sent.resolvedImagePaths, [image]);
    expect(sent.editedAt, isNull);
    expect(
      delegateKeys.containsAll(changedKeys(t, sent)),
      isTrue,
      reason: 'changed: ${changedKeys(t, sent)}',
    );
  });

  testWidgets('«تم» on a task with the sender image keeps the image', (
    tester,
  ) async {
    final t = task(status: TaskStatus.inProgress);
    await pump(tester, t);
    await tapAndSettle(tester, find.byKey(const Key('taskCompleteButton')));

    final sent =
        verify(() => update('o1', captureAny())).captured.single as TaskEntity;
    expect(sent.status, TaskStatus.completed);
    expect(sent.resolvedImagePaths, [image]);
    expect(sent.editedAt, isNull);
    expect(
      delegateKeys.containsAll(changedKeys(t, sent)),
      isTrue,
      reason: 'changed: ${changedKeys(t, sent)}',
    );
  });

  // TAS-1108: the finish shows at once; no name goes with it (the rules
  // refuse one from a delegate).
  testWidgets('«تم» shows the finish time and sends no completedBy', (
    tester,
  ) async {
    await pump(tester, task(status: TaskStatus.inProgress));
    expect(find.text('Done'), findsNothing);
    await tapAndSettle(tester, find.byKey(const Key('taskCompleteButton')));

    final sent =
        verify(() => update('o1', captureAny())).captured.single as TaskEntity;
    expect(sent.completedAt, isNotNull);
    expect(sent.completedBy, isNull);
    expect(find.text('Done'), findsOneWidget);
  });
}
