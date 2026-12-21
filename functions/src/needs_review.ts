/**
 * TAS-984: «محتاج مراجعة», the super admin's queue of paid subscription
 * requests that need a decision (needs_review_logic.ts says why and which).
 *
 * listNeedsReviewRequests: the super admin only. Reads
 * delegate_requests where needsReview == true (single-field index, top-level
 * collection: Grok point 6) and paymob_superseded_payments where
 * needs_refund == true (Grok point 3), classifies each request on the server
 * and returns display fields only: no national ID, no phone (Grok point 8).
 *
 * resolveNeedsReviewRequest {requestId, action: "refunded" | "credit", note}:
 * the super admin only. One transaction, re-reads everything (Grok point 4),
 * so a second tap or a second device gets `already_resolved`:
 *  - request: needsReview removed, reviewResolution {action, amountCents,
 *    reason, byUid, byName, at, note}; an open request the decision closes
 *    becomes cancelled (statusReason refunded_after_review /
 *    credited_after_review) and its coverage is released;
 *  - its open paymob_superseded_payments records: needs_refund false with
 *    resolvedBy (same money, one decision);
 *  - credit: company_billing/{companyUID}.creditBalanceCents grows, with an
 *    entry in company_billing/{companyUID}/credits/{requestId};
 *  - the request's company_payment_history entries carry reviewResolution,
 *    so the company sees the decision in «سجل المدفوعات».
 * No money moves: the refund itself happens outside the system.
 *
 * Deploy: functions:tashil-mobile-notifications:listNeedsReviewRequests,
 *         functions:tashil-mobile-notifications:resolveNeedsReviewRequest
 */
import * as admin from "firebase-admin";
import * as functions from "firebase-functions/v1";
import {FieldValue} from "firebase-admin/firestore";
import {approverRoleFromClaims} from "./approve_delegate_documents_logic";
import {COMPANY_BILLING} from "./company_billing_logic";
import {PAYMENT_HISTORY} from "./payment_history";
import {readCoverageSnaps, releaseCoverageIfOwned} from "./subscription_jobs";
import {coveredUids} from "./subscription_logic";
import {requestTypeOf} from "./request_type";
import {
  OpenSuperseded,
  ReviewAction,
  classifyNeedsReview,
  planResolve,
  resolveMessage,
} from "./needs_review_logic";

type Db = admin.firestore.Firestore;
type Data = Record<string, unknown>;

const REQUESTS = "delegate_requests";
const SUPERSEDED = "paymob_superseded_payments";
export const LIST_LIMIT = 300;

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

export class ReviewError extends Error {
  constructor(public readonly reason: string, public readonly code: functions.https.FunctionsErrorCode = "failed-precondition") {
    super(reason);
  }
}

function toMillis(v: unknown): number | null {
  if (v && typeof (v as {toMillis?: unknown}).toMillis === "function") return (v as {toMillis: () => number}).toMillis();
  if (v instanceof Date) return v.getTime();
  if (typeof v === "string") {
    const t = Date.parse(v);
    return Number.isFinite(t) ? t : null;
  }
  return null;
}

function openOf(docs: admin.firestore.QueryDocumentSnapshot[] | admin.firestore.DocumentSnapshot[]): OpenSuperseded[] {
  return docs.map((d) => ({id: d.id, amountCents: Number(d.get("amountCents")) || 0}));
}

/** The card's fields: what the super admin needs to decide, nothing private. */
export function listItem(requestId: string, data: Data, open: OpenSuperseded[], supersededData: Data[] = []) {
  const c = classifyNeedsReview(data, open);
  const first = supersededData[0] || {};
  const items = Array.isArray(data.items) ? data.items as Data[] : [];
  const names = requestTypeOf(data) === "renewal"
    ? items.map((i) => str(i.fullName)).filter(Boolean)
    : [str(data.fullName)].filter(Boolean);
  return {
    requestId,
    reason: c.reason,
    actions: c.actions,
    amountCents: c.amountCents,
    closesRequest: c.closesRequest,
    delegateNames: names.slice(0, 20),
    delegateCount: names.length || 1,
    companyUID: str(data.companyUID) || str(data.companyId) || str(first.companyUID),
    companyName: str(data.companyName) || str(first.companyName),
    organizationName: str(data.organizationName) || str(data.orgName),
    paymentMethod: str(data.paymentMethod) || (open.length ? "paymob" : ""),
    status: str(data.status),
    paymentStatus: str(data.paymentStatus),
    detail: str(data.paymentError) || str(data.applyError) || str(data.autoApproveBlocked) ||
      str(first.reason),
    detailText: str(data.autoApproveBlockedText),
    supersededCount: open.length,
    updatedAtMs: toMillis(data.updatedAt) ?? toMillis(data.paidAt) ?? toMillis(first.receivedAt),
  };
}

export async function listNeedsReview(db: Db) {
  const [flagged, superseded] = await Promise.all([
    db.collection(REQUESTS).where("needsReview", "==", true).limit(LIST_LIMIT).get(),
    db.collection(SUPERSEDED).where("needs_refund", "==", true).limit(LIST_LIMIT).get(),
  ]);
  const byRequest = new Map<string, admin.firestore.QueryDocumentSnapshot[]>();
  for (const d of superseded.docs) {
    const rid = str(d.get("requestId"));
    if (!rid) continue;
    byRequest.set(rid, [...(byRequest.get(rid) || []), d]);
  }
  const out: ReturnType<typeof listItem>[] = [];
  const seen = new Set<string>();
  for (const d of flagged.docs) {
    seen.add(d.id);
    const sup = byRequest.get(d.id) || [];
    const item = listItem(d.id, (d.data() || {}) as Data, openOf(sup), sup.map((s) => s.data() || {}));
    if (classifyNeedsReview((d.data() || {}) as Data, openOf(sup)).listed) out.push(item);
  }
  // Superseded money whose request is not flagged (Grok point 3).
  for (const [rid, sup] of byRequest) {
    if (seen.has(rid)) continue;
    const snap = await db.collection(REQUESTS).doc(rid).get();
    const data = (snap.data() || {}) as Data;
    out.push(listItem(rid, {...data, needsReview: false}, openOf(sup), sup.map((s) => s.data() || {})));
  }
  out.sort((a, b) => (b.updatedAtMs || 0) - (a.updatedAtMs || 0));
  return {items: out, truncated: flagged.size >= LIST_LIMIT || superseded.size >= LIST_LIMIT};
}

/** The resolve transaction (callable body without auth). */
export async function resolveNeedsReviewTx(
  db: Db,
  input: {requestId: string; action: string; note: string},
  caller: {uid: string; name: string},
): Promise<{ok: true; action: ReviewAction; amountCents: number; reason: string; closedRequest: boolean}> {
  const reqRef = db.collection(REQUESTS).doc(input.requestId);
  return db.runTransaction(async (tx) => {
    // All reads first.
    const reqSnap = await tx.get(reqRef);
    const supSnap = await tx.get(db.collection(SUPERSEDED).where("requestId", "==", input.requestId)
      .where("needs_refund", "==", true));
    const data = reqSnap.exists ? ((reqSnap.data() || {}) as Data) : null;
    const open = openOf(supSnap.docs);
    const companyUID = data ? (str(data.companyUID) || str(data.companyId)) :
      str(supSnap.docs[0]?.get("companyUID"));
    // A request missing but superseded money open: still decidable.
    const plan = planResolve(data ?? (open.length ? {} : null), open, input.action, companyUID);
    if (!plan.ok) throw new ReviewError(plan.reason, plan.reason === "not_found" ? "not-found" : "failed-precondition");
    const action = input.action as ReviewAction;
    const {classification: c, amountCents} = plan;

    const historySnap = reqSnap.exists && companyUID
      ? await tx.get(db.collection(PAYMENT_HISTORY).where("requestId", "==", input.requestId)
        .where("companyUID", "==", companyUID))
      : null;
    const billingRef = companyUID ? db.collection(COMPANY_BILLING).doc(companyUID) : null;
    // One credit entry per decision: the request's own money, or each later
    // superseded payment of it (its first record id keeps the key unique).
    const creditId = open.length ? `${input.requestId}_${open[0].id}` : input.requestId;
    const creditRef = billingRef ? billingRef.collection("credits").doc(creditId) : null;
    const billingSnap = action === "credit" && billingRef ? await tx.get(billingRef) : null;
    const creditSnap = action === "credit" && creditRef ? await tx.get(creditRef) : null;
    if (creditSnap?.exists) throw new ReviewError("already_resolved");
    const periodCode = data ? str(data.periodCode) : "";
    const uids = data && c.closesRequest ? coveredUids(input.requestId, data) : [];
    const covs = periodCode && uids.length ? await readCoverageSnaps(tx, db, periodCode, uids) : [];

    // Writes.
    const at = FieldValue.serverTimestamp();
    const resolution = {
      action, amountCents, reason: c.reason, byUid: caller.uid, byName: caller.name,
      note: input.note, at,
    };
    if (reqSnap.exists) {
      tx.update(reqRef, {
        needsReview: FieldValue.delete(),
        reviewResolution: resolution,
        ...(c.closesRequest ? {
          status: "cancelled",
          statusReason: action === "credit" ? "credited_after_review" : "refunded_after_review",
          cancelledReason: action === "credit" ? "credited_after_review" : "refunded_after_review",
          autoApproveQueue: FieldValue.delete(),
        } : {}),
        updatedAt: at,
      });
      if (c.closesRequest && periodCode && uids.length) {
        releaseCoverageIfOwned(tx, db, input.requestId, periodCode, uids, covs);
      }
    }
    for (const d of supSnap.docs) {
      tx.update(d.ref, {
        needs_refund: false,
        resolvedBy: {action, uid: caller.uid, name: caller.name, at},
      });
    }
    if (action === "credit" && billingRef && creditRef) {
      const prev = Number(billingSnap?.get("creditBalanceCents")) || 0;
      tx.set(billingRef, {companyUID, creditBalanceCents: prev + amountCents, updatedAt: at}, {merge: true});
      tx.set(creditRef, {
        requestId: input.requestId, companyUID, amountCents, reason: c.reason,
        supersededIds: open.map((o) => o.id),
        createdByUid: caller.uid, createdByName: caller.name, note: input.note, createdAt: at,
      });
    }
    for (const h of historySnap?.docs || []) {
      tx.update(h.ref, {reviewResolution: {action, amountCents, at}, updatedAt: at});
    }
    return {ok: true as const, action, amountCents, reason: c.reason, closedRequest: c.closesRequest && reqSnap.exists};
  });
}

function requireSuperAdmin(ctx: functions.https.CallableContext, fn: string): string {
  if (!ctx.auth || ctx.auth.token.firebase?.sign_in_provider === "anonymous") {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.", {reason: "sign_in_required"});
  }
  if (!ctx.app) console.warn(`${fn}: no App Check token (monitoring only)`);
  if (approverRoleFromClaims(ctx.auth.token) !== "super_admin") {
    throw new functions.https.HttpsError("permission-denied", resolveMessage("not_super_admin"),
      {reason: "not_super_admin"});
  }
  return ctx.auth.uid;
}

async function callerName(db: Db, uid: string): Promise<string> {
  const u = (await db.collection("users").doc(uid).get()).data() || {};
  return String(u.fullName ?? u.name ?? u.displayName ?? "").trim().slice(0, 120) || "السوبر أدمن";
}

export const listNeedsReviewRequests = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 60, memory: "256MB" as const})
  .https.onCall(async (_data, ctx) => {
    requireSuperAdmin(ctx, "listNeedsReviewRequests");
    return listNeedsReview(admin.firestore());
  });

export const resolveNeedsReviewRequest = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 60, memory: "256MB" as const})
  .https.onCall(async (data, ctx) => {
    const uid = requireSuperAdmin(ctx, "resolveNeedsReviewRequest");
    const d = (data || {}) as Data;
    const requestId = str(d.requestId);
    if (!requestId || requestId.includes("/")) {
      throw new functions.https.HttpsError("invalid-argument", resolveMessage("bad_request_id"), {reason: "bad_request_id"});
    }
    const db = admin.firestore();
    try {
      const r = await resolveNeedsReviewTx(db, {requestId, action: str(d.action), note: str(d.note).slice(0, 300)},
        {uid, name: await callerName(db, uid)});
      console.log(JSON.stringify({event: "needs_review_resolved", requestId, action: r.action,
        reason: r.reason, amountCents: r.amountCents, byUid: uid}));
      return r;
    } catch (e) {
      if (e instanceof ReviewError) {
        throw new functions.https.HttpsError(e.code, resolveMessage(e.reason), {reason: e.reason});
      }
      throw e;
    }
  });
