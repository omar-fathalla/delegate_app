import 'package:delegate_app/features/tasks/domain/entities/task_checklist.dart';
import 'package:equatable/equatable.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';

abstract class CreateTaskEvent extends Equatable {
  const CreateTaskEvent();

  @override
  List<Object?> get props => [];
}

class CreateTaskSubmitted extends CreateTaskEvent {
  final String organizationId;
  final String title;
  final String description;
  final TaskPriority priority;
  final DateTime dueDate;
  final String assignedTo; // UID or 'all'
  final String assignedToName;
  final String companyId;
  final String createdBy;
  final String createdByName;
  final String? imageUrl;
  final String? imagePath;
  final List<String> imagePaths;

  /// TAS-368: a proof photo is required before «تم».
  final bool proofRequired;

  /// TAS-1105: steps for a task sent to one delegate (empty otherwise).
  final List<TaskChecklistItem> checklist;
  final bool requireAllChecklistItems;

  /// TAS-1194: the sender works with the company in every chain, so the task
  /// goes to the chain of whoever gets it ([taskChainsFor]).
  final bool acrossChains;

  const CreateTaskSubmitted({
    required this.organizationId,
    required this.title,
    required this.description,
    required this.priority,
    required this.dueDate,
    required this.assignedTo,
    required this.assignedToName,
    required this.companyId,
    required this.createdBy,
    required this.createdByName,
    this.imageUrl,
    this.imagePath,
    this.imagePaths = const [],
    this.proofRequired = false,
    this.checklist = const [],
    this.requireAllChecklistItems = false,
    this.acrossChains = false,
  });

  @override
  List<Object?> get props => [
    organizationId,
    title,
    description,
    priority,
    dueDate,
    assignedTo,
    assignedToName,
    companyId,
    createdBy,
    createdByName,
    imageUrl,
    imagePath,
    imagePaths,
    checklist,
    requireAllChecklistItems,
    acrossChains,
  ];
}

class LoadDelegatesRequested extends CreateTaskEvent {
  final String organizationId;
  final String companyId;

  /// TAS-1194: with an empty [organizationId] (every chain of the company),
  /// the chain whose copy of a delegate comes first.
  final String preferOrganizationId;

  const LoadDelegatesRequested({
    required this.organizationId,
    required this.companyId,
    this.preferOrganizationId = '',
  });

  @override
  List<Object?> get props => [organizationId, companyId, preferOrganizationId];
}
