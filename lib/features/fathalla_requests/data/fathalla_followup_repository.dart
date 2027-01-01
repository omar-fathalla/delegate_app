import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/data/base_chain.dart';
import 'package:delegate_app/features/admin/data/datasources/storage_upload_intent.dart';
import 'package:delegate_app/features/admin/domain/subscription_submit_failure.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_followup_docs.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_docs.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_repository.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_request.dart';
import 'package:flutter/foundation.dart';

/// Reasons of [SubscriptionSubmitFailure] that only the follow-up has.
///
/// The delegate already has a request the admin did not decide yet.
const kFathallaOpenRequest = 'fathalla_open_request';

/// The admin decided the request (or it was cancelled) in the meantime.
const kFathallaRequestClosed = 'fathalla_request_closed';

/// The callable refused the account: its token has no company role.
const kFathallaNoAccess = 'fathalla_no_access';

/// Somebody else already made the same change.
const kFathallaNothingNew = 'fathalla_nothing_new';

/// The save was sent but its answer did not come back.
const kFathallaFollowupUnconfirmed = 'fathalla_followup_unconfirmed';

typedef FathallaResubmit = Future<void> Function(Map<String, dynamic> data);
typedef FathallaUploadIntent =
    Future<StorageIntentResult> Function(String requestId, String companyUID);

/// TAS-1191: the company's requests at the base chain after the first one was
/// sent: the list, a fix and a second send, cancelling, and the requests on a
/// delegate that is already there. Same documents as the website's
/// delegate-request.service.ts; the admin decides from the website.
class FathallaFollowupRepository extends FathallaRequestRepository {
  FathallaFollowupRepository({
    super.firestore,
    super.files,
    super.duplicateCheck,
    super.commitTimeout,
    super.now,
    FathallaResubmit? resubmit,
    FathallaUploadIntent? uploadIntent,
  }) : _resubmit = resubmit ?? _callResubmit,
       _uploadIntent = uploadIntent ?? _callIntent;

  final FathallaResubmit _resubmit;
  final FathallaUploadIntent _uploadIntent;

  /// The tab shows the newest ones; older decided requests stay on the
  /// website.
  static const listLimit = 200;

  static Future<void> _callResubmit(Map<String, dynamic> data) =>
      FirebaseFunctions.instanceFor(
        region: 'us-central1',
      ).httpsCallable('resubmitCreateRequest').call<Object?>(data);

  static Future<StorageIntentResult> _callIntent(String id, String company) =>
      ensureStorageUploadIntentResult(
        folderId: id,
        companyUID: company,
        where: 'fathallaRequest',
      );

  Future<BaseChain?> baseChain() => loadBaseChain(db);

  CollectionReference<Map<String, dynamic>> _requests(String org, String co) =>
      companyRef(org, co).collection('requests');

  DocumentReference<Map<String, dynamic>> _delegateRef(
    String org,
    String co,
    String uid,
  ) => companyRef(org, co).collection('delegates').doc(uid);

  Stream<List<FathallaRequest>> watchRequests(String org, String co) =>
      _requests(org, co)
          .orderBy('updatedAt', descending: true)
          .limit(listLimit)
          .snapshots()
          .map(
            (s) => sortFathallaRequests([
              for (final d in s.docs) FathallaRequest(d.id, d.data()),
            ]),
          );

  /// How many requests wait for the supervisor.
  Stream<int> watchActionRequired(String org, String co) => _requests(org, co)
      .where('status', isEqualTo: FathallaRequestStatus.actionRequired.key)
      .snapshots()
      .map((s) => s.size);

  /// The delegate's base-chain copy, or null when it is not there.
  Future<Map<String, dynamic>?> delegateCopy(
    String org,
    String co,
    String uid,
  ) async => (await _delegateRef(
    org,
    co,
    uid,
  ).get(FathallaRequestRepository.fromServer)).data();

  /// The delegate's request the admin did not decide yet, or null.
  Future<FathallaRequest?> openRequest(
    String org,
    String co,
    String delegateUid, {
    String? except,
  }) async {
    final all = await _requests(org, co)
        .where('targetDelegateId', isEqualTo: delegateUid)
        .get(FathallaRequestRepository.fromServer);
    final open = [
      for (final d in all.docs)
        if (d.id != except) FathallaRequest(d.id, d.data()),
    ].where((r) => r.isOpen).toList();
    return open.isEmpty
        ? null
        : (open..sort((a, b) {
                final x = a.updatedAt ?? DateTime(9999);
                return (b.updatedAt ?? DateTime(9999)).compareTo(x);
              }))
              .first;
  }

  Future<T> _run<T>(Future<T> Function() job) async {
    try {
      return await job();
    } on SubscriptionSubmitFailure {
      rethrow;
    } catch (e, st) {
      throw unexpectedSubmitFailure(e, st);
    }
  }

  static final _unconfirmed = submitFailure(
    kFathallaFollowupUnconfirmed,
    'النت قطع وإحنا بنبعت. بص على الطلب في تاب «فتح الله» قبل ما تبعت تاني.',
  );
  static final _closed = submitFailure(
    kFathallaRequestClosed,
    'الطلب ده الأدمن خلّص فيه أو اتلغى. حدّث القايمة.',
  );

  static final _nothingNew = submitFailure(
    kFathallaNothingNew,
    'البيانات دي موجودة عند فتح الله خلاص.',
  );

  /// A new request is refused while another one of the same delegate is open:
  /// the website keeps one `pendingAction` per delegate.
  Future<Map<String, dynamic>> _delegateForNew(
    FathallaRequestContext ctx,
    String delegateUid,
  ) async {
    await refuseInMaintenance();
    final delegate = await delegateCopy(
      ctx.organizationUID,
      ctx.companyUID,
      delegateUid,
    );
    if (delegate == null) throw _closed;
    final open = await openRequest(
      ctx.organizationUID,
      ctx.companyUID,
      delegateUid,
    );
    if (open != null) {
      throw submitFailure(
        kFathallaOpenRequest,
        'فيه طلب مفتوح للمندوب ده. تابعه من «الطلبات»، تاب «فتح الله».',
      );
    }
    return delegate;
  }

  /// Suspend, activate, delete (with a [reason]) and a new card.
  Future<void> sendAction({
    required FathallaRequestContext ctx,
    required String delegateUid,
    required FathallaAction action,
    String reason = '',
  }) => _run(() async {
    final delegate = await _delegateForNew(ctx, delegateUid);
    final request = _requests(ctx.organizationUID, ctx.companyUID).doc();
    final batch = db.batch()
      ..set(request, {
        ...fathallaRequestHeader(
          ctx: ctx,
          requestUid: request.id,
          action: action,
          delegateUid: delegateUid,
          delegate: delegate,
        ),
        if (action == FathallaAction.delete && reason.trim().isNotEmpty)
          'reason': reason.trim(),
      })
      ..update(
        _delegateRef(ctx.organizationUID, ctx.companyUID, delegateUid),
        fathallaDelegateFlag(
          action: action,
          requestUid: request.id,
          staffUid: ctx.staffUid,
        ),
      );
    await commitRequest(
      batch,
      request,
      undo: () async {},
      unconfirmed: _unconfirmed,
    );
  });

  Map<String, dynamic> _codeOwner(
    FathallaRequestContext ctx,
    String delegateUid,
  ) => {
    'delegateUID': delegateUid,
    'companyUID': ctx.companyUID,
    'organizationUID': ctx.organizationUID,
    'companyName': fathallaName(ctx.companyName),
    'organizationName': fathallaName(ctx.organizationName),
    'reservedBy': ctx.staffUid,
  };

  /// Files of a request on an existing delegate wait on staging until the
  /// admin approves; the upload needs the company bound to the folder first.
  Future<String> _staging(String requestId, String companyUID) async {
    final intent = await _uploadIntent(requestId, companyUID);
    if (!intent.isOk) {
      throw SubscriptionSubmitFailure(
        storageUploadIntentArabicText(intent.reason!),
        reason: intent.reason!,
        problemCode: intent.problemCode,
      );
    }
    return 'staging/requests/$requestId';
  }

  Future<Map<FathallaPaper, String>> _stagePapers(
    String requestId,
    String companyUID,
    Map<FathallaPaper, FathallaPaperFile> files, {
    required List<String> uploaded,
    required Future<void> Function() undo,
  }) async {
    if (files.isEmpty) return const {};
    final String folder;
    try {
      folder = await _staging(requestId, companyUID);
    } catch (_) {
      await undo();
      rethrow;
    }
    return uploadPapers(folder, files, uploaded: uploaded, undo: undo);
  }

  /// Only a changed ID or mobile is checked, against everyone else.
  Future<void> _checkChangedIdentity(
    FathallaEditBase base,
    FathallaEdit edit,
    String companyUID,
    String delegateUid,
  ) async {
    final changed = fathallaChangedInfo(base, edit.info);
    final id = changed['nationalityID'];
    final phone = changed['phoneNumber'];
    if (id == null && phone == null) return;
    await checkIdentity({
      'nationalId': ?id,
      'phoneNumber': ?phone,
      'companyUID': companyUID,
      'excludeDelegateUid': delegateUid,
    });
  }

  /// Asks the admin to change the details or the papers of a delegate that is
  /// already in the base chain. [requestId] stays the same across retries;
  /// true when an earlier try had already saved it.
  Future<bool> sendUpdate({
    required FathallaRequestContext ctx,
    required String delegateUid,
    required FathallaEdit form,
    required String requestId,
  }) => _run(() async {
    final request = _requests(
      ctx.organizationUID,
      ctx.companyUID,
    ).doc(requestId);
    if (await savedOnServer(request, unconfirmed: _unconfirmed)) return true;
    final delegate = await _delegateForNew(ctx, delegateUid);
    final base = FathallaEditBase(delegate);
    final edit = fathallaEditOnto(form, base);
    if (!fathallaHasChanges(base, edit)) throw _nothingNew;
    await _checkChangedIdentity(base, edit, ctx.companyUID, delegateUid);
    final codes = fathallaChangedCodes(base, edit).values.toSet().toList();
    await codeRegistry.reserve(
      codes,
      requestId: requestId,
      owner: _codeOwner(ctx, delegateUid),
      delegateUid: delegateUid,
    );
    final uploaded = <String>[];
    Future<void> undo() => _undo(codes, requestId, uploaded);
    final urls = await _stagePapers(
      requestId,
      ctx.companyUID,
      edit.files,
      uploaded: uploaded,
      undo: undo,
    );
    final requested = fathallaRequestedData(base: base, edit: edit, urls: urls);
    final batch = db.batch()
      ..set(request, {
        ...fathallaRequestHeader(
          ctx: ctx,
          requestUid: requestId,
          action: FathallaAction.update,
          delegateUid: delegateUid,
          delegate: delegate,
        ),
        'requestedData': requested,
        'originalData': fathallaOriginalData(delegate),
        'patch': requested,
        'baseVersion': ?delegate['version'],
      })
      ..update(
        _delegateRef(ctx.organizationUID, ctx.companyUID, delegateUid),
        fathallaDelegateFlag(
          action: FathallaAction.update,
          requestUid: requestId,
          staffUid: ctx.staffUid,
        ),
      );
    await commitRequest(batch, request, undo: undo, unconfirmed: _unconfirmed);
    return false;
  });

  Future<void> _undo(
    List<String> codes,
    String requestId,
    List<String> uploaded,
  ) => Future.wait([
    codeRegistry.release(codes, requestId),
    for (final path in uploaded) deleteQuietly(path),
  ]);

  /// A replacement card needs the receipt of its fee. [requestId] stays the
  /// same across retries; true when an earlier try had already saved it.
  Future<bool> sendLostCard({
    required FathallaRequestContext ctx,
    required String delegateUid,
    required String code,
    required FathallaPaperFile receipt,
    required String requestId,
  }) => _run(() async {
    final request = _requests(
      ctx.organizationUID,
      ctx.companyUID,
    ).doc(requestId);
    if (await savedOnServer(request, unconfirmed: _unconfirmed)) return true;
    final delegate = await _delegateForNew(ctx, delegateUid);
    // Not the delegate's own older codes: a receipt pays once.
    await codeRegistry.reserve(
      [code],
      requestId: requestId,
      owner: _codeOwner(ctx, delegateUid),
    );
    final uploaded = <String>[];
    Future<void> undo() => _undo([code], requestId, uploaded);
    final url = await _stageLostReceipt(
      requestId,
      ctx.companyUID,
      receipt,
      uploaded,
      undo,
    );
    final batch = db.batch()
      ..set(request, {
        ...fathallaRequestHeader(
          ctx: ctx,
          requestUid: requestId,
          action: FathallaAction.lostCard,
          delegateUid: delegateUid,
          delegate: delegate,
        ),
        'isPrinted': false,
        'requestedData': {
          'lostIdReceiptUrl': url,
          'lostIdReceiptAmount': kFathallaLostCardFee,
          'lostIdReceiptCode': code,
        },
      });
    await commitRequest(batch, request, undo: undo, unconfirmed: _unconfirmed);
    return false;
  });

  Future<String> _stageLostReceipt(
    String requestId,
    String companyUID,
    FathallaPaperFile file,
    List<String> uploaded,
    Future<void> Function() undo,
  ) async {
    final String folder;
    try {
      folder = await _staging(requestId, companyUID);
    } catch (_) {
      await undo();
      rethrow;
    }
    return orUndoUpload(
      undo,
      () => uploadFile(folder, 'lostIdReceipt', file, uploaded),
    );
  }

  Future<FathallaRequest> _stillOpen(FathallaRequest r) async {
    await refuseInMaintenance();
    final now = await _requests(
      r.organizationUID,
      r.companyUID,
    ).doc(r.id).get(FathallaRequestRepository.fromServer);
    final fresh = FathallaRequest(r.id, now.data() ?? const {});
    if (!fresh.isOpen) throw _closed;
    return fresh;
  }

  /// What the edit screen starts from; throws when the request is closed.
  Future<FathallaEditBase> editBaseOf(FathallaRequest r) => _run(() async {
    final fresh = await _stillOpen(r);
    final delegate = await delegateCopy(
      r.organizationUID,
      r.companyUID,
      r.delegateUid,
    );
    if (delegate == null) throw _closed;
    return FathallaEditBase(
      delegate,
      r.action == FathallaAction.update ? fresh.requestedData : const {},
    );
  });

  /// Sends a create or an update request back to the admin after a fix.
  Future<void> resend({
    required FathallaRequestContext ctx,
    required FathallaRequest request,
    required FathallaEdit form,
  }) => _run(() async {
    final base = await editBaseOf(request);
    final edit = fathallaEditOnto(form, base);
    final delegateUid = request.delegateUid;
    await _checkChangedIdentity(base, edit, ctx.companyUID, delegateUid);
    final changed = fathallaChangedCodes(base, edit);
    final codes = changed.values.toSet().toList();
    await codeRegistry.reserve(
      codes,
      requestId: request.id,
      owner: _codeOwner(ctx, delegateUid),
      delegateUid: delegateUid,
    );
    final uploaded = <String>[];
    Future<void> undo() => _undo(codes, request.id, uploaded);
    // The numbers it no longer uses. One the delegate had before this request
    // is not reserved by it, so it stays.
    final used = {
      for (final p in FathallaPaper.values)
        if (p.hasCode) edit.codes[p] ?? base.code(p),
    };
    Future<void> landed() => codeRegistry.release([
      for (final p in changed.keys)
        if (base.code(p) case final old when old.isNotEmpty)
          if (!used.contains(old)) old,
    ], request.id);
    if (request.action == FathallaAction.create) {
      final urls = edit.files.isEmpty
          ? const <FathallaPaper, String>{}
          : await uploadPapers(
              _delegateRef(
                request.organizationUID,
                request.companyUID,
                delegateUid,
              ).path,
              edit.files,
              uploaded: uploaded,
              undo: undo,
            );
      await _callOrUndo(
        fathallaResubmitInput(
          request: request,
          base: base,
          edit: edit,
          urls: urls,
        ),
        undo: undo,
        landed: landed,
      );
    } else {
      final urls = await _stagePapers(
        request.id,
        request.companyUID,
        edit.files,
        uploaded: uploaded,
        undo: undo,
      );
      await _updateRequest(
        request,
        {
          'requestedData': fathallaRequestedData(
            base: base,
            edit: edit,
            urls: urls,
          ),
          'status': 'pending',
          'updatedAt': FieldValue.serverTimestamp(),
          'review': null,
          'rejectionReason': null,
        },
        undo: undo,
        landed: landed,
      );
    }
  });

  Future<void> resendLostCard({
    required FathallaRequestContext ctx,
    required FathallaRequest request,
    required String code,
    FathallaPaperFile? receipt,
  }) => _run(() async {
    final fresh = await _stillOpen(request);
    final old = fresh.requestedData['lostIdReceiptCode']?.toString() ?? '';
    final codes = [if (code != old) code];
    await codeRegistry.reserve(
      codes,
      requestId: request.id,
      owner: _codeOwner(ctx, request.delegateUid),
    );
    final uploaded = <String>[];
    Future<void> undo() => _undo(codes, request.id, uploaded);
    final url = receipt == null
        ? null
        : await _stageLostReceipt(
            request.id,
            request.companyUID,
            receipt,
            uploaded,
            undo,
          );
    await _updateRequest(
      request,
      {
        'status': 'pending',
        'rejectionReason': FieldValue.delete(),
        'requestedData.lostIdReceiptAmount': kFathallaLostCardFee,
        'requestedData.lostIdReceiptCode': code,
        'requestedData.lostIdReceiptUrl': ?url,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      undo: undo,
      landed: () => codeRegistry.release([
        if (code != old && old.isNotEmpty) old,
      ], request.id),
    );
  });

  /// Waits for [write], then runs [landed]. A write with no answer is still on
  /// its way: [landed] follows it whenever it arrives, and the send says it is
  /// not confirmed. [refused] runs when the late answer is a refusal.
  Future<void> _landed(
    Future<void> write,
    Future<void> Function() landed, {
    required Future<void> Function(Object error) refused,
  }) async {
    try {
      await write.timeout(commitTimeout);
    } on TimeoutException {
      unawaited(
        write
            .then((_) => landed(), onError: refused)
            .catchError((Object e) => debugPrint('TAS-1191 late write: $e')),
      );
      throw _unconfirmed;
    }
    await landed();
  }

  Future<void> _updateRequest(
    FathallaRequest r,
    Map<String, dynamic> data, {
    required Future<void> Function() undo,
    required Future<void> Function() landed,
  }) async {
    try {
      await _landed(
        _requests(r.organizationUID, r.companyUID).doc(r.id).update(data),
        landed,
        refused: (_) => undo(),
      );
    } on SubscriptionSubmitFailure {
      // Still queued on the phone: its codes and files must stay.
      rethrow;
    } catch (e) {
      debugPrint('TAS-1191 request update failed: $e');
      await undo();
      await refuseInMaintenance();
      throw submitBatchFailure(e, 'الطلب ماتحفظش. جرّب تاني.');
    }
  }

  Future<void> _callOrUndo(
    Map<String, dynamic> data, {
    required Future<void> Function() undo,
    required Future<void> Function() landed,
  }) async {
    try {
      await _landed(
        _resubmit(data),
        landed,
        refused: (e) async {
          if (e is FirebaseFunctionsException && !_mayHaveSaved(e)) {
            await undo();
          }
        },
      );
    } on FirebaseFunctionsException catch (e) {
      debugPrint('TAS-1191 resubmit failed: ${e.code} ${e.message}');
      if (_mayHaveSaved(e)) throw _unconfirmed;
      await undo();
      throw _resubmitFailure(e);
    }
  }

  /// An error that is no answer: the server may still have saved it.
  static bool _mayHaveSaved(FirebaseFunctionsException e) => const {
    'deadline-exceeded',
    'unavailable',
    'internal',
    'unknown',
  }.contains(e.code);

  static SubscriptionSubmitFailure _resubmitFailure(
    FirebaseFunctionsException e,
  ) {
    final details = e.details;
    if (details is Map && details['reason'] == 'portal-maintenance') {
      return submitFailure(
        kFathallaMaintenance,
        'فتح الله واقفة مؤقتاً للصيانة. جرّب بعدين.',
      );
    }
    return switch (e.code) {
      'permission-denied' || 'unauthenticated' => submitFailure(
        kFathallaNoAccess,
        'حسابك مالوش صلاحية على طلبات الشركة عند فتح الله.',
      ),
      'failed-precondition' || 'not-found' => _closed,
      _ => submitBatchFailure(e, 'الطلب ماتحفظش. جرّب تاني.'),
    };
  }

  /// Cancels an open request. A cancelled create request removes its pending
  /// delegate; any other one gives the delegate back its next open request.
  Future<void> cancel(FathallaRequest r, {required String staffUid}) =>
      _run(() async {
        final fresh = await _stillOpen(r);
        final delegateRef = _delegateRef(
          r.organizationUID,
          r.companyUID,
          r.delegateUid,
        );
        final delegate = r.delegateUid.isEmpty
            ? null
            : (await delegateRef.get(
                FathallaRequestRepository.fromServer,
              )).data();
        final now = FieldValue.serverTimestamp();
        final batch = db.batch()
          ..update(_requests(r.organizationUID, r.companyUID).doc(r.id), {
            'status': 'cancelled',
            'updatedAt': now,
            'ttlAt': Timestamp.fromDate(
              DateTime.now().add(const Duration(days: 14)),
            ),
          });
        if (delegate != null) {
          if (fresh.action == FathallaAction.create) {
            batch.delete(delegateRef);
          } else {
            final change = <String, dynamic>{
              'updatedAt': now,
              'updatedBy': staffUid,
              'pendingAction': null,
            };
            if (delegate['latestRequestId'] == r.id) {
              final next = await openRequest(
                r.organizationUID,
                r.companyUID,
                r.delegateUid,
                except: r.id,
              );
              change.addAll({
                'latestRequestId': next?.id,
                'hasPendingUpdate': next?.action == FathallaAction.update,
                'pendingAction': next?.action?.pendingAction,
              });
            }
            batch.update(delegateRef, change);
          }
        }
        try {
          await _landed(
            batch.commit(),
            () => codeRegistry.releaseAll(r.id),
            refused: (_) async {},
          );
        } on SubscriptionSubmitFailure {
          rethrow;
        } catch (e) {
          await refuseInMaintenance();
          throw submitBatchFailure(e, 'الطلب ماتلغاش. جرّب تاني.');
        }
      });
}
