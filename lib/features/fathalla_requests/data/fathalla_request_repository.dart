import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/core/constants/cloud_functions.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/domain/services/delegate_duplicate.dart';
import 'package:delegate_app/features/admin/domain/subscription_submit_failure.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_receipt_codes.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_docs.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

/// Reasons of [SubscriptionSubmitFailure] that only this form has.
const kFathallaMaintenance = 'fathalla_maintenance';
const kFathallaCompanyMissing = 'fathalla_company_missing';
const kFathallaUploadFailed = 'fathalla_upload_failed';

/// The save was sent but its answer did not come back. Sending again is safe:
/// the same ids are used and [FathallaRequestRepository.submit] looks first.
const kFathallaUnconfirmed = 'fathalla_unconfirmed';

/// The ids of one request. They stay the same across retries, so a save whose
/// answer was lost is found instead of written twice.
class FathallaRequestIds {
  const FathallaRequestIds({required this.request, required this.delegate});

  final String request;
  final String delegate;
}

/// Files of the papers. A seam, so tests need no Storage.
abstract class FathallaFileStore {
  /// Uploads [bytes] to [path] and returns the download URL.
  Future<String> upload(String path, Uint8List bytes, String contentType);
  Future<void> delete(String path);
}

class FirebaseFathallaFileStore implements FathallaFileStore {
  FirebaseFathallaFileStore([FirebaseStorage? storage])
    : _storage = storage ?? FirebaseStorage.instance;

  final FirebaseStorage _storage;

  /// Per file; the largest paper is 15 MB.
  static const uploadTimeout = Duration(minutes: 3);

  @override
  Future<String> upload(
    String path,
    Uint8List bytes,
    String contentType,
  ) async {
    final task = _storage
        .ref(path)
        .putData(bytes, SettableMetadata(contentType: contentType));
    // Storage keeps retrying for ten minutes on its own, with the form locked.
    final snap = await task.timeout(
      uploadTimeout,
      onTimeout: () {
        unawaited(task.cancel().catchError((_) => false));
        throw TimeoutException('upload', uploadTimeout);
      },
    );
    return snap.ref.getDownloadURL().timeout(const Duration(seconds: 30));
  }

  @override
  Future<void> delete(String path) => _storage.ref(path).delete();
}

typedef FathallaDuplicateCheck =
    Future<Map<dynamic, dynamic>> Function(Map<String, dynamic> data);

/// Sends a new delegate of the base chain for review, in the website's order
/// (TAS-1190): duplicate check, receipt codes, files, then one batch with the
/// pending delegate and the request. Failures are thrown as
/// [SubscriptionSubmitFailure].
class FathallaRequestRepository {
  FathallaRequestRepository({
    FirebaseFirestore? firestore,
    this._files,
    FathallaDuplicateCheck? duplicateCheck,
    this.commitTimeout = const Duration(seconds: 40),
  }) : db = firestore ?? FirebaseFirestore.instance,
       _duplicateCheck = duplicateCheck ?? _callDuplicate;

  @protected
  final FirebaseFirestore db;
  FathallaFileStore? _files;
  final FathallaDuplicateCheck _duplicateCheck;
  final Duration commitTimeout;

  @protected
  FathallaFileStore get store => _files ??= FirebaseFathallaFileStore();
  @protected
  late final codeRegistry = FathallaReceiptCodes(db);

  static Future<Map<dynamic, dynamic>> _callDuplicate(
    Map<String, dynamic> data,
  ) async {
    final result = await FirebaseFunctions.instanceFor(
      region: 'us-central1',
    ).httpsCallable(CloudCallableNames.checkDelegateDuplicate).call(data);
    return result.data is Map ? result.data as Map : const {};
  }

  @protected
  static const fromServer = GetOptions(source: Source.server);

  @protected
  DocumentReference<Map<String, dynamic>> companyRef(String org, String co) =>
      db.doc('organizations/$org/companies/$co');

  FathallaRequestIds newIds() => FathallaRequestIds(
    request: db.collection('requests').doc().id,
    delegate: db.collection('delegates').doc().id,
  );

  /// While the website is in maintenance the rules refuse every staff write to
  /// `requests` (TAS-1150), from the app too.
  Future<bool> inMaintenance() async {
    final doc = await db.doc('system_config/web_portal').get(fromServer);
    return doc.data()?['maintenance'] == true;
  }

  /// The company's type in the base chain; it sets the delegate price.
  Future<String?> companyType({required String org, required String co}) async {
    final type = (await companyRef(org, co).get()).data()?['type'];
    return type is String && type.isNotEmpty ? type : null;
  }

  /// Throws when the ID or the mobile already belongs to a delegate, or when
  /// that could not be checked.
  Future<void> checkDuplicate(FathallaPersonalInfo info, String companyUID) =>
      checkIdentity({
        'nationalId': info.cleanNationalId,
        'phoneNumber': info.cleanPhone,
        'companyUID': companyUID,
      });

  @protected
  Future<void> checkIdentity(Map<String, dynamic> request) async {
    try {
      final data = await _duplicateCheck(request);
      final found = duplicateFailure(DelegateDuplicateResult.fromMap(data));
      if (found != null) throw found;
    } on FirebaseFunctionsException catch (e) {
      throw duplicateCheckFailure(e);
    }
  }

  /// Throws when one of [codes] is registered for another request.
  Future<void> checkCodes(List<String> codes, FathallaRequestIds ids) async {
    final String? taken;
    try {
      taken = await codeRegistry.findTaken(codes, requestId: ids.request);
    } catch (e) {
      debugPrint('TAS-1190 receipt code check failed: $e');
      throw receiptCheckFailedFailure;
    }
    if (taken != null) throw receiptCodeUsedFailure;
  }

  /// Gives back the receipt codes of a draft that is being cleared. Throws
  /// while its request is still queued on the phone: it may be sent any moment.
  Future<void> discard(String org, String co, FathallaRequestIds ids) async {
    final request = companyRef(org, co).collection('requests').doc(ids.request);
    try {
      final own = await request.get(const GetOptions(source: Source.cache));
      if (own.exists && own.metadata.hasPendingWrites) throw _unconfirmed;
    } on FirebaseException {
      // Not in the cache: nothing is queued.
    }
    unawaited(_releaseUnsent(request));
  }

  Future<void> _releaseUnsent(
    DocumentReference<Map<String, dynamic>> request,
  ) async {
    try {
      // A request that arrived keeps its codes.
      if ((await request.get(fromServer)).exists) return;
      await codeRegistry.releaseAll(request.id);
    } catch (e) {
      debugPrint('TAS-1190 draft codes not released: $e');
    }
  }

  /// Returns true when an earlier try had already saved this request: what was
  /// changed on the form since then is not in it.
  Future<bool> submit({
    required FathallaRequestContext ctx,
    required FathallaPersonalInfo info,
    required FathallaPapers papers,
    required FathallaRequestIds ids,
  }) async {
    try {
      return await _submit(ctx: ctx, info: info, papers: papers, ids: ids);
    } on SubscriptionSubmitFailure {
      rethrow;
    } catch (e, st) {
      throw unexpectedSubmitFailure(e, st);
    }
  }

  Future<bool> _submit({
    required FathallaRequestContext ctx,
    required FathallaPersonalInfo info,
    required FathallaPapers papers,
    required FathallaRequestIds ids,
  }) async {
    final company = companyRef(ctx.organizationUID, ctx.companyUID);
    final requestRef = company.collection('requests').doc(ids.request);
    // An earlier try whose answer was lost.
    if (await savedOnServer(requestRef)) return true;
    await refuseInMaintenance();
    await checkDuplicate(info, ctx.companyUID);
    final companyData = (await company.get(fromServer)).data();
    if (companyData == null) {
      throw submitFailure(
        kFathallaCompanyMissing,
        'شركتك مش مسجلة في فتح الله.',
      );
    }
    final name = companyData['name']?.toString().trim() ?? '';
    final type = companyData['type'];
    final fresh = FathallaRequestContext(
      organizationUID: ctx.organizationUID,
      organizationName: ctx.organizationName,
      companyUID: ctx.companyUID,
      companyName: name.isEmpty ? ctx.companyName : name,
      companyType: type is String && type.isNotEmpty ? type : null,
      staffUid: ctx.staffUid,
      staffName: ctx.staffName,
    );

    final codes = papers.codes;
    await codeRegistry.reserve(
      codes,
      requestId: ids.request,
      owner: {
        'delegateUID': ids.delegate,
        'companyUID': fresh.companyUID,
        'organizationUID': fresh.organizationUID,
        'companyName': fathallaName(fresh.companyName),
        'organizationName': fathallaName(fresh.organizationName),
        'reservedBy': fresh.staffUid,
      },
    );

    final uploaded = <String>[];
    Future<void> undo() => Future.wait([
      codeRegistry.release(codes, ids.request),
      for (final path in uploaded) deleteQuietly(path),
    ]);

    final urls = await uploadPapers(
      '${company.path}/delegates/${ids.delegate}',
      papers.sentFiles,
      uploaded: uploaded,
      undo: undo,
    );

    final docs = fathallaCreateDocs(
      ctx: fresh,
      info: info,
      papers: papers,
      urls: urls,
      delegateUid: ids.delegate,
      requestUid: ids.request,
      now: Timestamp.now(),
    );
    final batch = db.batch()
      ..set(company.collection('delegates').doc(ids.delegate), docs.delegate)
      ..set(requestRef, docs.request);
    await commitRequest(batch, requestRef, undo: undo);
    return false;
  }

  /// Commits a batch that creates [request]. When the answer is lost, the
  /// server is asked whether it landed.
  @protected
  Future<void> commitRequest(
    WriteBatch batch,
    DocumentReference<Map<String, dynamic>> request, {
    required Future<void> Function() undo,
    SubscriptionSubmitFailure? unconfirmed,
  }) async {
    try {
      await batch.commit().timeout(commitTimeout);
    } catch (e) {
      debugPrint('TAS-1190 request batch failed: $e');
      final bool saved;
      try {
        saved = await savedOnServer(
          request,
        ).timeout(const Duration(seconds: 15));
      } catch (_) {
        throw unconfirmed ?? _unconfirmed;
      }
      if (saved) return;
      // Timed out: the write is still queued on the phone and may land later,
      // so its codes and files must stay.
      if (e is TimeoutException) throw unconfirmed ?? _unconfirmed;
      await undo();
      await refuseInMaintenance();
      throw submitBatchFailure(e, 'الطلب ماتحفظش. جرّب تاني.');
    }
  }

  /// Whether the server has [ref]. A read also shows this phone's own writes
  /// that are still queued; the rules may refuse those later, so they are not
  /// a saved request yet.
  @protected
  Future<bool> savedOnServer(
    DocumentReference<Map<String, dynamic>> ref, {
    SubscriptionSubmitFailure? unconfirmed,
  }) async {
    final snap = await ref.get(fromServer);
    if (!snap.exists) return false;
    if (snap.metadata.hasPendingWrites) throw unconfirmed ?? _unconfirmed;
    return true;
  }

  static final _unconfirmed = submitFailure(
    kFathallaUnconfirmed,
    'النت قطع والطلب بيتبعت. جرّب «إرسال الطلب» تاني.',
  );

  @protected
  Future<void> refuseInMaintenance() async {
    if (await inMaintenance()) {
      throw submitFailure(
        kFathallaMaintenance,
        'فتح الله واقفة مؤقتاً للصيانة. مسودتك محفوظة، جرّب بعدين.',
      );
    }
  }

  /// Uploads [files] under [folder] (one sub-folder per paper) and returns
  /// their URLs. When one fails, [undo] runs and the send stops.
  @protected
  Future<Map<FathallaPaper, String>> uploadPapers(
    String folder,
    Map<FathallaPaper, FathallaPaperFile> files, {
    required List<String> uploaded,
    required Future<void> Function() undo,
  }) => orUndoUpload(undo, () async {
    final urls = <FathallaPaper, String>{};
    // Waits for every file even when one fails, so `uploaded` is complete.
    await Future.wait([
      for (final MapEntry(key: p, value: f) in files.entries)
        uploadFile(folder, p.key, f, uploaded).then((url) => urls[p] = url),
    ]);
    return urls;
  });

  @protected
  Future<T> orUndoUpload<T>(
    Future<void> Function() undo,
    Future<T> Function() upload,
  ) async {
    try {
      return await upload();
    } catch (e) {
      debugPrint('TAS-1190 upload failed: $e');
      await undo();
      throw submitFailure(
        kFathallaUploadFailed,
        'رفع الملفات ماكملش. اتأكد من النت وجرّب تاني.',
      );
    }
  }

  /// A new name on every try: an earlier save that lands late keeps its files.
  @protected
  Future<String> uploadFile(
    String folder,
    String key,
    FathallaPaperFile file,
    List<String> uploaded,
  ) async {
    final ext = fathallaFileExtension(file.name);
    final prefix = file.secondOption ? 'cert_' : '';
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final path = '$folder/$key/$prefix${key}_$stamp.$ext';
    final url = await store.upload(
      path,
      await file.file.readAsBytes(),
      ext == 'pdf' ? 'application/pdf' : 'image/${ext == 'jpg' ? 'jpeg' : ext}',
    );
    uploaded.add(path);
    return url;
  }

  @protected
  Future<void> deleteQuietly(String path) async {
    try {
      await store.delete(path);
    } catch (e) {
      debugPrint('TAS-1190 file not deleted: $e');
    }
  }
}
