/**
 * TAS-534: the `doc_reupload` delegate request (Firestore side).
 *
 * - notifyDocReupload: one alert per super admin / technical support per
 *   request (fixed id + create()).
 * - readOpenDocReuploadTx / upsertOpenDocReuploadTx / closeFieldsFor: the
 *   one open request per delegate (TAS-543: lock doc doc_reupload_open/{uid}),
 *   used by the supervisor and privileged callables and by the
 *   onDelegateDirectDocWrite trigger.
 * - reviewDocReuploadRequest (callable): the super admin or technical support
 *   approves or rejects every pending document of the request at once, from
 *   the requests page, on every copy of the delegate (TAS-543). Approving the
 *   ID card restores a delegate pending for `supervisor_id_reupload` (same
 *   rule as the review mode of privilegedReuploadDelegateDocument); approving
 *   a proposed ID card (TAS-543) applies it.
 * - remindPendingDocReuploads (hourly): a request still pending after 24 hours
 *   reminds the same recipients once.
 *
 * Deploy (named only, tashil-dev first; rules before functions):
 *   functions:tashil-mobile-notifications:reviewDocReuploadRequest
 *   functions:tashil-mobile-notifications:remindPendingDocReuploads
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {
  DOC_REUPLOAD_ALERT_TYPE,
  DOC_REUPLOAD_LOCKS,
  DOC_REUPLOAD_REJECTED_ALERT_TYPE,
  DOC_REUPLOAD_REQUEST_TYPE,
  OPEN_DOC_REUPLOAD_FIELD,
  PROPOSED_ID_ENTRY,
  PROPOSED_ID_REJECTED,
  PROPOSED_ID_TOP_FIELDS,
  addDocKey,
  applyProposedId,
  docReuploadAlertId,
  docReuploadAlertText,
  docReuploadRejectedAlertId,
  docReuploadRejectedAlertText,
  docReuploadOutcome,
  docReuploadOverdue,
  docTypeForKey,
  hasProposedId,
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
import {idReviewRestoresActive} from "./supervisor_delegate_doc_reupload_logic";
import {claimBackedCaller} from "./staff_claims";

if (getApps().length === 0) initializeApp();

type Tx = FirebaseFirestore.Transaction;
type Db = FirebaseFirestore.Firestore;
type Data = Record<string, unknown>;

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

async function privilegedRecipients(db: Db): Promise<string[]> {
  const users = await db.collection("users").where("role", "in", [...PRIVILEGED_ALERT_ROLE_VALUES]).get();
  return uniqueRecipientIds(users.docs.map((d) => d.id));
}

/** Alerts for one request. Already-sent alerts (same id) are skipped. */
export async function notifyDocReupload(
  db: Db,
  opts: {
    kind: "new" | "reminder";
    requestId: string;
    req: Data;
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
  // TAS-543 (Grok 10 Dec, minor 1): a request the trigger opened names its
  // real writer (requestedByRole / requestedByName), not a supervisor.
  const uploaderRole = str(r.requestedByRole) || "supervisor";
  const uploaderName = str(r.requestedByName) || str(r.supervisorName);
  const text = docReuploadAlertText({
    kind: opts.kind,
    delegateName: str(r.fullName),
    docKeys,
    supervisorName: uploaderName,
    uploaderRole,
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
          senderName: uploaderName,
          senderRole: uploaderRole,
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
 * TAS-534 review (4): one alert to whoever sent a request that was
 * rejected. TAS-543: the supervisor (callable), the staff member who wrote
 * the document directly, or the delegate itself (own upload). Never fails
 * the review that closed the request.
 */
export async function notifyDocReuploadRejectedSafe(
  db: Db,
  requestId: string,
  req: Data,
  reason: string,
): Promise<boolean> {
  const role = str(req.requestedByRole);
  const recipient = role === "delegate" ?
    str(req.existingDelegateUid) :
    str(req.requestedByUid) || str(req.supervisorUid);
  if (!recipient) return false;
  const audience = role === "delegate" ? "delegate" : (!role || role === "supervisor") ? "supervisor" : "uploader";
  const docKeys = Array.isArray(req.docKeys) ? req.docKeys.filter((k): k is string => typeof k === "string") : [];
  const text = docReuploadRejectedAlertText({delegateName: str(req.fullName), docKeys, reason, audience});
  try {
    await db.collection("notifications").doc(docReuploadRejectedAlertId(requestId)).create({
      delegateUid: recipient,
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

/** TAS-543: what a transaction knows about the delegate's open request. */
export interface OpenDocReuploadState {
  lockRef: FirebaseFirestore.DocumentReference;
  /** requestId stored in the lock ("" when there is none). */
  lockRequestId: string;
  open: {ref: FirebaseFirestore.DocumentReference; data: Data} | null;
}

export function docReuploadLockRef(db: Db, delegateUid: string): FirebaseFirestore.DocumentReference {
  return db.collection(DOC_REUPLOAD_LOCKS).doc(delegateUid);
}

function openRequestOf(
  snap: FirebaseFirestore.DocumentSnapshot,
  delegateUid: string,
): {ref: FirebaseFirestore.DocumentReference; data: Data} | null {
  const data = snap.data() || {};
  if (!snap.exists || data.status !== "pending" || !isDocReuploadRequest(data)) return null;
  if (str(data.existingDelegateUid) !== delegateUid) return null;
  return {ref: snap.ref, data};
}

/**
 * TAS-543: the delegate's one open doc_reupload request, read inside [tx]
 * (call before any write). The lock doc doc_reupload_open/{uid} is always
 * read, so every transaction that may open a request conflicts on it and
 * only one request is opened. Without a usable lock (requests opened before
 * TAS-543, or a lock whose request was deleted or closed) the pending
 * request is looked up by existingDelegateUid (not by the old pointer on
 * one copy).
 */
export async function readOpenDocReuploadTx(tx: Tx, db: Db, delegateUid: string): Promise<OpenDocReuploadState> {
  const lockRef = docReuploadLockRef(db, delegateUid);
  const lock = await tx.get(lockRef);
  const lockRequestId = lock.exists ? str(lock.get("requestId")) : "";
  if (lockRequestId && !lockRequestId.includes("/")) {
    const open = openRequestOf(await tx.get(db.collection("delegate_requests").doc(lockRequestId)), delegateUid);
    if (open) return {lockRef, lockRequestId, open};
  }
  // The lookup itself runs outside the transaction (a query inside a
  // contended transaction fails as INVALID_ARGUMENT instead of retrying);
  // the found request is then read inside it, and the lock read above is
  // what serializes the writers.
  const q = await db.collection("delegate_requests")
    .where("existingDelegateUid", "==", delegateUid)
    .where("requestType", "==", DOC_REUPLOAD_REQUEST_TYPE)
    .where("status", "==", "pending")
    .limit(1)
    .get();
  const open = q.docs.length ? openRequestOf(await tx.get(q.docs[0].ref), delegateUid) : null;
  return {lockRef, lockRequestId, open};
}

/**
 * TAS-543: opens the request or extends the open one (writes only; the
 * state comes from readOpenDocReuploadTx in the same transaction). The lock
 * is written with set, not create: a request deleted from the client (the
 * rules allow it) leaves a stale lock, and the next upload must still open
 * a new request.
 */
export function upsertOpenDocReuploadTx(
  tx: Tx,
  db: Db,
  state: OpenDocReuploadState,
  input: {
    delegateUid: string;
    docTypes: string[];
    at: string;
    /** Fields of a new request (type, status, ids, dates are added here). */
    create: Data;
    /** Fields merged into an open request (file fields, proposals). */
    extend: Data;
  },
): {id: string; created: boolean; data: Data} {
  const open = state.open;
  const docTypes: string[] = open && Array.isArray(open.data.docTypes) ?
    (open.data.docTypes as unknown[]).filter((t): t is string => typeof t === "string") : [];
  let docKeys: string[] = open && Array.isArray(open.data.docKeys) ?
    (open.data.docKeys as unknown[]).filter((k): k is string => typeof k === "string") : [];
  for (const t of input.docTypes) {
    docKeys = addDocKey(docKeys, t);
    if (!docTypes.includes(t)) docTypes.push(t);
  }
  const ref = open ? open.ref : db.collection("delegate_requests").doc();
  if (state.lockRequestId !== ref.id) {
    tx.set(state.lockRef, {
      requestId: ref.id,
      delegateUid: input.delegateUid,
      updatedAt: FieldValue.serverTimestamp(),
    });
  }
  if (open) {
    tx.set(ref, {
      ...input.extend,
      docKeys,
      docTypes,
      lastUploadAt: input.at,
      updatedAt: FieldValue.serverTimestamp(),
    }, {merge: true});
    return {id: ref.id, created: false, data: {...open.data, ...input.extend, docKeys, docTypes}};
  }
  const data: Data = {
    ...input.create,
    id: ref.id,
    requestType: DOC_REUPLOAD_REQUEST_TYPE,
    actionType: DOC_REUPLOAD_REQUEST_TYPE,
    status: "pending",
    paymentStatus: "not_required",
    paymentMethod: "not_required",
    existingDelegateUid: input.delegateUid,
    docKeys,
    docTypes,
    fee: 0,
    remainingMonths: 0,
    createdAt: input.at,
    lastUploadAt: input.at,
  };
  tx.set(ref, {...data, updatedAt: FieldValue.serverTimestamp()});
  return {id: ref.id, created: true, data};
}

/** TAS-543: closing a request frees the lock when it points to that request. */
export function releaseDocReuploadLockTx(tx: Tx, state: OpenDocReuploadState, requestId: string): void {
  if (state.lockRequestId && state.lockRequestId === requestId) tx.delete(state.lockRef);
}

/**
 * TAS-543: every copy of the delegate in the given company (one per chain,
 * the copies the profile screen writes), read inside [tx]. The primary
 * snapshot comes first and is always included.
 */
export async function readDelegateCopiesTx(
  tx: Tx,
  db: Db,
  primary: FirebaseFirestore.DocumentSnapshot,
  delegateUid: string,
  companyUID: string,
): Promise<FirebaseFirestore.DocumentSnapshot[]> {
  // Found outside the transaction (see readOpenDocReuploadTx), read inside it.
  const q = await db.collectionGroup("delegates").where("uid", "==", delegateUid).get();
  const refs: FirebaseFirestore.DocumentReference[] = [];
  for (const d of q.docs) {
    if (d.ref.path === primary.ref.path) continue;
    // organizations/{org}/companies/{co}/delegates/{uid}
    const seg = d.ref.path.split("/");
    if (seg.length !== 6 || seg[0] !== "organizations" || seg[2] !== "companies" || seg[4] !== "delegates") continue;
    if (seg[3] !== companyUID || seg[5] !== delegateUid) continue;
    refs.push(d.ref);
  }
  const others = refs.length ? await tx.getAll(...refs) : [];
  return [primary, ...others.filter((s) => s.exists)];
}

/**
 * TAS-543: one review decision applied to one copy's documents: every key
 * of the request still pending there (or only [onlyKey]) is approved or
 * rejected, and an approved proposed ID card is applied. Returns the
 * documents and the top-level ID fields to write (empty without a proposal).
 */
export function reviewCopyDocuments(
  documents: unknown,
  req: Data,
  approve: boolean,
  reviewerUid: string,
  rejectionReason: string | undefined,
  at: string,
  onlyKey?: string,
): {documents: unknown; top: Data} {
  let docs: unknown = documents;
  const keys = pendingDocKeys(docs, req.docKeys).filter((k) => !onlyKey || k === onlyKey);
  for (const key of keys) {
    const r = applyPrivilegedDocumentReview(docs, docTypeForKey(key), approve, reviewerUid, rejectionReason, at);
    if (r.ok) docs = r.documents;
  }
  const top: Data = {};
  if (approve && (!onlyKey || onlyKey === "nationalityId")) {
    const applied = applyProposedId(docs, req, reviewerUid, at);
    if (applied) {
      docs = applied.documents;
      for (const [k, v] of Object.entries(applied.top)) top[k] = v === null ? FieldValue.delete() : v;
    }
  }
  return {documents: docs, top};
}

/** Request fields that drop a proposed ID card (applied or rejected). */
/** `{documents}` for an update, or nothing when the copy has no list (never `undefined`). */
export function documentsPatch(documents: unknown): Data {
  return Array.isArray(documents) ? {documents} : {};
}

export function clearProposedIdFields(): Data {
  const out: Data = {[PROPOSED_ID_ENTRY]: FieldValue.delete()};
  for (const proposed of Object.values(PROPOSED_ID_TOP_FIELDS)) out[proposed] = FieldValue.delete();
  return out;
}

/** The request as it reads after its proposed ID card was applied or rejected. */
export function withoutProposedId(req: Data, rejected: boolean): Data {
  const out: Data = {...req};
  delete out[PROPOSED_ID_ENTRY];
  for (const proposed of Object.values(PROPOSED_ID_TOP_FIELDS)) delete out[proposed];
  if (rejected) out[PROPOSED_ID_REJECTED] = true;
  return out;
}

/**
 * Fields that close a doc_reupload request once none of its documents is
 * pending on the delegate; null while one still is. TAS-543: a proposed ID
 * card not reviewed yet keeps it open, and a rejected one makes the whole
 * request rejected.
 */
export function closeFieldsFor(
  req: Data,
  documents: unknown,
  reviewerUid: string,
  at: string,
  rejectionReason?: string,
): Data | null {
  if (hasProposedId(req)) return null;
  let outcome = docReuploadOutcome(documents, req.docKeys);
  if (outcome === "pending") return null;
  if (outcome === "approved" && req[PROPOSED_ID_REJECTED] === true) outcome = "rejected";
  return {
    status: outcome,
    reviewedBy: reviewerUid,
    reviewedAt: at,
    ...(outcome === "rejected" && rejectionReason ? {rejectionReason} : {}),
    updatedAt: FieldValue.serverTimestamp(),
  };
}

async function loadReviewer(uid: string, token: unknown) {
  const snap = await getFirestore().collection("users").doc(uid).get();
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
    const p = (data && typeof data === "object" ? data : {}) as Data;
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
    const db = getFirestore();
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
      const lockRef = docReuploadLockRef(db, delegateUid);
      const [delSnap, actSnap, lockSnap] = await Promise.all([
        tx.get(delegateRef), tx.get(activationRef), tx.get(lockRef),
      ]);
      if (!delSnap.exists) throw new functions.https.HttpsError("not-found", "لم يتم العثور على المندوب.");
      const delegateData = delSnap.data() || {};
      // TAS-543: every copy of the delegate gets the review (the direct
      // writes set `pending` on all of them).
      const copies = await readDelegateCopiesTx(tx, db, delSnap, delegateUid, co);
      const reason = rejectionReason || undefined;
      const reviewed = copies.map((c) => ({
        snap: c,
        ...reviewCopyDocuments(c.data()?.documents, req, approve, caller.uid, reason, at),
      }));
      const documents = reviewed[0].documents;

      let actDocs: unknown = actSnap.exists ? actSnap.data()?.documents : undefined;
      if (actDocs !== undefined) {
        // The keys still pending on the delegate (before this review), not
        // whatever the old activation request still holds.
        for (const key of pendingDocKeys(delegateData.documents, req.docKeys)) {
          const actReview = applyPrivilegedDocumentReview(actDocs, docTypeForKey(key), approve, caller.uid, reason, at);
          if (actReview.ok) actDocs = actReview.documents;
        }
      }
      const proposed = hasProposedId(req);
      const reqAfter = proposed ? withoutProposedId(req, !approve) : req;
      const close = closeFieldsFor(reqAfter, documents, caller.uid, at, reason) || {
        // Nothing left pending on the delegate (reviewed elsewhere): close as decided here.
        status: approve ? "approved" : "rejected",
        reviewedBy: caller.uid,
        reviewedAt: at,
        ...(approve ? {} : {rejectionReason}),
        updatedAt: FieldValue.serverTimestamp(),
      };
      // TAS-608: the restore re-reads the period's reset in this transaction
      // (reads before any write); an unpaid web delegate comes back held.
      // TAS-543 (Grok 10 Dec, minor 2): only a delegate pending for its
      // supervisor's ID card is restored; an active one is not touched.
      const periodCode = periodCodeAt(new Date());
      const read = approve && idReviewRestoresActive(delegateData, documents) ?
        await readIdReviewBillingTx(tx, db, delegateRef.path, delegateData, periodCode, actSnap) : null;
      const plan = read ? planIdReviewRestore(delegateData, documents,
        idReviewCtx(delegateRef.path, periodCode, read, holdsMode(), caller.uid, at)) : null;
      reviewed.forEach((r, i) => {
        const cur = r.snap.data() || {};
        tx.update(r.snap.ref, {
          ...documentsPatch(r.documents),
          ...r.top,
          ...(i === 0 && plan ? restoreDelegateFields(plan) : {}),
          ...(cur[OPEN_DOC_REUPLOAD_FIELD] !== undefined ? {[OPEN_DOC_REUPLOAD_FIELD]: FieldValue.delete()} : {}),
          updatedAt: FieldValue.serverTimestamp(),
        });
      });
      if (plan && read) writeIdReviewRestoreSideTx(tx, db, delegateRef, delegateData, plan, read);
      if (actDocs !== undefined && actSnap.exists) {
        tx.set(activationRef, {documents: actDocs, updatedAt: FieldValue.serverTimestamp()}, {merge: true});
      }
      if (lockSnap.exists && str(lockSnap.get("requestId")) === requestId) tx.delete(lockRef);
      tx.set(reqRef, {...close, ...(proposed ? clearProposedIdFields() : {})}, {merge: true});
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
  db: Db,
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
    const res = await remindPendingDocReuploadsRun(getFirestore(), Date.now());
    functions.logger.info("remindPendingDocReuploads", res);
    return null;
  });
