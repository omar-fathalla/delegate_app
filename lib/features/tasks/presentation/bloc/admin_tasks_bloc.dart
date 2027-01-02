import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:delegate_app/features/tasks/domain/task_chains.dart';
import 'package:delegate_app/features/tasks/domain/usecases/delete_task.dart';
import 'package:delegate_app/features/tasks/domain/usecases/get_admin_tasks.dart';
import 'package:delegate_app/features/tasks/domain/usecases/update_task.dart';
import 'package:delegate_app/features/tasks/domain/usecases/update_task_status.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_event.dart';
import 'package:delegate_app/features/tasks/presentation/bloc/admin_tasks_state.dart';

class AdminTasksBloc extends Bloc<AdminTasksEvent, AdminTasksState> {
  final GetAdminTasks getAdminTasks;
  final UpdateTaskStatus updateTaskStatus;
  final UpdateTask updateTask;
  final DeleteTask deleteTask;

  AdminTasksBloc({
    required this.getAdminTasks,
    required this.updateTaskStatus,
    required this.updateTask,
    required this.deleteTask,
  }) : super(AdminTasksInitial()) {
    on<LoadAdminTasksRequested>(_onLoadTasks);
    on<LoadMoreAdminTasksRequested>(_onLoadMoreTasks);
    on<StatusFilterChanged>(_onStatusFilterChanged);
    on<AdminTaskStatusUpdateRequested>(_onUpdateStatus);
    on<UpdateTaskRequested>(_onUpdateTask);
    on<DeleteTaskRequested>(_onDeleteTask);
  }

  static const int _pageSize = 20;

  /// Only the newest load is shown: an answer for the previous filter, or a
  /// next page of it, must not replace the new list.
  int _load = 0;

  Future<void> _onLoadTasks(
    LoadAdminTasksRequested event,
    Emitter<AdminTasksState> emit,
  ) async {
    final load = ++_load;
    emit(AdminTasksLoading(statusFilter: event.status));
    final result = await getAdminTasks(
      event.organizationId,
      event.companyId,
      status: event.status,
      limit: _pageSize,
      adminId: event.adminId,
      adminRoleName: event.adminRoleName,
    );
    if (load != _load) return;
    result.fold(
      (failure) => emit(
        AdminTasksError(message: failure.message, statusFilter: event.status),
      ),
      (tasks) => emit(
        AdminTasksLoaded(
          tasks: onePerTask(tasks),
          statusFilter: event.status,
          lastDoc: tasks.isNotEmpty ? tasks.last.createdAt : null,
          hasReachedMax: tasks.length < _pageSize,
        ),
      ),
    );
  }

  Future<void> _onLoadMoreTasks(
    LoadMoreAdminTasksRequested event,
    Emitter<AdminTasksState> emit,
  ) async {
    final currentState = state;
    if (currentState is! AdminTasksLoaded ||
        currentState.hasReachedMax ||
        currentState.isLoadingMore) {
      return;
    }

    final load = _load;
    emit(currentState.copyWith(isLoadingMore: true, loadMoreFailed: false));

    final result = await getAdminTasks(
      event.organizationId,
      event.companyId,
      status: currentState.statusFilter,
      limit: _pageSize,
      lastDoc: currentState.lastDoc,
      adminId: event.adminId,
      adminRoleName: event.adminRoleName,
    );
    if (load != _load) return;

    // TAS-1180: build on the list as it is now. A delete, an edit or a status
    // change may have finished while this page loaded.
    final now = state;
    if (now is! AdminTasksLoaded) return;
    result.fold(
      // Keep the tasks already shown; the list offers a retry at its end.
      (_) => emit(now.copyWith(isLoadingMore: false, loadMoreFailed: true)),
      (newTasks) => emit(
        now.copyWith(
          tasks: onePerTask([...now.tasks, ...newTasks]),
          lastDoc: newTasks.isNotEmpty
              ? newTasks.last.createdAt
              : currentState.lastDoc,
          hasReachedMax: newTasks.length < _pageSize,
          isLoadingMore: false,
          loadMoreFailed: false,
        ),
      ),
    );
  }

  Future<void> _onStatusFilterChanged(
    StatusFilterChanged event,
    Emitter<AdminTasksState> emit,
  ) async {
    add(
      LoadAdminTasksRequested(
        organizationId: event.organizationId,
        companyId: event.companyId,
        status: event.status,
        adminId: event.adminId,
        adminRoleName: event.adminRoleName,
      ),
    );
  }

  Future<void> _onUpdateStatus(
    AdminTaskStatusUpdateRequested event,
    Emitter<AdminTasksState> emit,
  ) async {
    final result = await updateTaskStatus(
      event.organizationId,
      event.taskId,
      event.newStatus,
      notes: event.notes,
    );

    result.fold(
      (failure) => emit(
        AdminTasksError(
          message: failure.message,
          statusFilter: (state is AdminTasksLoaded)
              ? (state as AdminTasksLoaded).statusFilter
              : (state is AdminTasksLoading)
              ? (state as AdminTasksLoading).statusFilter
              : null,
        ),
      ),
      (_) {
        if (state is AdminTasksLoaded) {
          final currentState = state as AdminTasksLoaded;
          // Update local state for immediate feedback
          final updatedTasks = currentState.tasks.map((task) {
            if (task.uid == event.taskId) {
              return task.copyWith(status: event.newStatus);
            }
            return task;
          }).toList();

          emit(currentState.copyWith(tasks: updatedTasks));
        }
      },
    );
  }

  Future<void> _onUpdateTask(
    UpdateTaskRequested event,
    Emitter<AdminTasksState> emit,
  ) async {
    final result = await updateTask(event.organizationId, event.task);

    result.fold(
      (failure) => emit(
        AdminTasksError(
          message: failure.message,
          statusFilter: (state is AdminTasksLoaded)
              ? (state as AdminTasksLoaded).statusFilter
              : (state is AdminTasksLoading)
              ? (state as AdminTasksLoading).statusFilter
              : null,
        ),
      ),
      (_) {
        if (state is AdminTasksLoaded) {
          final currentState = state as AdminTasksLoaded;
          final updatedTasks = currentState.tasks.map((t) {
            return t.uid == event.task.uid ? event.task : t;
          }).toList();
          emit(currentState.copyWith(tasks: updatedTasks));
        }
      },
    );
  }

  Future<void> _onDeleteTask(
    DeleteTaskRequested event,
    Emitter<AdminTasksState> emit,
  ) async {
    final result = await deleteTask(event.organizationId, event.taskId);
    result.fold(
      (failure) => emit(
        AdminTasksError(
          message: failure.message,
          statusFilter: (state is AdminTasksLoaded)
              ? (state as AdminTasksLoaded).statusFilter
              : (state is AdminTasksLoading)
              ? (state as AdminTasksLoading).statusFilter
              : null,
        ),
      ),
      (_) {
        if (state is AdminTasksLoaded) {
          final currentState = state as AdminTasksLoaded;
          final updatedTasks = currentState.tasks
              .where((t) => t.uid != event.taskId)
              .toList();
          emit(currentState.copyWith(tasks: updatedTasks));
        }
      },
    );
  }
}
