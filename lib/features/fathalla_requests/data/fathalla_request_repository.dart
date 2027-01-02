import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/core/constants/cloud_functions.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/services/trusted_time_service.dart';
import 'package:delegate_app/features/admin/domain/services/delegate_duplicate.dart';
import 'package:delegate_app/features/admin/domain/subscription_submit_failure.dart';
import 'package:delegate_app/features/auth/domain/delegate_login_validator.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_receipt_codes.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_docs.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_request.dart';
import 'package:delegate_app/features/profile/data/delegate_chain_copies.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

/// Reasons of [SubscriptionSubmitFailure] that only this form has.
const kFathallaMaintenance = 'fathalla_maintenance';
const kFathallaCompanyMissing = 'fathalla_company_missing';
const kFathallaUploadFailed = 'fathalla_upload_failed';

/// The save was sent but its answer did not come back. Sending again is safe:
/// the same ids are used and [FathallaRequestRepository.submit] looks first.
const kFathallaUnconfirmed = 'fathalla_unconfirmed';

/// TAS-1193: why a delegate of the company's other chains cannot be sent to
/// the base chain now.
const kFathallaAlreadyThere = 'fathalla_already_there';
const kFathallaNotActive = 'fathalla_not_active';
const kFathallaBadNationalId = 'fathalla_bad_national_id';
const kFathallaBadPhone = 'fathalla_bad_phone';
const kFathallaJustRemoved = 'fathalla_just_removed';
const kFathallaOldAccount = 'fathalla_old_account';

/// TAS-1202: someone else of the company sent this delegate's papers while
/// this form was open.
const kFathallaSentByOther = 'fathalla_sent_by_other';

/// TAS-1193: a delegate who already works in the company, to be sent to the
/// base chain with the same uid.
class FathallaExistingDelegate {
  const FathallaExistingDelegate({
    required this.uid,
    required this.sourceOrg,
    required this.info,
  });

  final String uid;

  /// The chain of the active copy the details come from.
  final String sourceOrg;
  final FathallaPersonalInfo info;
}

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
/// (TAS-1190): duplicate check, receipt codes, files, then one write with the
/// pending delegate and the request. Failures are thrown as
/// [SubscriptionSubmitFailure].
class FathallaRequestRepository {
  FathallaRequestRepository({
    FirebaseFirestore? firestore,
    this._files,
    FathallaDuplicateCheck? duplicateCheck,
    this.commitTimeout = const Duration(seconds: 40),
    DateTime Function()? now,
  }) : db = firestore ?? FirebaseFirestore.instance,
       _duplicateCheck = duplicateCheck ?? _callDuplicate,
       _now = now ?? _trustedNow;

  @protected
  final FirebaseFirestore db;
  FathallaFileStore? _files;
  final FathallaDuplicateCheck _duplicateCheck;
  final Duration commitTimeout;
  final DateTime Function() _now;

  /// Not the phone's own clock: the wait after a removal depends on it.
  static DateTime _trustedNow() => sl.isRegistered<TrustedTimeService>()
      ? sl<TrustedTimeService>().now
      : DateTime.now();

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

  /// [delegate]: the uid of a delegate who already works in the company.
  FathallaRequestIds newIds({String? delegate}) => FathallaRequestIds(
    request: db.collection('requests').doc().id,
    delegate: delegate ?? db.collection('delegates').doc().id,
  );

  /// TAS-1193: the delegate [uid] as the papers form starts from it, or a
  /// [SubscriptionSubmitFailure] with the reason it cannot be sent to [org]
  /// now. [sourceOrg] is the chain whose copy the caller looks at; another
  /// active one is used when that copy is not active. All from the server.
  Future<FathallaExistingDelegate> existingDelegate({
    required String org,
    required String co,
    required String uid,
    required String sourceOrg,
  }) async {
    final company = companyRef(org, co);
    final [own, companyDoc] = await Future.wait([
      company.collection('delegates').doc(uid).get(fromServer),
      company.get(fromServer),
    ]);
    if (own.exists) {
      throw submitFailure(kFathallaAlreadyThere, 'المندوب موجود في فتح الله.');
    }
    if (!companyDoc.exists) throw _companyMissing;
    final requests = await company
        .collection('requests')
        .where('targetDelegateId', isEqualTo: uid)
        .get(fromServer);
    final now = _now();
    if (requests.docs.any(
      (d) => FathallaRequest(d.id, d.data()).removedCopyJustNow(now),
    )) {
      throw submitFailure(
        kFathallaJustRemoved,
        'المندوب لسه متشال من فتح الله. جرّب بعد 10 دقايق.',
      );
    }
    final copy = await _activeCopy(org, co, uid, sourceOrg);
    if (copy == null) {
      throw submitFailure(
        kFathallaNotActive,
        'المندوب مش نشط في سلاسل الشركة.',
      );
    }
    final info = fathallaInfoOfGeneral(copy.data()!);
    if (!isPlausibleNewDelegateId(info.nationalId)) {
      throw submitFailure(
        kFathallaBadNationalId,
        'الرقم القومي المسجل للمندوب مش صحيح.',
      );
    }
    if (!isDelegateMobile(info.phone)) {
      throw submitFailure(
        kFathallaBadPhone,
        'رقم الموبايل المسجل للمندوب مش صحيح.',
      );
    }
    return FathallaExistingDelegate(
      uid: uid,
      sourceOrg: copy.reference.path.split('/')[1],
      info: info,
    );
  }

  Future<DocumentSnapshot<Map<String, dynamic>>?> _activeCopy(
    String org,
    String co,
    String uid,
    String sourceOrg,
  ) async {
    bool active(DocumentSnapshot<Map<String, dynamic>> d) => const {
      'active',
      'approved',
    }.contains(d.data()?['status']?.toString().trim().toLowerCase());
    if (sourceOrg.isNotEmpty && sourceOrg != org) {
      final copy = await companyRef(
        sourceOrg,
        co,
      ).collection('delegates').doc(uid).get(fromServer);
      if (active(copy)) return copy;
    }
    final all = await findDelegateChainCopies(db, companyUID: co, uid: uid);
    return all
        .where((d) => d.reference.path.split('/')[1] != org && active(d))
        .firstOrNull;
  }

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
  /// [existing]: the delegate's own uid, whose records do not count.
  Future<void> checkDuplicate(
    FathallaPersonalInfo info,
    String companyUID, {
    String? existing,
  }) async {
    try {
      await checkIdentity({
        'nationalId': info.cleanNationalId,
        'phoneNumber': info.cleanPhone,
        'companyUID': companyUID,
        'excludeDelegateUid': ?existing,
      });
    } on SubscriptionSubmitFailure catch (f) {
      // The same person is in this company under another id: an old
      // registration, or a second account.
      if (existing != null &&
          (f.reason == kSubmitDuplicateSameCompany ||
              f.reason == kSubmitDuplicatePhoneSameCompany)) {
        throw submitFailure(
          kFathallaOldAccount,
          'بيانات المندوب متسجلة مرتين في الشركة. كلّم الدعم الفني.',
        );
      }
      rethrow;
    }
  }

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
  /// changed on the form since then is not in it. [existing]: a delegate who
  /// already works in the company (TAS-1193); [ids] then holds its uid.
  Future<bool> submit({
    required FathallaRequestContext ctx,
    required FathallaPersonalInfo info,
    required FathallaPapers papers,
    required FathallaRequestIds ids,
    FathallaExistingDelegate? existing,
  }) async {
    assert(existing == null || existing.uid == ids.delegate);
    try {
      return await _submit(
        ctx: ctx,
        info: info,
        papers: papers,
        ids: ids,
        existing: existing,
      );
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
    required FathallaExistingDelegate? existing,
  }) async {
    final company = companyRef(ctx.organizationUID, ctx.companyUID);
    final requestRef = company.collection('requests').doc(ids.request);
    // An earlier try whose answer was lost.
    if (await savedOnServer(requestRef)) return true;
    await refuseInMaintenance();
    if (existing != null) {
      // As it is now: the form may be a draft from days ago.
      final FathallaExistingDelegate now;
      try {
        now = await existingDelegate(
          org: ctx.organizationUID,
          co: ctx.companyUID,
          uid: existing.uid,
          sourceOrg: existing.sourceOrg,
        );
      } on SubscriptionSubmitFailure catch (f) {
        // The form opens only while there is no copy.
        if (f.reason != kFathallaAlreadyThere) rethrow;
        // An earlier try of this form may still hold its codes.
        await codeRegistry.releaseAll(ids.request);
        throw _sentByOther;
      }
      info = info.withIdentityOf(now.info);
      // Nobody is billed for a delegate registered from the app, so «يخصم من
      // الشركة» would charge no one (TAS-1193).
      papers = papers.copyWith(deductedFromCompany: false);
    }
    await checkDuplicate(info, ctx.companyUID, existing: existing?.uid);
    final companyData = (await company.get(fromServer)).data();
    if (companyData == null) throw _companyMissing;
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
      existing: existing != null,
    );
    final copyRef = company.collection('delegates').doc(ids.delegate);
    if (existing == null) {
      final batch = db.batch()
        ..set(copyRef, docs.delegate)
        ..set(requestRef, docs.request);
      await commitRequest(batch, requestRef, undo: undo);
      return false;
    }
    // TAS-1202: two people of the company may send the same delegate at once.
    // The copy is looked for and written in one step, so only one gets in.
    await _confirmWrite(
      () => db.runTransaction((tx) async {
        if ((await tx.get(copyRef)).exists) throw _sentByOther;
        tx
          ..set(copyRef, docs.delegate)
          ..set(requestRef, docs.request);
      }, timeout: commitTimeout),
      requestRef,
      undo: undo,
      onlyCopy: copyRef,
    );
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
  }) => _confirmWrite(
    batch.commit,
    request,
    undo: undo,
    unconfirmed: unconfirmed,
  );

  /// [onlyCopy]: the delegate [write] creates only while it is missing.
  Future<void> _confirmWrite(
    Future<void> Function() write,
    DocumentReference<Map<String, dynamic>> request, {
    required Future<void> Function() undo,
    SubscriptionSubmitFailure? unconfirmed,
    DocumentReference<Map<String, dynamic>>? onlyCopy,
  }) async {
    try {
      await write().timeout(commitTimeout);
    } catch (e) {
      debugPrint('TAS-1190 request write failed: $e');
      final bool saved;
      var sentByOther = false;
      try {
        // Asked first: a transaction that landed without an answer runs again
        // and finds its own copy.
        saved = await savedOnServer(
          request,
        ).timeout(const Duration(seconds: 15));
        // The one who lost the race may get `permission-denied`: the rules see
        // the winner's copy before the transaction does.
        if (!saved && onlyCopy != null) {
          sentByOther =
              (await onlyCopy
                      .get(fromServer)
                      .timeout(const Duration(seconds: 15)))
                  .exists;
        }
      } catch (_) {
        throw unconfirmed ?? _unconfirmed;
      }
      if (saved) return;
      if (sentByOther) {
        await undo();
        throw _sentByOther;
      }
      // Timed out: the write may still land (a batch stays queued on the
      // phone), so its codes and files must stay.
      if (e is TimeoutException ||
          (onlyCopy != null &&
              e is FirebaseException &&
              e.code == 'deadline-exceeded')) {
        throw unconfirmed ?? _unconfirmed;
      }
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

  static final _companyMissing = submitFailure(
    kFathallaCompanyMissing,
    'شركتك مش مسجلة في فتح الله.',
  );

  static final _sentByOther = submitFailure(
    kFathallaSentByOther,
    'مشرف تاني من شركتك بعت ورق المندوب ده لفتح الله قبلك. مسودتك محفوظة.',
  );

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
    // Micro: two senders of one delegate share the folder, and the one who is
    // refused deletes their own files (TAS-1202).
    final stamp = DateTime.now().microsecondsSinceEpoch;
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
