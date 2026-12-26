import 'package:dartz/dartz.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_completions.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_remote_data_source.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_checklist.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/domain/usecases/get_delegate_tasks.dart';
import 'package:delegate_app/features/tasks/domain/usecases/update_task.dart';
import 'package:delegate_app/features/tasks/domain/usecases/update_task_status.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_state.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/pages/task_details_screen.dart';
import 'package:delegate_app/features/tasks/presentation/widgets/task_checklist_widgets.dart';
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

/// TAS-1105: the delegate ticks steps on the task details screen, and «تم»
/// waits for every step when the sender asked for it.
void main() {
  final sl = GetIt.instance;
  late _MockUpdate update;
  late _MockProofs proofs;

  TaskEntity task({
    List<bool> done = const [true, false, false],
    bool requireAll = true,
    TaskStatus status = TaskStatus.inProgress,
  }) => TaskEntity(
    uid: 't1',
    title: 'Visit',
    description: 'Body',
    priority: TaskPriority.medium,
    status: status,
    assignedTo: 'del-1',
    assignedToName: 'Del',
    companyId: 'c1',
    createdBy: 'sup-1',
    createdByName: 'Sup',
    dueDate: DateTime(2030, 1, 1),
    createdAt: DateTime(2026, 12, 19),
    requireAllChecklistItems: requireAll,
    checklist: [
      for (var i = 0; i < done.length; i++)
        TaskChecklistItem(
          id: 's$i',
          title: 'Step $i',
          completedAt: done[i] ? DateTime(2026, 12, 21, 10, 12) : null,
          completedBy: done[i] ? 'del-1' : null,
        ),
    ],
  );

  setUpAll(() => registerFallbackValue(task()));

  setUp(() {
    sl.reset();
    update = _MockUpdate();
    proofs = _MockProofs();
    when(() => update(any(), any())).thenAnswer((_) async => const Right(null));
    when(
      () => proofs.getTaskProof(any(), any(), any()),
    ).thenAnswer((_) async => null);
    when(
      () => proofs.listTaskProofs(any(), any()),
    ).thenAnswer((_) async => const []);
    when(
      () => proofs.setChecklistItemDone(
        organizationId: any(named: 'organizationId'),
        taskId: any(named: 'taskId'),
        itemId: any(named: 'itemId'),
        done: any(named: 'done'),
        by: any(named: 'by'),
      ),
    ).thenAnswer((_) async {});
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

  Future<void> pump(
    WidgetTester tester,
    TaskEntity t, {
    bool isAdmin = false,
    String user = 'del-1',
  }) async {
    tester.view.physicalSize = const Size(1080, 5000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: TaskDetailsScreen(
          task: t,
          isAdmin: isAdmin,
          organizationId: 'o1',
          authUidOverride: user,
          currentUserId: user,
          currentUserRole: isAdmin ? 'supervisor' : 'delegate',
          currentUserCompanyId: 'c1',
          proofSource: proofs,
        ),
      ),
    );
    await tester.pump();
  }

  ButtonStyleButton doneButton(WidgetTester tester) => tester
      .widget<ButtonStyleButton>(find.byKey(const Key('taskCompleteButton')));

  testWidgets('shows 1/3, blocks «تم» with the steps-left line', (
    tester,
  ) async {
    await pump(tester, task());
    expect(find.byType(TaskChecklistCard), findsOneWidget);
    expect(find.text('1/3'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('task_checklist_blocked_hint')),
      findsOneWidget,
    );
    expect(find.textContaining('2 steps left'), findsOneWidget);
    expect(doneButton(tester).onPressed, isNull);
  });

  testWidgets('ticking a step saves only that step, by the delegate', (
    tester,
  ) async {
    await pump(tester, task());
    final box = find.byKey(const ValueKey('task_checklist_item_s1'));
    await tester.ensureVisible(box);
    await tester.tap(box);
    await tester.pumpAndSettle();
    verify(
      () => proofs.setChecklistItemDone(
        organizationId: 'o1',
        taskId: 't1',
        itemId: 's1',
        done: true,
        by: 'del-1',
      ),
    ).called(1);
    expect(find.text('2/3'), findsOneWidget);
    verifyNever(() => update(any(), any()));
  });

  testWidgets('a refused tick is put back with a message', (tester) async {
    when(
      () => proofs.setChecklistItemDone(
        organizationId: any(named: 'organizationId'),
        taskId: any(named: 'taskId'),
        itemId: any(named: 'itemId'),
        done: any(named: 'done'),
        by: any(named: 'by'),
      ),
    ).thenThrow(Exception('permission-denied'));
    await pump(tester, task());
    final box = find.byKey(const ValueKey('task_checklist_item_s1'));
    await tester.ensureVisible(box);
    await tester.tap(box);
    await tester.pumpAndSettle();
    expect(find.text('1/3'), findsOneWidget);
    expect(find.text('The step was not saved. Try again'), findsOneWidget);
  });

  testWidgets('every step done: «تم» saves the task', (tester) async {
    await pump(tester, task(done: const [true, true, true]));
    expect(
      find.byKey(const ValueKey('task_checklist_blocked_hint')),
      findsNothing,
    );
    final b = find.byKey(const Key('taskCompleteButton'));
    await tester.ensureVisible(b);
    await tester.tap(b);
    await tester.pumpAndSettle();
    final sent =
        verify(() => update('o1', captureAny())).captured.single as TaskEntity;
    expect(sent.status, TaskStatus.completed);
  });

  testWidgets('not required: «تم» works with steps left', (tester) async {
    await pump(tester, task(requireAll: false));
    expect(
      find.byKey(const ValueKey('task_checklist_blocked_hint')),
      findsNothing,
    );
    expect(doneButton(tester).onPressed, isNotNull);
  });

  testWidgets('the sender reads the steps but cannot tick them', (
    tester,
  ) async {
    await pump(tester, task(), isAdmin: true, user: 'sup-1');
    expect(find.byType(TaskChecklistCard), findsOneWidget);
    final tile = tester.widget<CheckboxListTile>(
      find.byKey(const ValueKey('task_checklist_item_s1')),
    );
    expect(tile.onChanged, isNull);
  });

  testWidgets('a task without steps shows no checklist card', (tester) async {
    await pump(tester, task(done: const []));
    expect(find.byType(TaskChecklistCard), findsNothing);
    expect(doneButton(tester).onPressed, isNotNull);
  });
}
