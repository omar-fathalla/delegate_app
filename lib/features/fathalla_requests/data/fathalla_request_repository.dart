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
    FathallaFileStore? files,
    FathallaDuplicateCheck? duplicateCheck,
    this.commitTimeout = const Duration(seconds: 40),
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _files = files,
       _duplicateCheck = duplicateCheck ?? _callDuplicate;

  final FirebaseFirestore _db;
  FathallaFileStore? _files;
  final FathallaDuplicateCheck _duplicateCheck;
  final Duration commitTimeout;

  FathallaFileStore get _store => _files ??= FirebaseFathallaFileStore();
  late final _codes = FathallaReceiptCodes(_db);

  static Future<Map<dynamic, dynamic>> _callDuplicate(
    Map<String, dynamic> data,
  ) async {
    final result = await FirebaseFunctions.instanceFor(
      region: 'us-central1',
    ).httpsCallable(CloudCallableNames.checkDelegateDuplicate).call(data);
    return result.data is Map ? result.data as Map : const {};
  }

  static const _server = GetOptions(source: Source.server);

  DocumentReference<Map<String, dynamic>> _company(String org, String co) =>
      _db.doc('organizations/$org/companies/$co');

  FathallaRequestIds newIds() => FathallaRequestIds(
    request: _db.collection('requests').doc().id,
    delegate: _db.collection('delegates').doc().id,
  );

  /// While the website is in maintenance the rules refuse every staff write to
  /// `requests` (TAS-1150), from the app too.
  Future<bool> inMaintenance() async {
    final doc = await _db.doc('system_config/web_portal').get(_server);
    return doc.data()?['maintenance'] == true;
  }

  /// The company's type in the base chain; it sets the delegate price.
  Future<String?> companyType({required String org, required String co}) async {
    final type = (await _company(org, co).get()).data()?['type'];
    return type is String && type.isNotEmpty ? type : null;
  }

  /// Throws when the ID or the mobile already belongs to a delegate, or when
  /// that could not be checked.
  Future<void> checkDuplicate(
    FathallaPersonalInfo info,
    String companyUID,
  ) async {
    try {
      final data = await _duplicateCheck({
        'nationalId': info.cleanNationalId,
        'phoneNumber': info.cleanPhone,
        'companyUID': companyUID,
      });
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
      taken = await _codes.findTaken(codes, requestId: ids.request);
    } catch (e) {
      debugPrint('TAS-1190 receipt code check failed: $e');
      throw receiptCheckFailedFailure;
    }
    if (taken != null) throw receiptCodeUsedFailure;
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
    final company = _company(ctx.organizationUID, ctx.companyUID);
    final requestRef = company.collection('requests').doc(ids.request);
    // An earlier try whose answer was lost.
    if (await _saved(requestRef)) return true;
    await _refuseInMaintenance();
    await checkDuplicate(info, ctx.companyUID);
    final companyData = (await company.get(_server)).data();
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
    await _codes.reserve(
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
      _codes.release(codes, ids.request),
      for (final path in uploaded) _deleteQuietly(path),
    ]);

    final Map<FathallaPaper, String> urls;
    try {
      urls = await _upload(fresh, papers, ids.delegate, uploaded);
    } catch (e) {
      debugPrint('TAS-1190 upload failed: $e');
      await undo();
      throw submitFailure(
        kFathallaUploadFailed,
        'رفع الملفات ماكملش. اتأكد من النت وجرّب تاني.',
      );
    }

    final docs = fathallaCreateDocs(
      ctx: fresh,
      info: info,
      papers: papers,
      urls: urls,
      delegateUid: ids.delegate,
      requestUid: ids.request,
      now: Timestamp.now(),
    );
    final batch = _db.batch()
      ..set(company.collection('delegates').doc(ids.delegate), docs.delegate)
      ..set(requestRef, docs.request);
    try {
      await batch.commit().timeout(commitTimeout);
    } catch (e) {
      debugPrint('TAS-1190 request batch failed: $e');
      final bool saved;
      try {
        saved = await _saved(requestRef).timeout(const Duration(seconds: 15));
      } catch (_) {
        throw _unconfirmed;
      }
      if (saved) return false;
      // Timed out: the write is still queued on the phone and may land later,
      // so its codes and files must stay.
      if (e is TimeoutException) throw _unconfirmed;
      await undo();
      await _refuseInMaintenance();
      throw submitBatchFailure(e, 'الطلب ماتحفظش. جرّب تاني.');
    }
    return false;
  }

  /// Whether the server has [ref]. A read also shows this phone's own writes
  /// that are still queued; the rules may refuse those later, so they are not
  /// a saved request yet.
  Future<bool> _saved(DocumentReference<Map<String, dynamic>> ref) async {
    final snap = await ref.get(_server);
    if (!snap.exists) return false;
    if (snap.metadata.hasPendingWrites) throw _unconfirmed;
    return true;
  }

  static final _unconfirmed = submitFailure(
    kFathallaUnconfirmed,
    'النت قطع والطلب بيتبعت. جرّب «إرسال الطلب» تاني.',
  );

  Future<void> _refuseInMaintenance() async {
    if (await inMaintenance()) {
      throw submitFailure(
        kFathallaMaintenance,
        'فتح الله واقفة مؤقتاً للصيانة. مسودتك محفوظة، جرّب بعدين.',
      );
    }
  }

  Future<Map<FathallaPaper, String>> _upload(
    FathallaRequestContext ctx,
    FathallaPapers papers,
    String delegateUid,
    List<String> uploaded,
  ) async {
    final base =
        'organizations/${ctx.organizationUID}/companies/${ctx.companyUID}'
        '/delegates/$delegateUid';
    // A new name on every try: an earlier save that lands late keeps its files.
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final urls = <FathallaPaper, String>{};
    final jobs = papers.sentFiles.entries.map((entry) async {
      final MapEntry(key: paper, value: file) = entry;
      final ext = fathallaFileExtension(file.name);
      final prefix = file.secondOption ? 'cert_' : '';
      final path = '$base/${paper.key}/$prefix${paper.key}_$stamp.$ext';
      final url = await _store.upload(
        path,
        await file.file.readAsBytes(),
        ext == 'pdf'
            ? 'application/pdf'
            : 'image/${ext == 'jpg' ? 'jpeg' : ext}',
      );
      uploaded.add(path);
      urls[paper] = url;
    });
    // Waits for every file even when one fails, so `uploaded` is complete.
    await Future.wait(jobs);
    return urls;
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      await _store.delete(path);
    } catch (e) {
      debugPrint('TAS-1190 file not deleted: $e');
    }
  }
}
