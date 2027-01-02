import 'package:delegate_app/features/tasks/domain/entities/task_checklist.dart';
import 'package:delegate_app/features/tasks/domain/task_image_paths.dart';
import 'package:equatable/equatable.dart';

enum TaskPriority { high, medium, low }

enum TaskStatus { pending, inProgress, completed, cancelled }

class TaskEntity extends Equatable {
  final String uid;
  final String title;
  final String description;
  final TaskPriority priority;
  final TaskStatus status;
  final String assignedTo; // 'all' or delegate UID
  final String assignedToName;
  final String companyId;
  final String createdBy; // Admin UID
  final String createdByName;
  final DateTime dueDate;
  final DateTime createdAt;
  final DateTime? completedAt;
  final String?
  completedBy; // If assigned to 'all', who completed it? (or just for standard tracking)
  final String? notes;

  /// Download URL of the image the sender attached, if any.
  final String? imageUrl;

  /// Storage path of the first attached image (legacy single-image field).
  /// Prefer [resolvedImagePaths] for display.
  final String? imagePath;

  /// Storage paths of all attached images (Phase 3, max [kMaxTaskImages]).
  /// Empty on old documents that only have [imagePath].
  final List<String> imagePaths;

  /// Set when the sender edits the title, description or image.
  final DateTime? editedAt;

  /// TAS-368: the sender asked for a proof photo before «تم». Missing on old
  /// tasks = false. The rules enforce it on shared-task completions.
  final bool proofRequired;

  /// TAS-1105: ordered steps (max [kMaxTaskChecklistItems]). Empty on tasks
  /// without steps, which behave as before.
  final List<TaskChecklistItem> checklist;

  /// TAS-1105: «تم» only once every step is checked (the rules enforce it).
  final bool requireAllChecklistItems;

  /// TAS-1194: the chain the task was read from; empty on a new one. Never
  /// stored: it is the document's place.
  final String organizationId;

  /// TAS-1194: every chain that holds a copy of this task (same id), when
  /// «الكل» reaches delegates of more than one chain. Empty otherwise.
  final List<String> chainIds;

  /// The chains to read or write this task in, [fallback] for an old or new
  /// task that names none.
  List<String> chainsOr(String fallback) =>
      chainIds.isEmpty ? [fallback] : chainIds;

  bool get hasChecklist => checklist.isNotEmpty;

  /// Whether the delegate may mark the task done now.
  bool get checklistAllowsDone => checklistAllowsCompletion(
    items: checklist,
    requireAll: requireAllChecklistItems,
  );

  /// Paths to show or edit, from [imagePaths] or the legacy [imagePath].
  List<String> get resolvedImagePaths =>
      resolveTaskImagePaths(imagePath: imagePath, imagePaths: imagePaths);

  bool get hasImage =>
      resolvedImagePaths.isNotEmpty ||
      (imageUrl != null && imageUrl!.isNotEmpty);
  bool get isEdited => editedAt != null;

  const TaskEntity({
    required this.uid,
    required this.title,
    required this.description,
    required this.priority,
    required this.status,
    required this.assignedTo,
    required this.assignedToName,
    required this.companyId,
    required this.createdBy,
    required this.createdByName,
    required this.dueDate,
    required this.createdAt,
    this.completedAt,
    this.completedBy,
    this.notes,
    this.imageUrl,
    this.imagePath,
    this.imagePaths = const [],
    this.editedAt,
    this.proofRequired = false,
    this.checklist = const [],
    this.requireAllChecklistItems = false,
    this.organizationId = '',
    this.chainIds = const [],
  });

  TaskEntity copyWith({
    String? uid,
    String? title,
    String? description,
    TaskPriority? priority,
    TaskStatus? status,
    String? assignedTo,
    String? assignedToName,
    String? companyId,
    String? createdBy,
    String? createdByName,
    DateTime? dueDate,
    DateTime? createdAt,
    DateTime? completedAt,
    String? completedBy,
    String? notes,
    String? imageUrl,
    String? imagePath,
    List<String>? imagePaths,
    DateTime? editedAt,
    bool? proofRequired,
    List<TaskChecklistItem>? checklist,
    bool? requireAllChecklistItems,
    List<String>? chainIds,
    bool clearImage = false,
    bool clearImageUrl = false,
    bool clearCompletion = false,
  }) {
    return TaskEntity(
      uid: uid ?? this.uid,
      title: title ?? this.title,
      description: description ?? this.description,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      assignedTo: assignedTo ?? this.assignedTo,
      assignedToName: assignedToName ?? this.assignedToName,
      companyId: companyId ?? this.companyId,
      createdBy: createdBy ?? this.createdBy,
      createdByName: createdByName ?? this.createdByName,
      dueDate: dueDate ?? this.dueDate,
      createdAt: createdAt ?? this.createdAt,
      completedAt: clearCompletion ? null : (completedAt ?? this.completedAt),
      completedBy: clearCompletion ? null : (completedBy ?? this.completedBy),
      notes: notes ?? this.notes,
      imageUrl: clearImage || clearImageUrl
          ? null
          : (imageUrl ?? this.imageUrl),
      imagePath: clearImage ? null : (imagePath ?? this.imagePath),
      imagePaths: clearImage ? const [] : (imagePaths ?? this.imagePaths),
      editedAt: editedAt ?? this.editedAt,
      proofRequired: proofRequired ?? this.proofRequired,
      checklist: checklist ?? this.checklist,
      requireAllChecklistItems:
          requireAllChecklistItems ?? this.requireAllChecklistItems,
      organizationId: organizationId,
      chainIds: chainIds ?? this.chainIds,
    );
  }

  @override
  List<Object?> get props => [
    uid,
    title,
    description,
    priority,
    status,
    assignedTo,
    assignedToName,
    companyId,
    createdBy,
    createdByName,
    dueDate,
    createdAt,
    completedAt,
    completedBy,
    notes,
    imageUrl,
    imagePath,
    imagePaths,
    editedAt,
    proofRequired,
    checklist,
    requireAllChecklistItems,
    organizationId,
    chainIds,
  ];
}
