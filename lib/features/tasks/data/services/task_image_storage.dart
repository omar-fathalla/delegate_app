import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/features/admin/data/datasources/storage_upload_intent.dart';
import 'package:delegate_app/features/tasks/domain/task_proof_paths.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:delegate_app/core/security/delegate_identity.dart';

/// Result of a finished task image upload.
///
/// [url] is left empty on new uploads: display goes through
/// [TaskImageFetcher] so a public download URL is never stored or shown.
class TaskImageUpload {
  final String url;
  final String path;
  const TaskImageUpload({required this.url, required this.path});
}

/// Uploads the image a sender attaches to a task.
///
/// New files live at
/// `task_images/{companyId}/{uploaderUid}/task_{uid}_{token}.jpg`
/// after [ensureStorageUploadIntent] reserves the object name. Ownership
/// is the exact N1-r filename (a shorter uid cannot claim
/// `task_{uid}_2_*`).
class TaskImageStorage {
  TaskImageStorage({
    FirebaseStorage? storage,
    FirebaseAuth? auth,
    FirebaseFunctions? functions,
    Future<String?> Function({
      required String folderId,
      required String companyUID,
      String? purpose,
      String? organizationId,
      String? taskId,
      FirebaseFunctions? functions,
    })?
    ensureIntent,
    this.purpose = 'task_image',
    this.rootPrefix = 'task_images',
    this.namePrefix = 'task',
    this.organizationId,
    this.taskId,
  }) : _storage = storage,
       _auth = auth,
       _functions = functions,
       _ensureIntent = ensureIntent;

  final FirebaseStorage? _storage;
  final FirebaseAuth? _auth;
  final FirebaseFunctions? _functions;
  final Future<String?> Function({
    required String folderId,
    required String companyUID,
    String? purpose,
    String? organizationId,
    String? taskId,
    FirebaseFunctions? functions,
  })?
  _ensureIntent;

  final String purpose;
  final String rootPrefix;
  final String namePrefix;
  final String? organizationId;

  /// Proof uploads name the task so the server can check the caller is its
  /// assignee / recipient and the task is not cancelled (B1).
  final String? taskId;

  /// Uploads a delegate proof photo under `task_proof/{company}/{uid}/`.
  factory TaskImageStorage.proof({
    FirebaseStorage? storage,
    FirebaseAuth? auth,
    FirebaseFunctions? functions,
    String? organizationId,
    String? taskId,
    Future<String?> Function({
      required String folderId,
      required String companyUID,
      String? purpose,
      String? organizationId,
      String? taskId,
      FirebaseFunctions? functions,
    })?
    ensureIntent,
  }) => TaskImageStorage(
    storage: storage,
    auth: auth,
    functions: functions,
    ensureIntent: ensureIntent,
    purpose: kTaskProofPurpose,
    rootPrefix: kTaskProofRoot,
    namePrefix: 'proof',
    organizationId: organizationId,
    taskId: taskId,
  );

  static const int maxBytes = 5 * 1024 * 1024;

  static String fileNameFor(String uploaderUid, String token) =>
      'task_${uploaderUid}_$token.jpg';

  static String pathFor(String companyId, String uploaderUid, String token) =>
      'task_images/$companyId/$uploaderUid/${fileNameFor(uploaderUid, token)}';

  /// Starts the upload. [onProgress] receives 0..1.
  Future<TaskImageUpload> upload({
    required String companyId,
    required File file,
    void Function(double progress)? onProgress,
  }) async {
    // TAS-28: the path owner is the delegate id (claim), not the Auth uid.
    // TAS-541: awaited, so a cold start (cache empty, `dlg_` uid) reads the
    // claim instead of naming the path after the Auth uid.
    final uid = await DelegateIdentity.resolve(_auth ?? FirebaseAuth.instance);
    if (uid == null) throw StateError('not-signed-in');
    final company = companyId.trim();
    if (company.isEmpty) throw StateError('company_required');
    final token = DateTime.now().millisecondsSinceEpoch.toString();
    if (token.contains('_')) throw StateError('invalid-token');
    // Re-encoding to JPEG in the picker drops EXIF / GPS so the upload
    // does not leak the uploader's location or device metadata.
    final name = '${namePrefix}_${uid}_$token.jpg';
    final path = '$rootPrefix/$company/$uid/$name';
    // TAS-903: a refusal is a reason code, thrown as a
    // StorageIntentException so the field can show why.
    final injected = _ensureIntent;
    if (injected != null) {
      final reason = await injected(
        folderId: name,
        companyUID: company,
        purpose: purpose,
        organizationId: organizationId,
        taskId: taskId,
        functions: _functions,
      );
      if (reason != null) throw StorageIntentException(reason);
    } else {
      final intent = await ensureStorageUploadIntentResult(
        folderId: name,
        companyUID: company,
        purpose: purpose,
        organizationId: organizationId,
        taskId: taskId,
        functions: _functions,
        where: 'task:$purpose',
      );
      final reason = intent.reason;
      if (reason != null) {
        throw StorageIntentException(reason, problemCode: intent.problemCode);
      }
    }
    final ref = (_storage ?? FirebaseStorage.instance).ref(path);
    final task = ref.putFile(file, SettableMetadata(contentType: 'image/jpeg'));
    final sub = task.snapshotEvents.listen((s) {
      if (s.totalBytes > 0) onProgress?.call(s.bytesTransferred / s.totalBytes);
    });
    try {
      await task;
    } finally {
      await sub.cancel();
    }
    return TaskImageUpload(url: '', path: path);
  }

  Future<void> deleteQuietly(String path) async {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return;
    try {
      await (_storage ?? FirebaseStorage.instance).ref(trimmed).delete();
    } catch (_) {}
  }
}

/// Loads task-image bytes through the [getTaskImage] callable.
class TaskImageFetcher {
  TaskImageFetcher({
    FirebaseFunctions? functions,
    this.callableName = 'getTaskImage',
  }) : _functions = functions;

  /// Loads proof photos through [getTaskProofImage].
  factory TaskImageFetcher.proof({FirebaseFunctions? functions}) =>
      TaskImageFetcher(functions: functions, callableName: 'getTaskProofImage');

  final FirebaseFunctions? _functions;
  final String callableName;

  /// Test/preview seam used by the thumbnail widget.
  @visibleForTesting
  static TaskImageFetcher? debugOverride;

  /// Default fetcher for widgets that were not given one: the test seam when
  /// set, otherwise a real fetcher. Production code never sets the seam.
  static TaskImageFetcher resolve() => debugOverride ?? TaskImageFetcher();

  /// True when the caller can see the task but is not a grant reader.
  static bool isAccessDenied(Object error) {
    final text = error.toString().toLowerCase();
    if (text.contains('permission-denied') ||
        text.contains('permission_denied') ||
        text.contains('not_allowed')) {
      return true;
    }
    try {
      final code = (error as dynamic).code?.toString().toLowerCase();
      if (code == 'permission-denied' || code == 'permission_denied') {
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<Uint8List> load({
    required String imagePath,
    String? taskId,
    String? organizationId,
  }) async {
    final path = imagePath.trim();
    if (path.isEmpty) {
      throw StateError('image_path_required');
    }
    final callable =
        (_functions ?? FirebaseFunctions.instanceFor(region: 'us-central1'))
            .httpsCallable(callableName);
    final result = await callable.call({
      'imagePath': path,
      if (taskId != null && taskId.trim().isNotEmpty) 'taskId': taskId.trim(),
      if (organizationId != null && organizationId.trim().isNotEmpty)
        'organizationId': organizationId.trim(),
    });
    final data = result.data;
    if (data is! Map) throw StateError('invalid_image_response');
    final encoded = data['data']?.toString() ?? '';
    if (encoded.isEmpty) throw StateError('invalid_image_response');
    return Uint8List.fromList(base64Decode(encoded));
  }
}
