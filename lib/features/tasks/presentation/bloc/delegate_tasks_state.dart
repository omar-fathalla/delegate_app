import 'package:delegate_app/core/messages/delegate_problem.dart';
import 'package:equatable/equatable.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';

abstract class DelegateTasksState extends Equatable {
  final TaskStatus? statusFilter;
  const DelegateTasksState({this.statusFilter});

  @override
  List<Object?> get props => [statusFilter];
}

class DelegateTasksInitial extends DelegateTasksState {
  const DelegateTasksInitial() : super();
}

class DelegateTasksLoading extends DelegateTasksState {
  const DelegateTasksLoading({super.statusFilter});
}

class DelegateTasksLoaded extends DelegateTasksState {
  final List<TaskEntity> tasks;
  final Object? lastDoc;
  final bool hasReachedMax;
  final bool isLoadingMore;

  /// The last page did not load: the list shows a retry instead of loading
  /// again by itself.
  final bool loadMoreFailed;

  const DelegateTasksLoaded({
    required this.tasks,
    this.lastDoc,
    this.hasReachedMax = false,
    this.isLoadingMore = false,
    this.loadMoreFailed = false,
    super.statusFilter,
  });

  DelegateTasksLoaded copyWith({
    List<TaskEntity>? tasks,
    Object? lastDoc,
    bool? hasReachedMax,
    bool? isLoadingMore,
    bool? loadMoreFailed,
    TaskStatus? statusFilter,
  }) {
    return DelegateTasksLoaded(
      tasks: tasks ?? this.tasks,
      lastDoc: lastDoc ?? this.lastDoc,
      hasReachedMax: hasReachedMax ?? this.hasReachedMax,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
      statusFilter: statusFilter ?? this.statusFilter,
    );
  }

  @override
  List<Object?> get props => [
    tasks,
    lastDoc,
    hasReachedMax,
    isLoadingMore,
    loadMoreFailed,
    statusFilter,
  ];
}

class DelegateTasksError extends DelegateTasksState {
  final String message;

  /// TAS-467: the delegate's message (6.3) when there is one.
  final DelegateProblemFailure? problem;

  /// TAS-496: a failed save (the list stays; the screen shows a message).
  /// A failed load keeps replacing the list with the error and its retry.
  final bool fromSave;

  /// TAS-650: which save failed (the bloc counts saves). Two failed saves
  /// with the same message are still two states, so the second one reaches
  /// the listener and the screen reverts again. 0 for a failed load.
  final int saveId;

  const DelegateTasksError({
    required this.message,
    this.problem,
    this.fromSave = false,
    this.saveId = 0,
    super.statusFilter,
  });

  @override
  List<Object?> get props => [message, problem, fromSave, saveId, statusFilter];
}

class TaskStatusUpdateSuccess extends DelegateTasksState {
  final TaskStatus? newStatus;

  /// TAS-650: which save succeeded (the bloc counts saves). Without it a
  /// second save with the same status (start then proof) equals the state
  /// before, Bloc drops it, and the screen never says the task was saved.
  final int saveId;

  const TaskStatusUpdateSuccess({
    this.newStatus,
    this.saveId = 0,
    super.statusFilter,
  });

  @override
  List<Object?> get props => [newStatus, saveId, statusFilter];
}
