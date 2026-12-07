/**
 * TAS-534: the `doc_reupload` delegate request (Firestore side).
 *
 * - notifyDocReupload: one alert per super admin / technical support per
 *   request (fixed id + create()).
 * - openDocReuploadRequest / closeFieldsFor: used by the supervisor and the
 *   privileged re-upload callables.
 * - reviewDocReuploadRequest (callable): the super admin or technical support
 *   approves or rejects every pending document of the request at once, from
 *   the requests page. Approving the ID card restores the delegate (same rule
 *   as the review mode of privilegedReuploadDelegateDocument).
 * - remindPendingDocReuploads (hourly): a request still pending after 24 hours
 *   reminds the same recipients once.
 *
 * Deploy (named only, tashil-dev first; rules before functions):
 *   functions:tashil-mobile-notifications:reviewDocReuploadRequest
 *   functions:tashil-mobile-notifications:remindPendingDocReuploads
 */
import * as admin from "firebase-admin";
import * as functions from "firebase-functions/v1";
import {FieldValue} from "firebase-admin/firestore";
import {
  DOC_REUPLOAD_ALERT_TYPE,
  DOC_REUPLOAD_REJECTED_ALERT_TYPE,
  OPEN_DOC_REUPLOAD_FIELD,
  docReuploadAlertId,
  docReuploadAlertText,
  docReuploadRejectedAlertId,
  docReuploadRejectedAlertText,
  docReuploadOutcome,
  docReuploadOverdue,
  docTypeForKey,
  isDocReuploadRequest,
  pendingDocKeys,
} from "./doc_reupload_request_logic";
import {
  PRIVILEGED_ALERT_ROLE_VALUES,
  isReviewerRole,
  privilegedAlertDoc,
  uniqueRecipientIds,
} from "./delegate_profile_edit_logic";
import {applyPrivilegedDocumentReview} from "./privileged_delegate_doc_reupload_logic";
import {holdsMode} from "./holds";
import {periodCodeAt} from "./billing_cycle";
import {
  idReviewCtx,
  planIdReviewRestore,
  readIdReviewBillingTx,
  restoreDelegateFields,
  writeIdReviewRestoreSideTx,
} from "./id_review_restore";
import {claimBackedCaller} from "./staff_claims";

if (admin.apps.length === 0) admin.initializeApp();

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

async function privilegedRecipients(db: FirebaseFirestore.Firestore): Promise<string[]> {
  const users = await db.collection("users").where("role", "in", [...PRIVILEGED_ALERT_ROLE_VALUES]).get();
  return uniqueRecipientIds(users.docs.map((d) => d.id));
}

/** Alerts for one request. Already-sent alerts (same id) are skipped. */
export async function notifyDocReupload(
  db: FirebaseFirestore.Firestore,
  opts: {
    kind: "new" | "reminder";
    requestId: string;
    req: Record<string, unknown>;
  },
): Promise<number> {
  let recipients: string[];
  try {
    recipients = await privilegedRecipients(db);
  } catch (err) {
    functions.logger.warn("doc_reupload: privileged user query failed", {err: String(err)});
    // TAS-534 review (5): a reminder must not be marked sent when nobody got
    // it, so the reminder run sees the failure and retries next hour.
    if (opts.kind === "reminder") throw err;
    return 0;
  }
  const r = opts.req;
  const docKeys = Array.isArray(r.docKeys) ? r.docKeys.filter((k): k is string => typeof k === "string") : [];
  const text = docReuploadAlertText({
    kind: opts.kind,
    delegateName: str(r.fullName),
    docKeys,
    supervisorName: str(r.supervisorName),
  });
  let sent = 0;
  for (const recipientUid of recipients) {
    try {
      await db.collection("notifications").doc(docReuploadAlertId(opts.requestId, recipientUid, opts.kind)).create({
        ...privilegedAlertDoc({
          recipientUid,
          title: text.title,
          body: text.body,
          type: DOC_REUPLOAD_ALERT_TYPE,
          senderName: str(r.supervisorName),
          senderRole: "supervisor",
          companyUID: str(r.companyUID),
          organizationUID: str(r.organizationUID),
          requestId: opts.requestId,
          targetDelegateUid: str(r.existingDelegateUid),
        }),
        createdAt: FieldValue.serverTimestamp(),
      });
      sent++;
    } catch (e) {
      // ALREADY_EXISTS: this recipient already has the alert.
      if ((e as {code?: number}).code !== 6) throw e;
    }
  }
  return sent;
}

/**
 * TAS-534 review (4): one alert to the supervisor who sent a request that was
 * rejected. Read like every supervisor alert (delegateUid = the supervisor,
 * company-scoped). Never fails the review that closed the request.
 */
export async function notifyDocReuploadRejectedSafe(
  db: FirebaseFirestore.Firestore,
  requestId: string,
  req: Record<string, unknown>,
  reason: string,
): Promise<boolean> {
  const supervisorUid = str(req.supervisorUid);
  if (!supervisorUid) return false;
  const docKeys = Array.isArray(req.docKeys) ? req.docKeys.filter((k): k is string => typeof k === "string") : [];
  const text = docReuploadRejectedAlertText({delegateName: str(req.fullName), docKeys, reason});
  try {
    await db.collection("notifications").doc(docReuploadRejectedAlertId(requestId)).create({
      delegateUid: supervisorUid,
      title: text.title,
      body: text.body,
      type: DOC_REUPLOAD_REJECTED_ALERT_TYPE,
      senderRole: "superAdmin",
      companyUID: str(req.companyUID),
      companyId: str(req.companyUID),
      organizationId: str(req.organizationUID),
      requestId,
      targetDelegateUid: str(req.existingDelegateUid),
      isRead: false,
      createdAt: FieldValue.serverTimestamp(),
    });
    return true;
  } catch (e) {
    if ((e as {code?: number}).code === 6) return false; // already sent
    functions.logger.error("doc_reupload rejected alert failed", {requestId, err: String(e)});
    return false;
  }
}

/**
 * The delegate's open doc_reupload request (read with [get]: a transaction's
 * get, or a plain ref.get()); null when none is pending.
 */
export async function readOpenDocReupload(
  get: (ref: FirebaseFirestore.DocumentReference) => Promise<FirebaseFirestore.DocumentSnapshot>,
  db: FirebaseFirestore.Firestore,
  delegateData: Record<string, unknown>,
): Promise<{ref: FirebaseFirestore.DocumentReference; data: Record<string, unknown>} | null> {
  const id = str(delegateData[OPEN_DOC_REUPLOAD_FIELD]);
  if (!id || id.includes("/")) return null;
  const ref = db.collection("delegate_requests").doc(id);
  const snap = await get(ref);
  const data = snap.data() || {};
  if (!snap.exists || data.status !== "pending" || !isDocReuploadRequest(data)) return null;
  return {ref, data};
}

/**
 * Fields that close a doc_reupload request once none of its documents is
 * pending on the delegate; null while one still is.
 */
export function closeFieldsFor(
  req: Record<string, unknown>,
  documents: unknown,
  reviewerUid: string,
  at: string,
  rejectionReason?: string,
): Record<string, unknown> | null {
  const outcome = docReuploadOutcome(documents, req.docKeys);
  if (outcome === "pending") return null;
  return {
    status: outcome,
    reviewedBy: reviewerUid,
    reviewedAt: at,
    ...(outcome === "rejected" && rejectionReason ? {rejectionReason} : {}),
    updatedAt: FieldValue.serverTimestamp(),
  };
}

async function loadReviewer(uid: string, token: unknown) {
  const snap = await admin.firestore().collection("users").doc(uid).get();
  if (!snap.exists) throw new functions.https.HttpsError("permission-denied", "ليس لديك صلاحية.");
  const d = claimBackedCaller(snap.data(), token);
  if (!isReviewerRole(d.role)) {
    throw new functions.https.HttpsError("permission-denied", "المراجعة للسوبر أدمن والدعم الفني فقط.");
  }
  return {uid};
}

export const reviewDocReuploadRequest = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 60, memory: "256MB"})
  .https.onCall(async (data, ctx) => {
    if (!ctx.auth || ctx.auth.token.firebase?.sign_in_provider === "anonymous") {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.");
    }
    const p = (data && typeof data === "object" ? data : {}) as Record<string, unknown>;
    const requestId = str(p.requestId);
    const approve = p.approve;
    const rejectionReason = str(p.rejectionReason);
    // TAS-534 review: the lastUploadAt the reviewer saw (optional: older app
    // builds do not send it).
    const seenLastUploadAt = str(p.lastUploadAt);
    if (!requestId || requestId.includes("/") || typeof approve !== "boolean") {
      throw new functions.https.HttpsError("invalid-argument", "بيانات الطلب غير مكتملة.");
    }
    if (!approve && !rejectionReason) {
      throw new functions.https.HttpsError("invalid-argument", "سبب الرفض مطلوب.");
    }
    const caller = await loadReviewer(ctx.auth.uid, ctx.auth.token);
    const db = admin.firestore();
    const at = new Date().toISOString();
    const reqRef = db.collection("delegate_requests").doc(requestId);

    const out = await db.runTransaction(async (tx) => {
      const reqSnap = await tx.get(reqRef);
      const req = reqSnap.data() || {};
      if (!reqSnap.exists || !isDocReuploadRequest(req)) {
        throw new functions.https.HttpsError("not-found", "لم يتم العثور على الطلب.");
      }
      if (req.status !== "pending") {
        throw new functions.https.HttpsError("failed-precondition", "تمت مراجعة هذا الطلب من قبل.");
      }
      if (seenLastUploadAt && str(req.lastUploadAt) !== seenLastUploadAt) {
        throw new functions.https.HttpsError("failed-precondition",
          "المشرف رفع ملف جديد على الطلب ده. افتحه تاني وراجعه.");
      }
      const delegateUid = str(req.existingDelegateUid);
      const org = str(req.organizationUID);
      const co = str(req.companyUID);
      if (!delegateUid || !org || !co || caller.uid === delegateUid) {
        throw new functions.https.HttpsError("failed-precondition", "بيانات الطلب غير صالحة.");
      }
      const delegateRef = db.collection("organizations").doc(org).collection("companies").doc(co)
        .collection("delegates").doc(delegateUid);
      const activationRef = db.collection("delegate_requests").doc(delegateUid);
      const [delSnap, actSnap] = await Promise.all([tx.get(delegateRef), tx.get(activationRef)]);
      if (!delSnap.exists) throw new functions.https.HttpsError("not-found", "لم يتم العثور على المندوب.");
      const delegateData = delSnap.data() || {};

      let documents: unknown = delegateData.documents;
      let actDocs: unknown = actSnap.exists ? actSnap.data()?.documents : undefined;
      for (const key of pendingDocKeys(documents, req.docKeys)) {
        const review = applyPrivilegedDocumentReview(documents, docTypeForKey(key), approve, caller.uid,
          rejectionReason || undefined, at);
        if (review.ok) documents = review.documents;
        if (actDocs !== undefined) {
          const actReview = applyPrivilegedDocumentReview(actDocs, docTypeForKey(key), approve, caller.uid,
            rejectionReason || undefined, at);
          if (actReview.ok) actDocs = actReview.documents;
        }
      }
      const close = closeFieldsFor(req, documents, caller.uid, at, rejectionReason || undefined) || {
        // Nothing left pending on the delegate (reviewed elsewhere): close as decided here.
        status: approve ? "approved" : "rejected",
        reviewedBy: caller.uid,
        reviewedAt: at,
        ...(approve ? {} : {rejectionReason}),
        updatedAt: FieldValue.serverTimestamp(),
      };
      // TAS-608: the restore re-reads the period's reset in this transaction
      // (reads before any write); an unpaid web delegate comes back held.
      const periodCode = periodCodeAt(new Date());
      const read = approve ?
        await readIdReviewBillingTx(tx, db, delegateRef.path, delegateData, periodCode, actSnap) : null;
      const plan = read ? planIdReviewRestore(delegateData, documents,
        idReviewCtx(delegateRef.path, periodCode, read, holdsMode(), caller.uid, at)) : null;
      const pointsHere = str(delegateData[OPEN_DOC_REUPLOAD_FIELD]) === requestId;
      tx.update(delegateRef, {
        documents,
        ...(plan ? restoreDelegateFields(plan) : {}),
        ...(pointsHere ? {[OPEN_DOC_REUPLOAD_FIELD]: FieldValue.delete()} : {}),
        updatedAt: FieldValue.serverTimestamp(),
      });
      if (plan && read) writeIdReviewRestoreSideTx(tx, db, delegateRef, delegateData, plan, read);
      if (actDocs !== undefined && actSnap.exists) {
        tx.set(activationRef, {documents: actDocs, updatedAt: FieldValue.serverTimestamp()}, {merge: true});
      }
      tx.set(reqRef, close, {merge: true});
      return {
        res: {ok: true, status: close.status, ...(plan ? {delegateStatus: plan.status} : {})},
        req,
      };
    });
    if (out.res.status === "rejected") {
      await notifyDocReuploadRejectedSafe(db, requestId, out.req, rejectionReason);
    }
    return out.res;
  });

/** One reminder run. Exported for the emulator test. */
export async function remindPendingDocReuploadsRun(
  db: FirebaseFirestore.Firestore,
  nowMs: number,
): Promise<{scanned: number; reminded: number}> {
  // Equality filters only: pending doc_reupload requests are few, the age is
  // checked in code (same as remindPendingLeaves), so no composite index.
  const snap = await db.collection("delegate_requests")
    .where("requestType", "==", "doc_reupload")
    .where("status", "==", "pending")
    .get();
  let reminded = 0;
  for (const d of snap.docs) {
    const req = d.data();
    if (!docReuploadOverdue(req, nowMs)) continue;
    try {
      await notifyDocReupload(db, {kind: "reminder", requestId: d.id, req});
    } catch (err) {
      // TAS-534 review (5): not marked sent, so the next run retries.
      functions.logger.error("doc_reupload reminder failed", {requestId: d.id, err: String(err)});
      continue;
    }
    await d.ref.set({reminderSentAt: FieldValue.serverTimestamp()}, {merge: true});
    reminded++;
  }
  return {scanned: snap.size, reminded};
}

export const remindPendingDocReuploads = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 300, memory: "256MB"})
  .pubsub.schedule("every 60 minutes")
  .timeZone("Africa/Cairo")
  .onRun(async () => {
    const res = await remindPendingDocReuploadsRun(admin.firestore(), Date.now());
    functions.logger.info("remindPendingDocReuploads", res);
    return null;
  });
