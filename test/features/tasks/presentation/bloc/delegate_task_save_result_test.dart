import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_completions.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/domain/usecases/get_delegate_tasks.dart';
import 'package:delegate_app/features/tasks/domain/usecases/update_task.dart';
import 'package:delegate_app/features/tasks/domain/usecases/update_task_status.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_bloc.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_event.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_state.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockGet extends Mock implements GetDelegateTasks {}

class _MockStatus extends Mock implements UpdateTaskStatus {}

class _MockUpdate extends Mock implements UpdateTask {}

/// Completions whose save is refused by the rules.
class _DeniedCompletions extends TaskCompletions {
  _DeniedCompletions() : super(FakeFirebaseFirestore());

  @override
  Future<void> save({
    required String organizationId,
    required String taskId,
    required String selfId,
    required TaskStatus status,
    String? notes,
  }) async {
    throw FirebaseException(
      plugin: 'cloud_firestore',
      code: 'permission-denied',
    );
  }
}

/// Completions whose save fails for lack of network; counts the calls.
class _OfflineCompletions extends TaskCompletions {
  _OfflineCompletions() : super(FakeFirebaseFirestore());
  int calls = 0;

  @override
  Future<void> save({
    required String organizationId,
    required String taskId,
    required String selfId,
    required TaskStatus status,
    String? notes,
  }) async {
    calls++;
    throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
  }
}

/// TAS-411: the task details screen has its own DelegateTasksBloc (nothing
/// loaded). It now waits for the bloc's answer before saying «saved»: the
/// bloc must say success or error, never stay silent.
void main() {
  TaskEntity task(String id, {String to = 'all'}) => TaskEntity(
    uid: id,
    title: 't',
    description: 'd',
    priority: TaskPriority.medium,
    status: TaskStatus.inProgress,
    assignedTo: to,
    assignedToName: 'الكل',
    companyId: 'c1',
    createdBy: 'sup',
    createdByName: 'Sup',
    dueDate: DateTime(2026, 12, 1),
    createdAt: DateTime(2026, 11, 28),
  );

  setUpAll(() {
    registerFallbackValue(task('x'));
    registerFallbackValue(TaskStatus.pending);
  });

  DelegateTasksBloc bloc({TaskCompletions? comp, UpdateTask? update}) =>
      DelegateTasksBloc(
        getDelegateTasks: _MockGet(),
        updateTaskStatus: _MockStatus(),
        updateTask: update ?? _MockUpdate(),
        completions: comp ?? TaskCompletions(FakeFirebaseFirestore()),
        selfId: () => 'del-1',
      );

  Future<DelegateTasksState> send(DelegateTasksBloc b, TaskEntity t) async {
    final next = b.stream.first;
    b.add(UpdateTaskRequestedDelegate(organizationId: 'o1', task: t));
    return next.timeout(const Duration(seconds: 2));
  }

  test('shared task saved: success with the new status', () async {
    final b = bloc();
    final s = await send(b, task('t1'));
    expect(s, isA<TaskStatusUpdateSuccess>());
    expect((s as TaskStatusUpdateSuccess).newStatus, TaskStatus.inProgress);
    await b.close();
  });

  test(
    'shared task refused by the rules: an error, not a silent success',
    () async {
      final b = bloc(comp: _DeniedCompletions());
      final s = await send(b, task('t2'));
      expect(s, isA<DelegateTasksError>());
      // TAS-467: a rules refusal is not a network problem: a problem number
      // for support, no «check the internet» delegate message.
      expect((s as DelegateTasksError).message, contains('حصلت مشكلة'));
      expect(s.problem, isNull);
      await b.close();
    },
  );

  test('own task saved: success; refused: error', () async {
    final ok = _MockUpdate();
    when(() => ok(any(), any())).thenAnswer((_) async => const Right(null));
    final b1 = bloc(update: ok);
    expect(
      await send(b1, task('t3', to: 'del-1')),
      isA<TaskStatusUpdateSuccess>(),
    );
    await b1.close();

    final bad = _MockUpdate();
    when(
      () => bad(any(), any()),
    ).thenAnswer((_) async => const Left(ServerFailure('refused')));
    final b2 = bloc(update: bad);
    expect(await send(b2, task('t4', to: 'del-1')), isA<DelegateTasksError>());
    await b2.close();
  });

  // TAS-467 review: after a failed save the list comes back, and a second
  // tap on a shared task still goes to the delegate's own completion doc,
  // never to the shared task doc (TAS-368).
  test(
    'shared task: failed save keeps the list; a retry never writes the shared doc',
    () async {
      final comp = _OfflineCompletions();
      final status = _MockStatus();
      final b = DelegateTasksBloc(
        getDelegateTasks: _MockGet(),
        updateTaskStatus: status,
        updateTask: _MockUpdate(),
        completions: comp,
        selfId: () => 'del-1',
      );
      final shared = task('s1');
      final loaded = DelegateTasksLoaded(tasks: [shared], hasReachedMax: true);
      b.emit(loaded);

      Future<List<DelegateTasksState>> tap(UpdateTaskStatusRequested e) async {
        final states = b.stream.take(2).toList();
        b.add(e);
        return states.timeout(const Duration(seconds: 2));
      }

      final first = await tap(
        UpdateTaskStatusRequested(
          organizationId: 'o1',
          taskId: 's1',
          newStatus: TaskStatus.completed,
          task: shared,
        ),
      );
      expect(first.first, isA<DelegateTasksError>());
      expect((first.first as DelegateTasksError).problem, isNotNull);
      expect(first.last, loaded);

      // Second tap, even without the task in the event: the list is back.
      final second = await tap(
        const UpdateTaskStatusRequested(
          organizationId: 'o1',
          taskId: 's1',
          newStatus: TaskStatus.completed,
        ),
      );
      expect(second.last, loaded);
      expect(comp.calls, 2);
      verifyNever(
        () => status(any(), any(), any(), notes: any(named: 'notes')),
      );
      await b.close();
    },
  );

  test(
    'shared task in the event: own doc even when the state is an error',
    () async {
      final comp = _OfflineCompletions();
      final status = _MockStatus();
      final b = DelegateTasksBloc(
        getDelegateTasks: _MockGet(),
        updateTaskStatus: status,
        updateTask: _MockUpdate(),
        completions: comp,
        selfId: () => 'del-1',
      );
      b.emit(const DelegateTasksError(message: 'x'));
      final next = b.stream.first;
      b.add(
        UpdateTaskStatusRequested(
          organizationId: 'o1',
          taskId: 's2',
          newStatus: TaskStatus.inProgress,
          task: task('s2'),
        ),
      );
      expect(
        await next.timeout(const Duration(seconds: 2)),
        isA<DelegateTasksError>(),
      );
      expect(comp.calls, 1);
      verifyNever(
        () => status(any(), any(), any(), notes: any(named: 'notes')),
      );
      await b.close();
    },
  );

  // TAS-650: the details screen's bloc stays on the last result. Two saves
  // with the same status (start, then a proof) or two failures with the same
  // message used to be equal states, so Bloc dropped the second one and the
  // screen never showed «saved» (or never reverted after the second failure).
  group('TAS-650: every save result is a new state', () {
    Future<List<DelegateTasksState>> twice(
      DelegateTasksBloc b,
      TaskEntity t,
    ) async {
      final got = b.stream.take(2).toList();
      b.add(UpdateTaskRequestedDelegate(organizationId: 'o1', task: t));
      b.add(UpdateTaskRequestedDelegate(organizationId: 'o1', task: t));
      return got.timeout(const Duration(seconds: 2));
    }

    void expectDistinct<T extends DelegateTasksState>(
      List<DelegateTasksState> states,
    ) {
      expect(states, hasLength(2));
      expect(states, everyElement(isA<T>()));
      expect(states.first, isNot(equals(states.last)));
    }

    test('shared task: two successes with the same status', () async {
      final b = bloc();
      final s = await twice(b, task('t1'));
      expectDistinct<TaskStatusUpdateSuccess>(s);
      for (final x in s.cast<TaskStatusUpdateSuccess>()) {
        expect(x.newStatus, TaskStatus.inProgress);
      }
      await b.close();
    });

    test('own task: two successes with the same status', () async {
      final ok = _MockUpdate();
      when(() => ok(any(), any())).thenAnswer((_) async => const Right(null));
      final b = bloc(update: ok);
      expectDistinct<TaskStatusUpdateSuccess>(
        await twice(b, task('t2', to: 'del-1')),
      );
      await b.close();
    });

    test('shared task offline: two failures with the same message', () async {
      final b = bloc(comp: _OfflineCompletions());
      final s = await twice(b, task('t3'));
      expectDistinct<DelegateTasksError>(s);
      final e = s.cast<DelegateTasksError>();
      expect(e.first.message, e.last.message);
      expect(e.first.problem, e.last.problem);
      expect(e.every((x) => x.fromSave), isTrue);
      await b.close();
    });

    test('own task offline: two failures with the same message', () async {
      final bad = _MockUpdate();
      when(
        () => bad(any(), any()),
      ).thenAnswer((_) async => const Left(ServerFailure('offline')));
      final b = bloc(update: bad);
      expectDistinct<DelegateTasksError>(
        await twice(b, task('t4', to: 'del-1')),
      );
      await b.close();
    });

    test('own task status requests: two successes, same status', () async {
      final status = _MockStatus();
      when(
        () => status(any(), any(), any(), notes: any(named: 'notes')),
      ).thenAnswer((_) async => const Right(null));
      final b = DelegateTasksBloc(
        getDelegateTasks: _MockGet(),
        updateTaskStatus: status,
        updateTask: _MockUpdate(),
        completions: TaskCompletions(FakeFirebaseFirestore()),
        selfId: () => 'del-1',
      );
      final got = b.stream.take(2).toList();
      for (var i = 0; i < 2; i++) {
        b.add(
          UpdateTaskStatusRequested(
            organizationId: 'o1',
            taskId: 'own',
            newStatus: TaskStatus.completed,
            task: task('own', to: 'del-1'),
          ),
        );
      }
      expectDistinct<TaskStatusUpdateSuccess>(
        await got.timeout(const Duration(seconds: 2)),
      );
      await b.close();
    });

    test('shared task status requests: two successes, same status', () async {
      final b = bloc();
      final got = b.stream.take(2).toList();
      for (var i = 0; i < 2; i++) {
        b.add(
          UpdateTaskStatusRequested(
            organizationId: 'o1',
            taskId: 's9',
            newStatus: TaskStatus.inProgress,
            task: task('s9'),
          ),
        );
      }
      expectDistinct<TaskStatusUpdateSuccess>(
        await got.timeout(const Duration(seconds: 2)),
      );
      await b.close();
    });
  });
}
