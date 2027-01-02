import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:delegate_app/core/services/firestore_resilience_helper.dart';
import 'package:delegate_app/features/tasks/data/datasources/task_completions.dart';
import 'package:delegate_app/features/tasks/data/models/task_model.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_entity.dart';
import 'package:delegate_app/features/tasks/domain/task_chains.dart';
import 'package:delegate_app/features/tasks/domain/task_image_paths.dart';
import 'package:delegate_app/features/tasks/domain/task_proof_paths.dart';
import 'package:delegate_app/features/tasks/domain/entities/task_proof.dart';

abstract class TaskRemoteDataSource {
  Future<TaskModel> createTask(String organizationId, TaskModel task);
  Future<void> updateTaskStatus(
    String organizationId,
    String taskId,
    TaskStatus status, {
    String? notes,
    String? completedBy,
  });
  Future<List<TaskModel>> getAdminTasks(
    String organizationId,
    String companyId, {
    TaskStatus? status,
    int? limit,
    dynamic lastDoc,
    String? adminId,
    String? adminRoleName,
  });
  Future<List<TaskModel>> getDelegateTasks(
    String organizationId,
    String delegateId,
    String companyId,
    String delegateRoleName, {
    TaskStatus? status,
    int? limit,
    dynamic lastDoc,
  });
  Stream<List<TaskModel>> streamDelegateTasks(
    String organizationId,
    String delegateId,
    String companyId,
    String delegateRoleName,
  );
  Stream<List<TaskModel>> streamAdminTasks(
    String organizationId,
    String companyId,
  );
  Future<void> updateTask(String organizationId, TaskModel task);

  /// TAS-1105: the assigned delegate ticks ([done]) or unticks one step.
  /// Writes only `checklistDone.<itemId>` (server time, [by]) and
  /// `checklistLastItem`, the shape the rules accept.
  Future<void> setChecklistItemDone({
    required String organizationId,
    required String taskId,
    required String itemId,
    required bool done,
    required String by,
  });

  Future<void> deleteTask(String organizationId, String taskId);
  Future<TaskProof?> getTaskProof(
    String organizationId,
    String taskId,
    String uploaderUid,
  );
  Future<List<TaskProof>> listTaskProofs(String organizationId, String taskId);
  Future<void> saveTaskProof({
    required String organizationId,
    required String taskId,
    required String uploaderUid,
    required List<String> imagePaths,
    required String companyUID,
  });
}

class TaskRemoteDataSourceImpl implements TaskRemoteDataSource {
  final FirebaseFirestore firestore;
  final FirebaseStorage? _storage;

  TaskRemoteDataSourceImpl({required this.firestore, FirebaseStorage? storage})
    : _storage = storage;

  FirebaseStorage get storage => _storage ?? FirebaseStorage.instance;

  CollectionReference _taskCollection(String organizationId) => firestore
      .collection('organizations')
      .doc(organizationId)
      .collection('tasks');

  /// The page after [last]: the last document, or the `createdAt` the lists
  /// are ordered by (what the blocs keep). Anything else would read the first
  /// page again (TAS-1167).
  Query _after(Query query, dynamic last) => switch (last) {
    final DocumentSnapshot doc => query.startAfterDocument(doc),
    final DateTime createdAt => query.startAfter([
      Timestamp.fromDate(createdAt),
    ]),
    _ => query,
  };

  @override
  Future<TaskModel> createTask(String organizationId, TaskModel task) async {
    final docRef = _taskCollection(organizationId).doc();
    final chains = task.chainIds.length < 2
        ? const <String>[]
        : await _chainsWithCompany(organizationId, task);
    // TAS-1105: copy every field of [task] (checklist included); a field
    // list here once dropped the checklist steps on create.
    final taskWithId = TaskModel.fromEntity(
      task.copyWith(uid: docRef.id, chainIds: chains),
    );
    final data = taskWithId.toFirestore();
    if (chains.length < 2) {
      await docRef.set(data);
      return taskWithId;
    }
    // TAS-1194: one copy a chain, all under the same id, all or none.
    final refs = [
      for (final org in chains) _taskCollection(org).doc(docRef.id),
    ];
    final written = <DocumentReference>[];
    try {
      for (var i = 0; i < refs.length; i += _createBatch) {
        final chunk = refs.skip(i).take(_createBatch).toList();
        final batch = firestore.batch();
        for (final ref in chunk) {
          batch.set(ref, data);
        }
        await batch.commit();
        written.addAll(chunk);
      }
    } catch (_) {
      // The sender will press again: leave no half-sent task behind.
      for (final ref in written) {
        try {
          await ref.delete();
        } catch (e) {
          debugPrint('Task copy clean-up failed: $e');
        }
      }
      rethrow;
    }
    return taskWithId;
  }

  /// Copies in one batch. The rules read a company document for each chain,
  /// and one batch may read 20 documents.
  static const _createBatch = 15;

  /// The chains of [task] that have its company. Delegates may be left in a
  /// chain the company is gone from: the rules refuse a task there, and one
  /// refused copy would stop the task for everybody.
  Future<List<String>> _chainsWithCompany(String own, TaskModel task) async {
    final has = await Future.wait([
      for (final org in task.chainIds)
        org == own
            ? Future.value(true)
            : firestore
                  .collection('organizations')
                  .doc(org)
                  .collection('companies')
                  .doc(task.companyId)
                  .get()
                  .then((snap) => snap.exists),
    ]);
    return [
      for (final (i, org) in task.chainIds.indexed)
        if (has[i]) org,
    ];
  }

  /// TAS-1194: the copies of a task in its other chains that still exist. A
  /// missing copy is refused by the rules, not answered as missing, and one
  /// refused write would fail the whole batch.
  Future<List<DocumentSnapshot>> _otherCopies(
    String organizationId,
    String taskId,
    List<String> chainIds,
  ) async {
    final copies = await Future.wait([
      for (final org in chainIds)
        if (org != organizationId)
          nullIfRefused(_taskCollection(org).doc(taskId).get()),
    ]);
    return [
      for (final copy in copies.nonNulls)
        if (copy.exists) copy,
    ];
  }

  @override
  Future<void> updateTaskStatus(
    String organizationId,
    String taskId,
    TaskStatus status, {
    String? notes,
    String? completedBy,
  }) async {
    final updates = <String, dynamic>{'status': status.name};
    if (status == TaskStatus.completed) {
      updates['completedAt'] = FieldValue.serverTimestamp();
      if (completedBy != null) updates['completedBy'] = completedBy;
    }
    if (notes != null) updates['notes'] = notes;

    await _taskCollection(organizationId).doc(taskId).update(updates);
  }

  @override
  Future<List<TaskModel>> getAdminTasks(
    String organizationId,
    String companyId, {
    TaskStatus? status,
    int? limit,
    dynamic lastDoc,
    String? adminId,
    String? adminRoleName,
  }) async {
    // TAS-1194: company staff see their company's tasks of every chain.
    final acrossChains = tasksAcrossChains(
      roleName: adminRoleName,
      companyId: companyId,
    );
    final Query source = acrossChains
        ? firestore.collectionGroup('tasks')
        : _taskCollection(organizationId);
    Query query = source.where('companyId', isEqualTo: companyId);

    if (adminId != null &&
        adminRoleName != null &&
        adminRoleName == 'marketingPromotion') {
      query = query.where(
        Filter.or(
          Filter('createdBy', isEqualTo: adminId),
          Filter('assignedTo', isEqualTo: adminId),
          Filter('assignedTo', isEqualTo: 'all'),
          Filter('assignedTo', isEqualTo: 'all_marketing_promotion'),
        ),
      );
    }

    query = query.orderBy('createdAt', descending: true);

    if (status != null) {
      query = query.where('status', isEqualTo: status.name);
    }

    if (acrossChains && limit != null) {
      return _pageOfTasks(query, limit, lastDoc);
    }

    query = _after(query, lastDoc);

    if (limit != null) {
      query = query.limit(limit);
    }

    final snapshot = await query.getResilient();
    return snapshot.docs.map((doc) => TaskModel.fromFirestore(doc)).toList();
  }

  /// TAS-1194: [limit] different tasks. A task comes back once for each chain
  /// it is in, so one read of [limit] documents may hold a single task, too
  /// short a list to scroll for more. Fewer than [limit] means the end.
  Future<List<TaskModel>> _pageOfTasks(
    Query query,
    int limit,
    dynamic lastDoc,
  ) async {
    final tasks = <String, TaskModel>{};
    var before = switch (lastDoc) {
      final DocumentSnapshot doc => doc.get('createdAt') as Timestamp,
      final DateTime createdAt => Timestamp.fromDate(createdAt),
      _ => null,
    };
    var size = limit;
    while (true) {
      // The copies of a task share one createdAt: the next read starts after
      // all of them.
      final next = before == null
          ? query
          : query.where('createdAt', isLessThan: before);
      final docs = (await next.limit(size).getResilient()).docs;
      for (final doc in docs) {
        if (tasks.containsKey(doc.id)) continue;
        tasks[doc.id] = TaskModel.fromFirestore(doc);
        if (tasks.length == limit) return tasks.values.toList();
      }
      if (docs.length < size) return tasks.values.toList();
      before = docs.last.get('createdAt') as Timestamp;
      // Mostly copies: read bigger pieces instead of many small ones.
      size = limit * 5;
    }
  }

  @override
  Stream<List<TaskModel>> streamAdminTasks(
    String organizationId,
    String companyId,
  ) {
    return _taskCollection(organizationId)
        .where('companyId', isEqualTo: companyId)
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots(includeMetadataChanges: true)
        .map(
          (snapshot) =>
              snapshot.docs.map((doc) => TaskModel.fromFirestore(doc)).toList(),
        );
  }

  @override
  Stream<List<TaskModel>> streamDelegateTasks(
    String organizationId,
    String delegateId,
    String companyId,
    String delegateRoleName,
  ) {
    Query query = _taskCollection(
      organizationId,
    ).where('companyId', isEqualTo: companyId);

    if (delegateRoleName == 'marketing') {
      query = query.where(
        Filter.or(
          Filter('assignedTo', isEqualTo: delegateId),
          Filter('assignedTo', isEqualTo: 'all'),
          Filter('assignedTo', isEqualTo: 'all_branch_marketing'),
        ),
      );
    } else if (delegateRoleName == 'marketingPromotion') {
      query = query.where(
        Filter.or(
          Filter('assignedTo', isEqualTo: delegateId),
          Filter('assignedTo', isEqualTo: 'all'),
          Filter('assignedTo', isEqualTo: 'all_marketing_promotion'),
        ),
      );
    } else {
      query = query.where(
        Filter.or(
          Filter('assignedTo', isEqualTo: delegateId),
          Filter('assignedTo', isEqualTo: 'all'),
        ),
      );
    }

    return query
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots(includeMetadataChanges: true)
        .map(
          (snapshot) =>
              snapshot.docs.map((doc) => TaskModel.fromFirestore(doc)).toList(),
        );
  }

  @override
  Future<List<TaskModel>> getDelegateTasks(
    String organizationId,
    String delegateId,
    String companyId,
    String delegateRoleName, {
    TaskStatus? status,
    int? limit,
    dynamic lastDoc,
  }) async {
    Query query = _taskCollection(
      organizationId,
    ).where('companyId', isEqualTo: companyId);

    if (delegateRoleName == 'marketing') {
      query = query.where(
        Filter.or(
          Filter('assignedTo', isEqualTo: delegateId),
          Filter('assignedTo', isEqualTo: 'all'),
          Filter('assignedTo', isEqualTo: 'all_branch_marketing'),
        ),
      );
    } else if (delegateRoleName == 'marketingPromotion') {
      query = query.where(
        Filter.or(
          Filter('assignedTo', isEqualTo: delegateId),
          Filter('assignedTo', isEqualTo: 'all'),
          Filter('assignedTo', isEqualTo: 'all_marketing_promotion'),
        ),
      );
    } else {
      query = query.where(
        Filter.or(
          Filter('assignedTo', isEqualTo: delegateId),
          Filter('assignedTo', isEqualTo: 'all'),
        ),
      );
    }

    query = query.orderBy('createdAt', descending: true);

    if (status != null) {
      query = query.where('status', isEqualTo: status.name);
    }

    query = _after(query, lastDoc);

    if (limit != null) {
      query = query.limit(limit);
    }

    final snapshot = await query.getResilient();
    return snapshot.docs.map((doc) => TaskModel.fromFirestore(doc)).toList();
  }

  @override
  Future<void> updateTask(String organizationId, TaskModel task) async {
    final ref = _taskCollection(organizationId).doc(task.uid);
    Map<String, dynamic>? beforeData;
    if (task.editedAt != null || task.status == TaskStatus.completed) {
      beforeData = (await ref.get()).data() as Map<String, dynamic>?;
    }
    // Delete previous objects only after the new paths (if any) are linked.
    final oldPaths = task.editedAt != null
        ? _pathsFromDoc(beforeData)
        : const <String>[];
    if (task.chainIds.length < 2) {
      await ref.update(_updateData(task, beforeData));
    } else {
      // TAS-1194: every copy changes together, each from its own content.
      final others = await _otherCopies(
        organizationId,
        task.uid,
        task.chainIds,
      );
      final batch = firestore.batch()
        ..update(ref, _updateData(task, beforeData));
      for (final copy in others) {
        batch.update(
          copy.reference,
          _updateData(task, copy.data() as Map<String, dynamic>?),
        );
      }
      await batch.commit();
    }
    final savedSet = resolveTaskImagePaths(
      imagePath: task.imagePath,
      imagePaths: task.imagePaths,
    ).toSet();
    for (final oldPath in oldPaths) {
      if (!savedSet.contains(oldPath)) {
        await _deleteImageQuietly(oldPath);
      }
    }
  }

  /// What saving [task] writes over a document that holds [beforeData].
  Map<String, dynamic> _updateData(
    TaskModel task,
    Map<String, dynamic>? beforeData,
  ) {
    final data = task.toFirestore();
    // TAS-1108: the finish time is the server's, written once, when the
    // saved task was not done yet. A later save (notes, a proof) leaves the
    // stored time alone, also when an old task has none. A delegate never
    // names completedBy (the rules only take null).
    if (task.status == TaskStatus.completed) {
      data.remove('completedAt');
      data.remove('completedBy');
      if (beforeData?['status'] != TaskStatus.completed.name) {
        data['completedAt'] = FieldValue.serverTimestamp();
      }
    } else if (task.status != TaskStatus.cancelled) {
      // Reopened by the sender: no finish time any more.
      data['completedAt'] = null;
      data['completedBy'] = null;
    }
    if (task.editedAt != null) {
      // Phase 2 leaves imageUrl empty on purpose (no public URL). Never
      // treat a missing imageUrl as "remove the image". Only clear
      // image fields when the sender explicitly saved a removal.
      final newPaths = resolveTaskImagePaths(
        imagePath: task.imagePath,
        imagePaths: task.imagePaths,
      );
      data['imageUrl'] = FieldValue.delete();
      if (newPaths.isEmpty) {
        data['imagePath'] = FieldValue.delete();
        data['imagePaths'] = FieldValue.delete();
      } else {
        data['imagePath'] = newPaths.first;
        data['imagePaths'] = newPaths;
      }
    }
    if (task.editedAt != null) {
      // TAS-1105: the sender saved its content. Ticks of removed steps go,
      // and a task left with no steps drops the checklist fields (the rules
      // only let a delegate tick ids that are still in `checklistIds`).
      final keep = {for (final item in task.checklist) item.id};
      final done = beforeData?['checklistDone'];
      if (task.checklist.isEmpty) {
        if (beforeData?.containsKey('checklist') ?? false) {
          data['checklist'] = FieldValue.delete();
          data['checklistIds'] = FieldValue.delete();
          data['requireAllChecklistItems'] = FieldValue.delete();
          data['checklistDone'] = FieldValue.delete();
          data['checklistLastItem'] = FieldValue.delete();
        }
      } else if (done is Map) {
        for (final key in done.keys) {
          if (key is String && !keep.contains(key)) {
            data['checklistDone.$key'] = FieldValue.delete();
          }
        }
      }
    }
    return data;
  }

  @override
  Future<void> setChecklistItemDone({
    required String organizationId,
    required String taskId,
    required String itemId,
    required bool done,
    required String by,
  }) async {
    await _taskCollection(organizationId)
        .doc(taskId)
        .update(
          TaskModel.checklistDoneUpdate(
            itemId: itemId,
            done: done,
            by: by,
            at: FieldValue.serverTimestamp(),
            deleteSentinel: FieldValue.delete(),
          ),
        );
  }

  TaskProof _proofFromDoc(DocumentSnapshot snap) {
    final data = snap.data();
    final map = data is Map<String, dynamic>
        ? data
        : (data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{});
    final raw = map['imagePaths'];
    return TaskProof(
      uploaderUid: snap.id,
      imagePaths: resolveTaskProofPaths(
        raw is List
            ? [
                for (final item in raw)
                  if (item is String) item,
              ]
            : const [],
      ),
      uploadedByName: (map['uploadedByName'] as String?) ?? '',
      companyUID: (map['companyUID'] as String?) ?? '',
      organizationId: snap.reference.parent.parent?.parent.parent?.id ?? '',
    );
  }

  @override
  Future<TaskProof?> getTaskProof(
    String organizationId,
    String taskId,
    String uploaderUid,
  ) async {
    final snap = await _taskCollection(
      organizationId,
    ).doc(taskId).collection('proofs').doc(uploaderUid).get();
    if (!snap.exists) return null;
    return _proofFromDoc(snap);
  }

  @override
  Future<List<TaskProof>> listTaskProofs(
    String organizationId,
    String taskId,
  ) async {
    final snap = await _taskCollection(
      organizationId,
    ).doc(taskId).collection('proofs').get();
    return [for (final doc in snap.docs) _proofFromDoc(doc)];
  }

  @override
  Future<void> saveTaskProof({
    required String organizationId,
    required String taskId,
    required String uploaderUid,
    required List<String> imagePaths,
    required String companyUID,
  }) async {
    final ref = _taskCollection(
      organizationId,
    ).doc(taskId).collection('proofs').doc(uploaderUid);
    final paths = resolveTaskProofPaths(imagePaths);
    if (paths.isEmpty) {
      final existing = await ref.get();
      final previous = existing.exists
          ? _proofFromDoc(existing).imagePaths
          : const <String>[];
      await ref.delete();
      for (final path in previous) {
        await _deleteImageQuietly(path);
      }
      return;
    }
    List<String> previous = const [];
    final existing = await ref.get();
    if (existing.exists) previous = _proofFromDoc(existing).imagePaths;
    // uploadedByName is server-set from the uploader's profile
    // (onTaskProofWritten). Merge so a client save never sends or clears it.
    await ref.set({
      'uploadedBy': uploaderUid,
      'companyUID': companyUID,
      'taskId': taskId,
      'imagePaths': paths,
    }, SetOptions(merge: true));
    final keep = paths.toSet();
    for (final path in previous) {
      if (!keep.contains(path)) {
        await _deleteImageQuietly(path);
      }
    }
  }

  @override
  Future<void> deleteTask(String organizationId, String taskId) async {
    final ref = _taskCollection(organizationId).doc(taskId);
    // TAS-1194: the task names the chains of its other copies. When it cannot
    // be read nothing is deleted, or they would stay behind unseen.
    final data = (await ref.get()).data() as Map<String, dynamic>?;
    final imagePaths = _pathsFromDoc(data);
    final chainIds = TaskModel.chainIdsFrom(data);
    // Proof storage deletes are performed by onTaskDeleted (admin SDK);
    // the sender cannot delete another user's proof objects. Drop the
    // task document first so the trigger sees the remaining proof docs.
    if (chainIds.length < 2) {
      await ref.delete();
    } else {
      // TAS-1194: the task goes from every chain at once.
      final batch = firestore.batch()..delete(ref);
      for (final copy in await _otherCopies(organizationId, taskId, chainIds)) {
        batch.delete(copy.reference);
      }
      await batch.commit();
    }
    for (final path in imagePaths) {
      await _deleteImageQuietly(path);
    }
  }

  List<String> _pathsFromDoc(Map<String, dynamic>? data) {
    if (data == null) return const [];
    final raw = data['imagePaths'];
    return resolveTaskImagePaths(
      imagePath: data['imagePath'] as String?,
      imagePaths: raw is List
          ? [
              for (final item in raw)
                if (item is String) item,
            ]
          : const [],
    );
  }

  Future<void> _deleteImageQuietly(String path) async {
    try {
      await storage.ref(path).delete();
    } catch (e) {
      debugPrint('Task image delete failed: $e');
    }
  }
}
