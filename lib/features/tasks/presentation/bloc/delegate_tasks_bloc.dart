import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/messages/delegate_problem.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/security/delegate_identity.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_completions.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:delegate_app/features/tasks/domain/usecases/get_delegate_tasks.dart';
import 'package:delegate_app/features/tasks/domain/usecases/update_task.dart';
import 'package:delegate_app/features/tasks/domain/usecases/update_task_status.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_event.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/delegate_tasks_state.dart';

class DelegateTasksBloc extends Bloc<DelegateTasksEvent, DelegateTasksState> {
  final GetDelegateTasks getDelegateTasks;
  final UpdateTaskStatus updateTaskStatus;
  final UpdateTask updateTask;

  /// TAS-368: the delegate's own progress on shared tasks.
  final TaskCompletions? _completions;
  final String? Function() _selfId;

  /// TAS-650: counts saves, so every save result is a new state (see
  /// [TaskStatusUpdateSuccess.saveId] and [DelegateTasksError.saveId]).
  int _saveSeq = 0;

  DelegateTasksBloc({
    required this.getDelegateTasks,
    required this.updateTaskStatus,
    required this.updateTask,
    TaskCompletions? completions,
    String? Function()? selfId,
  }) : _completions = completions,
       _selfId = selfId ?? DelegateIdentity.current,
       super(DelegateTasksInitial()) {
    // TAS-499: a newer load (refresh, reload after a save, back from the
    // details) cancels an older one still running, so an older list or an
    // older failure never lands over the newer list. Page loads and saves
    // stay concurrent on purpose (TAS-496 / TAS-498 guard them).
    on<LoadDelegateTasksRequested>(_onLoadTasks, transformer: restartable());
    on<LoadMoreDelegateTasksRequested>(_onLoadMoreTasks);
    on<StatusFilterChangedDelegate>(_onStatusFilterChanged);
    on<UpdateTaskStatusRequested>(_onUpdateStatus);
    on<UpdateTaskRequestedDelegate>(_onUpdateTask);
  }

  Future<void> _onLoadTasks(
    LoadDelegateTasksRequested event,
    Emitter<DelegateTasksState> emit,
  ) async {
    emit(DelegateTasksLoading(statusFilter: event.status));
    final result = await getDelegateTasks(
      event.organizationId,
      event.delegateId,
      event.companyId,
      event.delegateRoleName,
      status: event.status,
      limit: 20,
    );
    final shown = await result.fold(
      (_) async => null,
      (tasks) => _withMine(event.organizationId, tasks),
    );
    result.fold(
      (failure) => emit(
        DelegateTasksError(
          message: failure.message,
          statusFilter: event.status,
        ),
      ),
      (tasks) => emit(
        DelegateTasksLoaded(
          tasks: shown ?? tasks,
          lastDoc: tasks.isNotEmpty
              ? tasks.last.uid
              : null, // Store UID as ref or the object itself if supported
          hasReachedMax: tasks.length < 20,
          statusFilter: event.status,
        ),
      ),
    );
  }

  Future<void> _onLoadMoreTasks(
    LoadMoreDelegateTasksRequested event,
    Emitter<DelegateTasksState> emit,
  ) async {
    final currentState = state;
    if (currentState is! DelegateTasksLoaded ||
        currentState.hasReachedMax ||
        currentState.isLoadingMore) {
      return;
    }

    emit(currentState.copyWith(isLoadingMore: true, loadMoreFailed: false));

    // The next page starts after the last task's time, not after its document:
    // the sender may have deleted that one meanwhile (TAS-1180).
    final last =
        currentState.tasks
            .where((t) => t.uid == currentState.lastDoc)
            .firstOrNull ??
        currentState.tasks.lastOrNull;

    final result = await getDelegateTasks(
      event.organizationId,
      event.delegateId,
      event.companyId,
      event.delegateRoleName,
      status: currentState.statusFilter,
      lastDoc: last?.createdAt,
      limit: 20,
    );

    final shownMore = await result.fold(
      (_) async => null,
      (tasks) => _withMine(event.organizationId, tasks),
    );
    // TAS-496: the handlers run concurrently. Build on the list as it is
    // now (a save may have changed a task meanwhile), and drop this page
    // (or its failure) if a refresh or a filter change replaced the list
    // while it loaded. TAS-498: also when the list now ends at another
    // cursor (a refresh, then a newer page load started): this page belongs
    // after the old end. A refresh that ends at the same cursor keeps this
    // page on purpose: it was fetched after that same cursor, so nothing is
    // repeated, and the newer load is then dropped by this same check.
    final now = state;
    if (now is! DelegateTasksLoaded ||
        !now.isLoadingMore ||
        now.lastDoc != currentState.lastDoc ||
        now.statusFilter != currentState.statusFilter) {
      return;
    }
    result.fold(
      // Keep the tasks already shown; the list offers a retry at its end.
      (_) => emit(now.copyWith(isLoadingMore: false, loadMoreFailed: true)),
      (newTasks) => emit(
        now.copyWith(
          tasks: List.of(now.tasks)..addAll(shownMore ?? newTasks),
          lastDoc: newTasks.isNotEmpty ? newTasks.last.uid : now.lastDoc,
          hasReachedMax: newTasks.length < 20,
          isLoadingMore: false,
          loadMoreFailed: false,
        ),
      ),
    );
  }

  Future<void> _onStatusFilterChanged(
    StatusFilterChangedDelegate event,
    Emitter<DelegateTasksState> emit,
  ) async {
    add(
      LoadDelegateTasksRequested(
        organizationId: event.organizationId,
        delegateId: event.delegateId,
        companyId: event.companyId,
        delegateRoleName: event.delegateRoleName,
        status: event.status,
      ),
    );
  }

  Future<void> _onUpdateStatus(
    UpdateTaskStatusRequested event,
    Emitter<DelegateTasksState> emit,
  ) async {
    // TAS-368: a shared task is marked for this delegate only. The event
    // carries the task (TAS-467 review), so this holds whatever the state.
    final current = state;
    final fromList = current is DelegateTasksLoaded
        ? current.tasks.where((t) => t.uid == event.taskId).firstOrNull
        : null;
    final task = event.task ?? fromList;
    if (task != null && TaskCompletions.isShared(task.assignedTo)) {
      final saveFailure = await _saveMine(
        event.organizationId,
        task,
        event.newStatus,
        event.notes,
      );
      if (saveFailure != null) {
        _saveFailed(emit, saveFailure, current);
        return;
      }
      emit(
        TaskStatusUpdateSuccess(newStatus: event.newStatus, saveId: ++_saveSeq),
      );
      return;
    }
    // We don't necessarily want to emit loading here if we want a smooth transition,
    // but for now let's keep it simple.
    final result = await updateTaskStatus(
      event.organizationId,
      event.taskId,
      event.newStatus,
      notes: event.notes,
    );

    result.fold((failure) => _saveFailed(emit, failure, current), (_) {
      // Emit success and potentially reload
      emit(
        TaskStatusUpdateSuccess(newStatus: event.newStatus, saveId: ++_saveSeq),
      );
      // Auto-reload to show the updated status
      if (state is DelegateTasksLoaded || state is TaskStatusUpdateSuccess) {
        // We might need to store the last event params or keep them in the state
        // For now, let's assume the UI will trigger a reload on success if it needs to,
        // or we could have kept the original Loaded state.
      }
    });
  }

  Future<void> _onUpdateTask(
    UpdateTaskRequestedDelegate event,
    Emitter<DelegateTasksState> emit,
  ) async {
    final before = state;
    if (TaskCompletions.isShared(event.task.assignedTo)) {
      // TAS-368: never the shared doc; this delegate's own progress only.
      final saveFailure = await _saveMine(
        event.organizationId,
        event.task,
        event.task.status,
        event.task.notes,
      );
      if (saveFailure != null) {
        _saveFailed(emit, saveFailure, before);
        return;
      }
      if (state is DelegateTasksLoaded) {
        final currentState = state as DelegateTasksLoaded;
        emit(
          currentState.copyWith(
            tasks: currentState.tasks
                .map((t) => t.uid == event.task.uid ? event.task : t)
                .toList(),
          ),
        );
      } else {
        // TAS-411: the details screen has its own bloc (no list loaded);
        // it waits for this before saying the task was saved.
        emit(
          TaskStatusUpdateSuccess(
            newStatus: event.task.status,
            saveId: ++_saveSeq,
          ),
        );
      }
      return;
    }
    final result = await updateTask(event.organizationId, event.task);

    result.fold((failure) => _saveFailed(emit, failure, before), (_) {
      if (state is DelegateTasksLoaded) {
        final currentState = state as DelegateTasksLoaded;
        final updatedTasks = currentState.tasks.map((t) {
          return t.uid == event.task.uid ? event.task : t;
        }).toList();
        emit(currentState.copyWith(tasks: updatedTasks));
      } else {
        emit(
          TaskStatusUpdateSuccess(
            newStatus: event.task.status,
            saveId: ++_saveSeq,
          ),
        );
      }
    });
  }

  /// A failed save: the error (the screen shows its message and keeps the
  /// list), then the list, so the counter, paging and the shared-task check
  /// keep working (TAS-467 review). TAS-496: the list as it is now, not the
  /// one from before the save started:
  /// - now a list: that list (a page may have loaded meanwhile);
  /// - now loading (a refresh): nothing, the load brings its own state;
  /// - now a success or another failed save: the list from before (it can be
  ///   stale for a moment: the screen reloads the list on every success,
  ///   so keep that reload, TAS-498);
  /// - anything else (a failed load): left as it is.
  void _saveFailed(
    Emitter<DelegateTasksState> emit,
    Failure failure,
    DelegateTasksState before,
  ) {
    final now = state;
    emit(
      DelegateTasksError(
        message: failure.message,
        problem: failure is DelegateProblemFailure ? failure : null,
        fromSave: true,
        saveId: ++_saveSeq,
        statusFilter: now.statusFilter ?? before.statusFilter,
      ),
    );
    if (now is DelegateTasksLoaded) {
      emit(now);
    } else if (before is DelegateTasksLoaded &&
        (now is TaskStatusUpdateSuccess ||
            (now is DelegateTasksError && now.fromSave))) {
      emit(before);
    }
  }

  TaskCompletions get _comp =>
      _completions ?? TaskCompletions(FirebaseFirestore.instance);

  /// Shared tasks shown with this delegate's own progress (TAS-368).
  Future<List<TaskEntity>> _withMine(String org, List<TaskEntity> tasks) async {
    final self = _selfId();
    if (self == null ||
        !tasks.any((t) => TaskCompletions.isShared(t.assignedTo))) {
      return tasks;
    }
    return _comp.overlayMine(organizationId: org, selfId: self, tasks: tasks);
  }

  /// Saves the delegate's progress on a shared task to its own completion
  /// doc. Returns an error message, or null on success.
  /// TAS-368 shared task, this delegate's own progress. TAS-467: returns a
  /// Failure (network → the delegate message, other codes → a number).
  Future<Failure?> _saveMine(
    String org,
    TaskEntity task,
    TaskStatus status,
    String? notes,
  ) async {
    final self = _selfId();
    if (self == null) return const ServerFailure('سجّل دخول تاني وجرّب.');
    try {
      await _comp.save(
        organizationId: org,
        taskId: task.uid,
        selfId: self,
        status: status,
        notes: notes,
      );
      return null;
    } on FirebaseException catch (e, st) {
      if (e.code == 'permission-denied' && task.proofRequired) {
        return const ServerFailure(
          'محتاج صورة: المهمة دي لازم صورة تثبت إنك عملتها.',
        );
      }
      return taskWriteFailure(e, st, 'saveSharedTask');
    } catch (e, st) {
      return taskWriteFailure(e, st, 'saveSharedTask');
    }
  }
}
