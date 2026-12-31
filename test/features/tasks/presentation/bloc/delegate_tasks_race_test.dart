import 'dart:async';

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

/// Completions whose save waits for [gate], then fails for lack of network.
class _GatedOfflineCompletions extends TaskCompletions {
  _GatedOfflineCompletions(this.gate) : super(FakeFirebaseFirestore());
  final Completer<void> gate;

  @override
  Future<void> save({
    required String organizationId,
    required String taskId,
    required String selfId,
    required TaskStatus status,
    String? notes,
  }) async {
    await gate.future;
    throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
  }
}

/// TAS-496: the tasks bloc handlers run concurrently. A failed save must
/// not put back an old list, and a page that loaded meanwhile must keep a
/// task saved meanwhile.
void main() {
  TaskEntity task(String id, {String to = 'del-1'}) => TaskEntity(
    uid: id,
    title: 't$id',
    description: 'd',
    priority: TaskPriority.medium,
    status: TaskStatus.pending,
    assignedTo: to,
    assignedToName: 'x',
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

  final page1 = List.generate(20, (i) => task('p1-$i'));
  final page2 = [task('p2-0'), task('p2-1')];
  const more = LoadMoreDelegateTasksRequested(
    organizationId: 'o1',
    delegateId: 'del-1',
    companyId: 'c1',
    delegateRoleName: 'delegate',
  );

  void stubPage(
    _MockGet get,
    Future<Either<Failure, List<TaskEntity>>> Function() answer,
  ) {
    when(
      () => get(
        any(),
        any(),
        any(),
        any(),
        status: any(named: 'status'),
        limit: any(named: 'limit'),
        lastDoc: any(named: 'lastDoc'),
      ),
    ).thenAnswer((_) => answer());
  }

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  test(
    'save fails while a page loads: the last state has both pages',
    () async {
      final gate = Completer<void>();
      final pageGate = Completer<Either<Failure, List<TaskEntity>>>();
      final get = _MockGet();
      stubPage(get, () => pageGate.future);
      final shared = task('s1', to: 'all');
      final b = DelegateTasksBloc(
        getDelegateTasks: get,
        updateTaskStatus: _MockStatus(),
        updateTask: _MockUpdate(),
        completions: _GatedOfflineCompletions(gate),
        selfId: () => 'del-1',
      );
      b.emit(DelegateTasksLoaded(tasks: [shared, ...page1], lastDoc: 'p1-19'));
      final states = <DelegateTasksState>[];
      final sub = b.stream.listen(states.add);

      b.add(
        UpdateTaskStatusRequested(
          organizationId: 'o1',
          taskId: 's1',
          newStatus: TaskStatus.completed,
          task: shared,
        ),
      );
      b.add(more);
      await settle();
      pageGate.complete(Right(page2)); // the page lands first
      await settle();
      gate.complete(); // then the save fails
      await settle();

      expect(states.whereType<DelegateTasksError>().single.fromSave, isTrue);
      final last = states.last as DelegateTasksLoaded;
      expect(last.tasks.length, 23);
      expect(last.lastDoc, 'p2-1');
      expect(last.isLoadingMore, isFalse);
      await sub.cancel();
      await b.close();
    },
  );

  test('a page loads while a save succeeds: the saved task is kept', () async {
    final pageGate = Completer<Either<Failure, List<TaskEntity>>>();
    final get = _MockGet();
    stubPage(get, () => pageGate.future);
    final update = _MockUpdate();
    when(() => update(any(), any())).thenAnswer((_) async => const Right(null));
    final b = DelegateTasksBloc(
      getDelegateTasks: get,
      updateTaskStatus: _MockStatus(),
      updateTask: update,
      completions: TaskCompletions(FakeFirebaseFirestore()),
      selfId: () => 'del-1',
    );
    b.emit(DelegateTasksLoaded(tasks: page1, lastDoc: 'p1-19'));
    b.add(more);
    await settle();
    b.add(
      UpdateTaskRequestedDelegate(
        organizationId: 'o1',
        task: page1.first.copyWith(title: 'saved'),
      ),
    );
    await settle();
    pageGate.complete(Right(page2));
    await settle();

    final last = b.state as DelegateTasksLoaded;
    expect(last.tasks.first.title, 'saved');
    expect(last.tasks.length, 22);
    await b.close();
  });

  test(
    'a refresh replaced the list while a page loaded: the page is dropped',
    () async {
      final pageGate = Completer<Either<Failure, List<TaskEntity>>>();
      final get = _MockGet();
      stubPage(get, () => pageGate.future);
      final b = DelegateTasksBloc(
        getDelegateTasks: get,
        updateTaskStatus: _MockStatus(),
        updateTask: _MockUpdate(),
        selfId: () => 'del-1',
      );
      b.emit(DelegateTasksLoaded(tasks: page1, lastDoc: 'p1-19'));
      b.add(more);
      await settle();
      final fresh = DelegateTasksLoaded(
        tasks: [task('new')],
        hasReachedMax: true,
      );
      b.emit(fresh); // what a refresh ends with
      pageGate.complete(Right(page2));
      await settle();
      expect(b.state, fresh);
      await b.close();
    },
  );

  test(
    'a page fails to load: the tasks stay, with a retry (TAS-1180)',
    () async {
      final get = _MockGet();
      stubPage(
        get,
        () async => const Left(ServerFailure('حصلت مشكلة. الرقم ABC234')),
      );
      final b = DelegateTasksBloc(
        getDelegateTasks: get,
        updateTaskStatus: _MockStatus(),
        updateTask: _MockUpdate(),
        selfId: () => 'del-1',
      );
      b.emit(DelegateTasksLoaded(tasks: page1, lastDoc: 'p1-19'));
      b.add(more);
      await settle();
      final s = b.state as DelegateTasksLoaded;
      expect(s.tasks, page1);
      expect(s.loadMoreFailed, isTrue);
      expect(s.isLoadingMore, isFalse);

      stubPage(get, () async => const Right([]));
      b.add(more);
      await settle();
      final again = b.state as DelegateTasksLoaded;
      expect(again.loadMoreFailed, isFalse);
      expect(again.hasReachedMax, isTrue);
      await b.close();
    },
  );

  test('a save error with no problem number: error, then the list', () async {
    final b = DelegateTasksBloc(
      getDelegateTasks: _MockGet(),
      updateTaskStatus: _MockStatus(),
      updateTask: _MockUpdate(),
      completions: TaskCompletions(FakeFirebaseFirestore()),
      selfId: () => null, // «سجّل دخول تاني»
    );
    final shared = task('s1', to: 'all');
    final loaded = DelegateTasksLoaded(tasks: [shared], hasReachedMax: true);
    b.emit(loaded);
    final states = b.stream.take(2).toList();
    b.add(
      UpdateTaskStatusRequested(
        organizationId: 'o1',
        taskId: 's1',
        newStatus: TaskStatus.completed,
        task: shared,
      ),
    );
    final got = await states.timeout(const Duration(seconds: 2));
    final err = got.first as DelegateTasksError;
    expect(err.fromSave, isTrue);
    expect(err.problem, isNull);
    expect(got.last, loaded);
    await b.close();
  });

  test(
    'a save fails during a refresh: no old list over the loading state',
    () async {
      final gate = Completer<void>();
      final shared = task('s1', to: 'all');
      final b = DelegateTasksBloc(
        getDelegateTasks: _MockGet(),
        updateTaskStatus: _MockStatus(),
        updateTask: _MockUpdate(),
        completions: _GatedOfflineCompletions(gate),
        selfId: () => 'del-1',
      );
      b.emit(DelegateTasksLoaded(tasks: [shared], hasReachedMax: true));
      final states = <DelegateTasksState>[];
      final sub = b.stream.listen(states.add);
      b.add(
        UpdateTaskStatusRequested(
          organizationId: 'o1',
          taskId: 's1',
          newStatus: TaskStatus.completed,
          task: shared,
        ),
      );
      await settle();
      b.emit(const DelegateTasksLoading()); // a refresh started meanwhile
      gate.complete();
      await settle();
      expect(states.last, isA<DelegateTasksError>());
      expect(states.whereType<DelegateTasksLoaded>(), isEmpty);
      await sub.cancel();
      await b.close();
    },
  );

  // TAS-498: a refresh, then a newer page load (B) while the older one (A)
  // is still running. A belongs after the old end of the list.
  group('older page load after a refresh and a newer page load', () {
    late List<Completer<Either<Failure, List<TaskEntity>>>> gates;
    late _MockGet get;
    late DelegateTasksBloc b;
    final fresh = List.generate(20, (i) => task('n-$i'));
    final freshPage2 = [task('n2-0'), task('n2-1')];

    setUp(() {
      gates = [Completer(), Completer()];
      var call = 0;
      get = _MockGet();
      stubPage(get, () => gates[call++].future);
      b = DelegateTasksBloc(
        getDelegateTasks: get,
        updateTaskStatus: _MockStatus(),
        updateTask: _MockUpdate(),
        selfId: () => 'del-1',
      );
    });

    tearDown(() => b.close());

    Future<void> startBoth(
      List<TaskEntity> afterRefresh,
      String lastDoc,
    ) async {
      b.emit(DelegateTasksLoaded(tasks: page1, lastDoc: 'p1-19'));
      b.add(more); // A
      await settle();
      b.emit(DelegateTasksLoaded(tasks: afterRefresh, lastDoc: lastDoc));
      b.add(more); // B
      await settle();
    }

    test('A lands: dropped; B lands: added', () async {
      await startBoth(fresh, 'n-19');
      gates[0].complete(Right(page2));
      await settle();
      gates[1].complete(Right(freshPage2));
      await settle();
      final last = b.state as DelegateTasksLoaded;
      expect(last.tasks.map((t) => t.uid), [
        ...fresh.map((t) => t.uid),
        'n2-0',
        'n2-1',
      ]);
      expect(last.lastDoc, 'n2-1');
      expect(last.isLoadingMore, isFalse);
    });

    test('A fails: no error over the new list; B is added', () async {
      await startBoth(fresh, 'n-19');
      final states = <DelegateTasksState>[];
      final sub = b.stream.listen(states.add);
      gates[0].complete(const Left(ServerFailure('x')));
      await settle();
      gates[1].complete(Right(freshPage2));
      await settle();
      expect(states.whereType<DelegateTasksError>(), isEmpty);
      expect((b.state as DelegateTasksLoaded).tasks.length, 22);
      await sub.cancel();
    });

    test(
      'refresh ends at the same cursor: A is kept, nothing repeated',
      () async {
        await startBoth(page1, 'p1-19');
        gates[0].complete(Right(page2));
        await settle();
        gates[1].complete(Right(page2)); // B fetched after the same cursor
        await settle();
        final last = b.state as DelegateTasksLoaded;
        final ids = last.tasks.map((t) => t.uid).toList();
        expect(ids.length, 22);
        expect(ids.toSet().length, ids.length);
        expect(last.lastDoc, 'p2-1');
        expect(last.isLoadingMore, isFalse);
      },
    );
  });

  // TAS-499: a newer load cancels an older one still running.
  group('two list loads', () {
    const load = LoadDelegateTasksRequested(
      organizationId: 'o1',
      delegateId: 'del-1',
      companyId: 'c1',
      delegateRoleName: 'delegate',
    );
    late List<Completer<Either<Failure, List<TaskEntity>>>> gates;
    late DelegateTasksBloc b;
    final older = [task('old')];
    final newer = [task('new')];

    setUp(() {
      gates = [Completer(), Completer(), Completer()];
      var call = 0;
      final get = _MockGet();
      stubPage(get, () => gates[call++].future);
      b = DelegateTasksBloc(
        getDelegateTasks: get,
        updateTaskStatus: _MockStatus(),
        updateTask: _MockUpdate(),
        selfId: () => 'del-1',
      );
    });

    tearDown(() => b.close());

    test('the older one lands last: the newer list stays', () async {
      b.add(load);
      await settle();
      b.add(load);
      await settle();
      gates[1].complete(Right(newer));
      await settle();
      gates[0].complete(Right(older));
      await settle();
      expect((b.state as DelegateTasksLoaded).tasks.single.uid, 'new');
    });

    test(
      'the older one fails after the newer one: no error, list stays',
      () async {
        final states = <DelegateTasksState>[];
        final sub = b.stream.listen(states.add);
        b.add(load);
        await settle();
        b.add(load);
        await settle();
        gates[1].complete(Right(newer));
        await settle();
        gates[0].complete(const Left(ServerFailure('x')));
        await settle();
        expect(states.whereType<DelegateTasksError>(), isEmpty);
        expect((b.state as DelegateTasksLoaded).tasks.single.uid, 'new');
        await sub.cancel();
      },
    );

    test(
      'a page load then a list load: the page is dropped (TAS-498 kept)',
      () async {
        b.emit(DelegateTasksLoaded(tasks: page1, lastDoc: 'p1-19'));
        b.add(more); // uses gates[0]
        await settle();
        b.add(load); // uses gates[1]
        await settle();
        gates[1].complete(Right(newer));
        await settle();
        gates[0].complete(Right(page2));
        await settle();
        final last = b.state as DelegateTasksLoaded;
        expect(last.tasks.single.uid, 'new');
      },
    );
  });
}
