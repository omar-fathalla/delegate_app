/**
 * Callable privilegedReuploadDelegateDocument — SA / technical support
 * approved document replace + pending doc review server-side (Mohamed 2026-11-15).
 *
 * Deploy: functions:tashil-mobile-notifications:privilegedReuploadDelegateDocument
 */
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import {getStorage} from "firebase-admin/storage";
import * as functions from "firebase-functions/v1";
import {holdsMode} from "./holds";
import {periodCodeAt} from "./billing_cycle";
import {
  idReviewCtx,
  planIdReviewRestore,
  readIdReviewBillingTx,
  restoreDelegateFields,
  writeIdReviewRestoreSideTx,
} from "./id_review_restore";
import {
  applyPrivilegedDocumentReview,
  decidePrivilegedDocReupload,
  isKnownSupervisorReuploadDocType,
  mergePrivilegedReuploadedDocument,
  resolveReuploadObject,
} from "./privileged_delegate_doc_reupload_logic";
import {refFieldsForDocType} from "./delegate_doc_ref_fields";
import {claimBackedCaller} from "./staff_claims";
import {OPEN_DOC_REUPLOAD_FIELD, PROPOSED_ID_REJECTED, hasProposedId} from "./doc_reupload_request_logic";
import {
  clearProposedIdFields,
  closeFieldsFor,
  documentsPatch,
  notifyDocReuploadRejectedSafe,
  readDelegateCopiesTx,
  readOpenDocReuploadTx,
  releaseDocReuploadLockTx,
  reviewCopyDocuments,
  withoutProposedId,
} from "./doc_reupload_request";
import {documentKeyForDocType, idReviewRestoresActive} from "./supervisor_delegate_doc_reupload_logic";

const opts = {timeoutSeconds: 60, memory: "256MB" as const};

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

function storageErrorMessage(reason: string): string {
  switch (reason) {
    case "invalid_image_url":
    case "invalid_storage_url":
      return "رابط المستند غير صالح أو غير مسموح.";
    case "wrong_delegate_folder":
    case "path_traversal":
    case "invalid_storage_path":
    case "url_path_mismatch":
      return "مسار الملف لا يخص هذا المندوب.";
    case "wrong_bucket":
      return "رابط المستند من خارج تخزين التطبيق.";
    case "object_not_found":
      return "الملف غير موجود في التخزين. أعد الرفع ثم حاول مرة أخرى.";
    case "storage_check_failed":
      return "تعذر التحقق من ملف المستند. حاول مرة أخرى.";
    default:
      return "تعذر التحقق من ملف المستند.";
  }
}

/**
 * TAS-902: every refusal keeps its Arabic sentence (old app builds show it)
 * and carries `details.reason`, a fixed code the app maps to the person's
 * language. Reason names reuse the supervisor callable's where the meaning
 * is the same, else the internal decision / review / storage reason.
 */
export function refusal(
  code: functions.https.FunctionsErrorCode,
  message: string,
  reason: string,
): functions.https.HttpsError {
  return new functions.https.HttpsError(code, message, {reason});
}

async function loadCaller(uid: string, token: unknown) {
  const snap = await getFirestore().collection("users").doc(uid).get();
  if (!snap.exists) {
    throw refusal("permission-denied", "تعذر التحقق من صلاحيات المستخدم.", "caller_not_found");
  }
  // TAS-23: role and scope from the token claims, not the users doc.
  const d = claimBackedCaller(snap.data(), token);
  return {uid, role: d.role};
}

async function assertStorageObjectExists(objectPath: string) {
  const bucket = getStorage().bucket();
  const file = bucket.file(objectPath);
  try {
    await file.getMetadata();
  } catch {
    // TAS-913: a Storage / IAM outage on the fallback check is a temporary
    // failure the person can retry, not a raw `internal` with no reason.
    let exists: boolean;
    try {
      [exists] = await file.exists();
    } catch (e) {
      functions.logger.warn("privilegedReupload: storage check failed", {
        objectPath,
        error: e instanceof Error ? e.message : String(e),
      });
      throw refusal("unavailable", storageErrorMessage("storage_check_failed"), "storage_check_failed");
    }
    if (!exists) {
      throw refusal("failed-precondition", storageErrorMessage("object_not_found"), "object_not_found");
    }
  }
}

export const privilegedReuploadDelegateDocument = functions
  .region("us-central1")
  .runWith(opts)
  .https.onCall(async (data, ctx) => {
    if (!ctx.auth || ctx.auth.token.firebase?.sign_in_provider === "anonymous") {
      throw refusal("unauthenticated", "يجب تسجيل الدخول أولاً.", "sign_in_required");
    }
    const p = (data && typeof data === "object" ? data : {}) as Record<string, unknown>;
    const delegateUid = str(p.uid);
    const organizationUID = str(p.organizationUID);
    const companyUID = str(p.companyUID);
    const docType = str(p.docType);
    const reviewMode = typeof p.approve === "boolean";
    const newUrl = str(p.newUrl);
    // TAS-331: the Storage path of the uploaded file (new clients).
    const newPath = str(p.newPath);
    if (!delegateUid || !organizationUID || !companyUID || !docType) {
      throw refusal("invalid-argument", "بيانات الطلب غير مكتملة.", "missing_fields");
    }
    if (!isKnownSupervisorReuploadDocType(docType)) {
      throw refusal("invalid-argument", "نوع المستند غير مدعوم.", "unknown_doc_type");
    }
    if (!reviewMode && !newUrl && !newPath) {
      throw refusal("invalid-argument", "بيانات الطلب غير مكتملة.", "missing_fields");
    }

    const caller = await loadCaller(ctx.auth.uid, ctx.auth.token);
    const db = getFirestore();
    const delegateRef = db
      .collection("organizations")
      .doc(organizationUID)
      .collection("companies")
      .doc(companyUID)
      .collection("delegates")
      .doc(delegateUid);
    const snap = await delegateRef.get();
    if (!snap.exists) {
      throw refusal("not-found", "لم يتم العثور على المندوب.", "delegate_not_found");
    }
    const delegateData = snap.data() || {};
    const decision = decidePrivilegedDocReupload(
      caller,
      {
        delegateUid,
        organizationUID: str(delegateData.organizationUID ?? delegateData.organizationId),
        companyUID: str(delegateData.companyUID ?? delegateData.companyId),
        status: delegateData.status,
      },
      {organizationUID, companyUID},
    );
    if (!decision.ok) {
      const msg = decision.reason === "caller_not_privileged_staff"
        ? "ليس لديك صلاحية استبدال مستندات المناديب."
        : decision.reason === "out_of_scope"
          ? "المندوب خارج نطاق الشركة أو المؤسسة المحددة."
          : "لا يمكن تعديل مستندات هذا المندوب.";
      throw refusal("permission-denied", msg, decision.reason);
    }

    const at = new Date().toISOString();
    const reqRef = db.collection("delegate_requests").doc(delegateUid);
    // TAS-608: every restore of a supervisor_id_reupload delegate re-reads the
    // period's reset in its transaction; a web delegate the reset skipped
    // while it was pending comes back held (billing_cycle_reset) until it pays.
    const periodCode = periodCodeAt(new Date());
    const mode = holdsMode();
    const planRestore = async (
      tx: FirebaseFirestore.Transaction,
      cur: Record<string, unknown>,
      documents: unknown,
      reqSnap: FirebaseFirestore.DocumentSnapshot,
    ) => {
      const read = await readIdReviewBillingTx(tx, db, delegateRef.path, cur, periodCode, reqSnap);
      const plan = planIdReviewRestore(cur, documents,
        idReviewCtx(delegateRef.path, periodCode, read, mode, caller.uid, at));
      return plan ? {plan, read} : null;
    };

    // TAS-534 review (3): the delegate, its open doc_reupload request and the
    // activation request are read and written in one transaction, so a
    // supervisor upload in between is neither lost from `documents` nor left
    // outside any queue when the request closes.
    const freshDelegate = async (tx: FirebaseFirestore.Transaction) => {
      const fresh = await tx.get(delegateRef);
      if (!fresh.exists) {
        throw refusal("not-found", "لم يتم العثور على المندوب.", "delegate_not_found");
      }
      const cur = fresh.data() || {};
      const again = decidePrivilegedDocReupload(
        caller,
        {
          delegateUid,
          organizationUID: str(cur.organizationUID ?? cur.organizationId),
          companyUID: str(cur.companyUID ?? cur.companyId),
          status: cur.status,
        },
        {organizationUID, companyUID},
      );
      if (!again.ok) {
        throw refusal("permission-denied", "لا يمكن تعديل مستندات هذا المندوب.", again.reason);
      }
      return cur;
    };

    if (reviewMode) {
      const approve = p.approve as boolean;
      const rejectionReason = str(p.rejectionReason);
      if (!approve && !rejectionReason) {
        throw refusal("invalid-argument", "سبب الرفض مطلوب.", "rejection_reason_required");
      }
      const out = await db.runTransaction(async (tx) => {
        const cur = await freshDelegate(tx);
        const state = await readOpenDocReuploadTx(tx, db, delegateUid);
        const open = state.open;
        const reqSnap = await tx.get(reqRef);
        // TAS-543: the review reaches every copy of the delegate.
        const copies = (await readDelegateCopiesTx(tx, db, await tx.get(delegateRef), delegateUid, companyUID))
          .slice(1);
        const docKey = documentKeyForDocType(docType);
        // TAS-543: an ID card the delegate wrote itself waits on the request
        // (the copies still show the old one): this review applies or drops it.
        const proposed = !!open && docKey === "nationalityId" && hasProposedId(open.data);
        const reason = rejectionReason || undefined;
        const viaProposal = proposed ?
          reviewCopyDocuments(cur.documents, open.data, approve, caller.uid, reason, at, docKey) : null;
        const review: ReturnType<typeof applyPrivilegedDocumentReview> = viaProposal ?
          {ok: true, documents: viaProposal.documents as Record<string, unknown>[]} :
          applyPrivilegedDocumentReview(cur.documents, docType, approve, caller.uid, reason, at);
        const proposedTop = viaProposal ? viaProposal.top : {};
        if (!review.ok) {
          const reviewMsg = review.reason === "not_found"
            ? "لم يتم العثور على المستند."
            : review.reason === "already_approved"
              ? "هذا المستند معتمد مسبقاً."
              : "لا يمكن مراجعة هذا المستند في حالته الحالية.";
          const code = review.reason === "not_found" ? "not-found" : "failed-precondition";
          throw refusal(code, reviewMsg, review.reason === "not_found" ? "doc_not_found" : review.reason);
        }
        // TAS-373: approving the ID card a supervisor replaced restores the
        // delegate; a rejection leaves it pending with its reason.
        // TAS-543: only a delegate pending for that card is restored.
        const restore = approve && idReviewRestoresActive(cur, review.documents) ?
          await planRestore(tx, cur, review.documents, reqSnap) : null;
        // TAS-534: the review closes the delegate's open doc_reupload request
        // once none of its documents is pending any more.
        const openAfter = open && proposed ? withoutProposedId(open.data, !approve) : open?.data;
        const close = open && openAfter ? closeFieldsFor(openAfter, review.documents, caller.uid, at, reason) : null;
        tx.update(delegateRef, {
          documents: review.documents,
          ...proposedTop,
          ...(restore ? restoreDelegateFields(restore.plan) : {}),
          ...(cur[OPEN_DOC_REUPLOAD_FIELD] !== undefined ? {[OPEN_DOC_REUPLOAD_FIELD]: FieldValue.delete()} : {}),
          updatedAt: FieldValue.serverTimestamp(),
        });
        for (const c of copies) {
          const other = c.data() || {};
          const r = reviewCopyDocuments(other.documents, open && proposed ? open.data : {docKeys: [docKey]},
            approve, caller.uid, reason, at, docKey);
          tx.update(c.ref, {...documentsPatch(r.documents), ...r.top, updatedAt: FieldValue.serverTimestamp()});
        }
        if (restore) writeIdReviewRestoreSideTx(tx, db, delegateRef, cur, restore.plan, restore.read);
        if (open && close) {
          tx.set(open.ref, {...close, ...(proposed ? clearProposedIdFields() : {})}, {merge: true});
          releaseDocReuploadLockTx(tx, state, open.ref.id);
        } else if (open && proposed) {
          // Other documents of the request still wait: drop only the proposal.
          tx.set(open.ref, {
            ...clearProposedIdFields(),
            ...(approve ? {} : {[PROPOSED_ID_REJECTED]: true}),
            updatedAt: FieldValue.serverTimestamp(),
          }, {merge: true});
        }
        if (reqSnap.exists) {
          const reqReview = applyPrivilegedDocumentReview(
            reqSnap.data()?.documents,
            docType,
            approve,
            caller.uid,
            rejectionReason || undefined,
            at,
          );
          if (reqReview.ok) {
            tx.set(reqRef, {
              documents: reqReview.documents,
              updatedAt: FieldValue.serverTimestamp(),
            }, {merge: true});
          }
        }
        const rejected = open && close && close.status === "rejected" ?
          {requestId: open.ref.id, req: open.data} : null;
        return {restore: restore ? restore.plan.status : null, rejected};
      });
      if (out.rejected) {
        await notifyDocReuploadRejectedSafe(db, out.rejected.requestId, out.rejected.req, rejectionReason);
      }
      return {
        ok: true,
        documentStatus: approve ? "approved" : "rejected",
        ...(out.restore ? {delegateStatus: out.restore} : {}),
      };
    }

    const defaultBucket = getStorage().bucket().name;
    const resolved = resolveReuploadObject(
      newUrl,
      newPath,
      delegateUid,
      defaultBucket,
    );
    if (!resolved.ok) {
      throw refusal("invalid-argument", storageErrorMessage(resolved.reason), resolved.reason);
    }
    await assertStorageObjectExists(resolved.objectPath);

    const refFields = refFieldsForDocType(docType, newUrl, newPath);
    const restore = await db.runTransaction(async (tx) => {
      const cur = await freshDelegate(tx);
      const state = await readOpenDocReuploadTx(tx, db, delegateUid);
      const open = state.open;
      const reqSnap = await tx.get(reqRef);
      // TAS-543: the other copies of the delegate get the same approved file,
      // so closing the request leaves no copy pending without a request.
      const copies = (await readDelegateCopiesTx(tx, db, await tx.get(delegateRef), delegateUid, companyUID))
        .slice(1);
      const documents = mergePrivilegedReuploadedDocument(
        cur.documents,
        docType,
        newUrl,
        at,
        caller.uid,
        newPath,
      );
      // TAS-534 (Grok 3a; user decision 30 Nov, TAS-607): a privileged upload
      // of the ID card is approved at once, so it restores a delegate waiting
      // for that review, and it closes the open doc_reupload request when
      // nothing else is pending.
      const restoreNow = idReviewRestoresActive(cur, documents) ?
        await planRestore(tx, cur, documents, reqSnap) : null;
      // TAS-543: a new ID card from the super admin replaces a proposed one.
      const dropProposal = !!open && documentKeyForDocType(docType) === "nationalityId" && hasProposedId(open.data);
      const openAfter = open && dropProposal ? withoutProposedId(open.data, false) : open?.data;
      const close = open && openAfter ? closeFieldsFor(openAfter, documents, caller.uid, at) : null;
      tx.update(delegateRef, {
        ...refFields,
        documents,
        ...(restoreNow ? restoreDelegateFields(restoreNow.plan) : {}),
        ...(cur[OPEN_DOC_REUPLOAD_FIELD] !== undefined ? {[OPEN_DOC_REUPLOAD_FIELD]: FieldValue.delete()} : {}),
        updatedAt: FieldValue.serverTimestamp(),
      });
      for (const c of copies) {
        const otherDocs = mergePrivilegedReuploadedDocument(
          c.data()?.documents, docType, newUrl, at, caller.uid, newPath);
        tx.update(c.ref, {...refFields, documents: otherDocs, updatedAt: FieldValue.serverTimestamp()});
      }
      if (restoreNow) writeIdReviewRestoreSideTx(tx, db, delegateRef, cur, restoreNow.plan, restoreNow.read);
      if (open && (close || dropProposal)) {
        tx.set(open.ref, {
          ...(close || {updatedAt: FieldValue.serverTimestamp()}),
          ...(dropProposal ? clearProposedIdFields() : {}),
        }, {merge: true});
      }
      if (open && close) releaseDocReuploadLockTx(tx, state, open.ref.id);
      if (reqSnap.exists) {
        const reqDocs = mergePrivilegedReuploadedDocument(
          reqSnap.data()?.documents,
          docType,
          newUrl,
          at,
          caller.uid,
          newPath,
        );
        tx.set(
          reqRef,
          {
            ...refFields,
            documents: reqDocs,
            updatedAt: FieldValue.serverTimestamp(),
          },
          {merge: true},
        );
      }
      if (docType === "personalPhoto") {
        tx.set(
          db.collection("users").doc(delegateUid),
          {
            photoURL: newUrl,
            profileImageUrl: newUrl,
            profileImagePath: newPath || FieldValue.delete(),
            updatedAt: FieldValue.serverTimestamp(),
          },
          {merge: true},
        );
      }
      return restoreNow ? restoreNow.plan.status : null;
    });

    return {ok: true, documentStatus: "approved", ...(restore ? {delegateStatus: restore} : {})};
  });