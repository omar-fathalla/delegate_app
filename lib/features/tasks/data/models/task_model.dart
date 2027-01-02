import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_checklist.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/domain/task_image_paths.dart';

class TaskModel extends TaskEntity {
  const TaskModel({
    required super.uid,
    required super.title,
    required super.description,
    required super.priority,
    required super.status,
    required super.assignedTo,
    required super.assignedToName,
    required super.companyId,
    required super.createdBy,
    required super.createdByName,
    required super.dueDate,
    required super.createdAt,
    super.completedAt,
    super.completedBy,
    super.notes,
    super.imageUrl,
    super.imagePath,
    super.imagePaths,
    super.editedAt,
    super.proofRequired,
    super.checklist,
    super.requireAllChecklistItems,
    super.organizationId,
    super.chainIds,
  });

  factory TaskModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return TaskModel(
      uid: doc.id,
      title: data['title'] ?? '',
      description: data['description'] ?? '',
      priority: _priorityFromString(data['priority']),
      status: _statusFromString(data['status']),
      assignedTo: data['assignedTo'] ?? '',
      assignedToName: data['assignedToName'] ?? '',
      companyId: data['companyId'] ?? '',
      createdBy: data['createdBy'] ?? '',
      createdByName: data['createdByName'] ?? '',
      dueDate: (data['dueDate'] as Timestamp).toDate(),
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      completedAt: data['completedAt'] != null
          ? (data['completedAt'] as Timestamp).toDate()
          : null,
      completedBy: data['completedBy'],
      notes: data['notes'],
      imageUrl: data['imageUrl'] as String?,
      imagePath: data['imagePath'] as String?,
      imagePaths: _pathsFromFirestore(data['imagePaths']),
      editedAt: data['editedAt'] is Timestamp
          ? (data['editedAt'] as Timestamp).toDate()
          : null,
      proofRequired: data['proofRequired'] == true,
      checklist: checklistFromFirestore(
        data['checklist'],
        data['checklistDone'],
      ),
      requireAllChecklistItems: data['requireAllChecklistItems'] == true,
      organizationId: doc.reference.parent.parent?.id ?? '',
      chainIds: chainIdsFrom(data),
    );
  }

  Map<String, dynamic> toFirestore() {
    final paths = resolveTaskImagePaths(
      imagePath: imagePath,
      imagePaths: imagePaths,
    );
    return {
      'title': title,
      'description': description,
      'priority': priority.name,
      'status': status.name,
      'assignedTo': assignedTo,
      'assignedToName': assignedToName,
      'companyId': companyId,
      'createdBy': createdBy,
      'createdByName': createdByName,
      'dueDate': Timestamp.fromDate(dueDate),
      'createdAt': Timestamp.fromDate(createdAt),
      'completedAt': completedAt != null
          ? Timestamp.fromDate(completedAt!)
          : null,
      'completedBy': completedBy,
      'notes': notes,
      // Only written when present, so delegate status updates never touch
      // the sender-owned fields (the rules reject that).
      if (imageUrl != null) 'imageUrl': imageUrl,
      if (paths.isNotEmpty) ...{
        'imagePath': paths.first,
        'imagePaths': paths,
      } else if (imagePath != null) ...{
        'imagePath': imagePath,
      },
      if (editedAt != null) 'editedAt': Timestamp.fromDate(editedAt!),
      // TAS-368: only when set, so a delegate's whole-doc save never adds it.
      if (proofRequired) 'proofRequired': true,
      // TAS-1105: the sender's steps, only when there are any, so a task
      // without steps keeps its old shape. The delegate's ticks live in
      // `checklistDone` and are written only by [checklistDoneUpdate]; a
      // whole-doc save never sends them (the rules check one key a write).
      if (checklist.isNotEmpty) ...{
        'checklist': [
          for (final item in checklist) {'id': item.id, 'title': item.title},
        ],
        'checklistIds': [for (final item in checklist) item.id],
        'requireAllChecklistItems': requireAllChecklistItems,
      },
      // TAS-1194: only on a task copied to more than one chain.
      if (chainIds.length > 1) 'chainIds': chainIds,
    };
  }

  /// TAS-1194: the chains that hold a copy of the task in [data].
  static List<String> chainIdsFrom(Map<String, dynamic>? data) {
    final raw = data?['chainIds'];
    return [
      if (raw is List)
        for (final id in raw)
          if (id is String && id.isNotEmpty) id,
    ];
  }

  /// TAS-1105: the update that ticks ([done]) or unticks one step: one key of
  /// `checklistDone` plus `checklistLastItem`, which the rules read to know
  /// which key changed. [at] is a server timestamp sentinel in the app.
  static Map<String, dynamic> checklistDoneUpdate({
    required String itemId,
    required bool done,
    required String by,
    required Object at,
    required Object deleteSentinel,
  }) {
    return {
      'checklistDone.$itemId': done ? {'at': at, 'by': by} : deleteSentinel,
      'checklistLastItem': itemId,
    };
  }

  /// Steps from `checklist` with their ticks from `checklistDone`. Bad
  /// entries (no id, no title, wrong type) are skipped; never throws.
  static List<TaskChecklistItem> checklistFromFirestore(
    dynamic raw,
    dynamic doneRaw,
  ) {
    if (raw is! List) return const [];
    final done = doneRaw is Map ? doneRaw : const {};
    final out = <TaskChecklistItem>[];
    final seen = <String>{};
    for (final entry in raw) {
      if (entry is! Map) continue;
      final id = entry['id'];
      final title = entry['title'];
      if (id is! String || id.isEmpty || title is! String) continue;
      if (!seen.add(id)) continue;
      final tick = done[id];
      DateTime? at;
      String? by;
      if (tick is Map) {
        final rawAt = tick['at'];
        if (rawAt is Timestamp) at = rawAt.toDate();
        final rawBy = tick['by'];
        if (rawBy is String) by = rawBy;
      }
      out.add(
        TaskChecklistItem(
          id: id,
          title: title,
          completedAt: at,
          completedBy: by,
        ),
      );
      if (out.length == kMaxTaskChecklistItems) break;
    }
    return out;
  }

  static TaskPriority _priorityFromString(String? priority) {
    switch (priority) {
      case 'high':
        return TaskPriority.high;
      case 'medium':
        return TaskPriority.medium;
      case 'low':
      default:
        return TaskPriority.low;
    }
  }

  static TaskStatus _statusFromString(String? status) {
    switch (status) {
      case 'inProgress':
        return TaskStatus.inProgress;
      case 'completed':
        return TaskStatus.completed;
      case 'cancelled':
        return TaskStatus.cancelled;
      case 'pending':
      default:
        return TaskStatus.pending;
    }
  }

  static List<String> _pathsFromFirestore(dynamic raw) {
    if (raw is! List) return const [];
    return resolveTaskImagePaths(
      imagePaths: [
        for (final item in raw)
          if (item is String) item,
      ],
    );
  }

  factory TaskModel.fromEntity(TaskEntity entity) {
    return TaskModel(
      uid: entity.uid,
      title: entity.title,
      description: entity.description,
      priority: entity.priority,
      status: entity.status,
      assignedTo: entity.assignedTo,
      assignedToName: entity.assignedToName,
      companyId: entity.companyId,
      createdBy: entity.createdBy,
      createdByName: entity.createdByName,
      dueDate: entity.dueDate,
      createdAt: entity.createdAt,
      completedAt: entity.completedAt,
      completedBy: entity.completedBy,
      notes: entity.notes,
      imageUrl: entity.imageUrl,
      imagePath: entity.imagePath,
      imagePaths: entity.imagePaths,
      editedAt: entity.editedAt,
      proofRequired: entity.proofRequired,
      checklist: entity.checklist,
      requireAllChecklistItems: entity.requireAllChecklistItems,
      organizationId: entity.organizationId,
      chainIds: entity.chainIds,
    );
  }
}
