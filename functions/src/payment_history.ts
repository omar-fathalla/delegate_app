/**
 * TAS-591: company payment history.
 *
 * One entry per Paymob checkout attempt in `company_payment_history`, owned by
 * the company (companyUID), not by the supervisor who paid. Any supervisor /
 * HR / company admin of that company reads it (firestore.rules); only the
 * server writes it.
 *
 * Entry id: `{requestId}_{attemptId}` (legacy refs without an attempt:
 * `{requestId}_tx_{txId}`). The checkout writes it `pending`; each Paymob
 * transaction is folded in with `nextHistoryStatus`, inside the same
 * transaction as the payment itself, so the record cannot be lost when a
 * retried webhook comes back `duplicate`.
 */
import * as admin from "firebase-admin";
import {FieldValue, Timestamp} from "firebase-admin/firestore";

export const PAYMENT_HISTORY = "company_payment_history";
/** Names kept on the entry for display; delegateCount always has the full count. */
export const MAX_HISTORY_DELEGATE_NAMES = 50;

type Db = admin.firestore.Firestore;
type Data = Record<string, unknown>;

export type HistoryStatus =
  | "pending" | "paid" | "failed" | "expired" | "rejected" | "cancelled"
  | "replaced" | "superseded" | "refunded" | "voided"
  /** Money was taken but the payment did not match (amount / currency /
   * quote): support reviews it; it is not a failure the payer should retry. */
  | "under_review";

export type TerminalHistoryReason = "expired" | "staff_rejected" | "cancelled";

export type HistoryEvent =
  | {
      kind: "transaction";
      txId: string;
      orderId?: string;
      /** The money moved and the request (or the superseded attempt) holds it. */
      success: boolean;
      isRefunded?: boolean;
      isVoided?: boolean;
      /** Paid on an attempt that is no longer the request's current one. */
      superseded?: boolean;
      /** A partial refund, or a refund of a payment other than the one that
       * paid the request (TAS-586 `ignored_after_paid`): the status stays. */
      partialReversal?: boolean;
      /** Refunded / voided amount (child amount_cents or refunded_amount_cents). */
      reversalCents?: number;
      /** The callback on the ORIGINAL transaction (is_refunded on its own id):
       * reversalCents is Paymob's cumulative refunded_amount_cents, not one
       * refund. A child transaction (is_refund) carries one refund. */
      cumulativeReversal?: boolean;
      amountCents: number;
      currency: string;
      at: Date;
      failureReason?: string;
    }
  | {kind: "terminal"; reason: TerminalHistoryReason}
  | {kind: "replaced"};

function str(v: unknown): string {
  if (v === null || v === undefined) return "";
  return String(v).trim();
}

const MONEY_HELD = new Set<string>(["paid", "superseded", "under_review"]);
/** Failure reasons where no money moved. Any other reason on a non-success
 * (the `rejected` outcome: amount / currency / quote mismatch) means the card
 * was charged and the payment waits for review. */
const NO_MONEY_REASONS = new Set<string>(["", "payment_failed", "refunded", "voided"]);
const REVERSED = new Set<string>(["refunded", "voided"]);
const OPEN = new Set<string>(["", "pending"]);

/**
 * Status order, independent of webhook arrival order:
 * - a real refund / void moves money-held (paid, superseded) to refunded / voided;
 * - a failure never overwrites paid, superseded, refunded or voided;
 * - a success never undoes a refund that arrived first;
 * - terminal reasons and `replaced` only close an attempt that is still open.
 */
export function nextHistoryStatus(prev: string, ev: HistoryEvent): HistoryStatus {
  const p = str(prev);
  const keep = (p || "pending") as HistoryStatus;
  if (ev.kind === "replaced") return OPEN.has(p) ? "replaced" : keep;
  if (ev.kind === "terminal") {
    if (!OPEN.has(p)) return keep;
    if (ev.reason === "staff_rejected") return "rejected";
    return ev.reason;
  }
  const reversal = !!ev.isRefunded || !!ev.isVoided;
  if (reversal && ev.partialReversal) return keep;
  if (reversal) {
    if (REVERSED.has(p)) return keep;
    if (MONEY_HELD.has(p)) return ev.isRefunded ? "refunded" : "voided";
    return "failed";
  }
  if (ev.success) {
    if (REVERSED.has(p)) return keep;
    return ev.superseded ? (p === "paid" ? "paid" : "superseded") : "paid";
  }
  if (MONEY_HELD.has(p) || REVERSED.has(p)) return keep;
  if (!NO_MONEY_REASONS.has(str(ev.failureReason))) return "under_review";
  return "failed";
}

/**
 * Refunded amount of one entry (TAS-614): the SUM of the distinct child
 * refunds (each is one refund), with the cumulative amount from a callback on
 * the original transaction as a floor. Never a double count: the same refund
 * seen as a child and on the parent counts once.
 */
export function refundedTotal(transactions: Data): number {
  let childSum = 0;
  let cumulative = 0;
  for (const t of Object.values(transactions || {})) {
    if (!t || typeof t !== "object") continue;
    const e = t as Data;
    if (e.kind !== "refund" && e.kind !== "void") continue;
    const cents = Number(e.reversalCents) || 0;
    if (cents <= 0) continue;
    if (e.cumulative) cumulative = Math.max(cumulative, cents);
    else childSum += cents;
  }
  return Math.max(childSum, cumulative);
}

export function historyEntryId(requestId: string, attemptId: string, txId = ""): string {
  if (str(attemptId)) return `${requestId}_${attemptId}`;
  return `${requestId}_tx_${str(txId)}`;
}

export function historyRef(db: Db, requestId: string, attemptId: string, txId = "") {
  return db.collection(PAYMENT_HISTORY).doc(historyEntryId(requestId, attemptId, txId));
}

function delegateUidsOf(requestId: string, req: Data): string[] {
  const raw = Array.isArray(req.coveredDelegateUids) ? req.coveredDelegateUids : [];
  const uids = raw.map(str).filter(Boolean);
  if (uids.length) return uids;
  // A new_delegate request covers the delegate whose uid is the request id.
  return [requestId];
}

function delegateNamesOf(req: Data): string[] {
  const items = Array.isArray(req.items) ? req.items : [];
  const names = items
    .map((i) => (i && typeof i === "object" ? str((i as Data).fullName) : ""))
    .filter(Boolean);
  if (names.length) return names;
  const single = str(req.fullName);
  return single ? [single] : [];
}

/** Request-derived fields, written on every event so an entry is complete even
 * when the checkout write never landed. */
export function baseFieldsFromRequest(requestId: string, attemptId: string, req: Data): Data {
  const uids = delegateUidsOf(requestId, req);
  const names = delegateNamesOf(req);
  return {
    companyUID: str(req.companyUID) || str(req.companyId),
    organizationUID: str(req.organizationUID) || str(req.organizationId),
    companyName: str(req.companyName),
    requestId,
    attemptId: str(attemptId),
    requestType: str(req.requestType) || str(req.request_type) || "new_delegate",
    periodCode: str(req.periodCode) || str(req.subscriptionCycle),
    delegateUids: uids.slice(0, MAX_HISTORY_DELEGATE_NAMES),
    delegateNames: names.slice(0, MAX_HISTORY_DELEGATE_NAMES),
    delegateCount: uids.length,
  };
}

/**
 * Folds one event into an entry. Pure: takes the stored entry (or null) and
 * returns the full document to write with `set(..., {merge: true})`.
 * A transaction already folded in (same txId) is a no-op.
 */
export function foldHistoryEvent(
  prev: Data | null,
  base: Data,
  ev: HistoryEvent,
  now: Date,
): Data | null {
  const prevStatus = str(prev?.status);
  const txs = (prev?.transactions && typeof prev.transactions === "object")
    ? prev.transactions as Data
    : {};
  if (ev.kind === "transaction" && txs[ev.txId]) {
    // TAS-635: a cumulative callback on the original transaction can come
    // again with a LARGER refunded_amount_cents (after another partial
    // refund). Raise the stored amount; anything else seen before is a no-op.
    // On the main path the TAS-586 event key `{txId}__refund` stops a second
    // cumulative callback earlier, so there the child callbacks (one refund
    // each) are the source of the amount.
    const seen = txs[ev.txId] as Data;
    const cents = Number(ev.reversalCents) || 0;
    if (!(ev.cumulativeReversal && seen && seen.cumulative && cents > (Number(seen.reversalCents) || 0))) {
      return null;
    }
    const transactions = {...txs, [ev.txId]: {...seen, reversalCents: cents, at: Timestamp.fromDate(ev.at)}};
    return {
      ...base,
      status: str(prev?.status) || "pending",
      transactions,
      refundedAmountCents: Math.max(Number(prev?.refundedAmountCents) || 0, refundedTotal(transactions)),
      updatedAt: Timestamp.fromDate(now),
    };
  }
  const status = nextHistoryStatus(prevStatus, ev);
  const out: Data = {
    ...base,
    status,
    updatedAt: Timestamp.fromDate(now),
  };
  if (!prev) out.createdAt = Timestamp.fromDate(now);
  if (ev.kind === "transaction") {
    const kind = ev.isRefunded ? "refund" : ev.isVoided ? "void" : ev.success ? "payment" :
      status === "under_review" ? "payment_under_review" : "failed";
    out.transactions = {
      ...txs,
      [ev.txId]: {
        kind,
        amountCents: ev.amountCents,
        currency: ev.currency,
        at: Timestamp.fromDate(ev.at),
        ...(ev.orderId ? {orderId: ev.orderId} : {}),
        ...(ev.failureReason ? {failureReason: ev.failureReason} : {}),
        ...((ev.isRefunded || ev.isVoided) && typeof ev.reversalCents === "number"
          ? {reversalCents: ev.reversalCents, cumulative: !!ev.cumulativeReversal}
          : {}),
      },
    };
    if (status === "paid" || status === "superseded") {
      if (prevStatus !== status) {
        out.paymobTransactionId = ev.txId;
        if (ev.orderId) out.paymobOrderId = ev.orderId;
        out.amountCents = ev.amountCents;
        out.currency = ev.currency;
        out.paidAt = Timestamp.fromDate(ev.at);
      }
      out.failureReason = FieldValue.delete();
    } else if (status === "refunded" || status === "voided") {
      if (!REVERSED.has(prevStatus)) out.refundedAt = Timestamp.fromDate(ev.at);
    } else if (status === "under_review" && prevStatus !== status) {
      // The card was charged: show what was actually taken.
      out.failureReason = ev.failureReason;
      out.amountCents = ev.amountCents;
      out.currency = ev.currency;
      out.paymobTransactionId = ev.txId;
      if (ev.orderId) out.paymobOrderId = ev.orderId;
      out.paidAt = Timestamp.fromDate(ev.at);
    } else if (status === "failed" && prevStatus !== "failed") {
      out.failureReason = ev.failureReason ||
        (ev.isRefunded ? "refunded" : ev.isVoided ? "voided" : "payment_failed");
      if (!prev?.amountCents) {
        out.amountCents = ev.amountCents;
        out.currency = ev.currency;
      }
    }
  } else if (ev.kind === "terminal" && status !== prevStatus) {
    out.closedReason = ev.reason;
  }
  if (ev.kind === "transaction" && (ev.isRefunded || ev.isVoided) &&
      typeof ev.reversalCents === "number" && ev.reversalCents > 0) {
    // TAS-635: never lower it. Entries refunded before TAS-614 have the
    // amount but no reversalCents inside transactions.
    out.refundedAmountCents = Math.max(Number(prev?.refundedAmountCents) || 0, refundedTotal(out.transactions as Data));
  }
  if (prev && status === prevStatus && ev.kind !== "transaction") return null;
  return out;
}

/**
 * Writes one event inside a caller's transaction. `prevSnap` must have been
 * read with `tx.get` before any write in that transaction.
 */
export function applyHistoryEventTx(
  tx: admin.firestore.Transaction,
  ref: admin.firestore.DocumentReference,
  prevSnap: admin.firestore.DocumentSnapshot | null,
  base: Data,
  ev: HistoryEvent,
  now: Date = new Date(),
): void {
  if (!str(base.companyUID)) return; // nobody could read it; keep no orphan
  const prev = prevSnap && prevSnap.exists ? (prevSnap.data() || {}) as Data : null;
  const doc = foldHistoryEvent(prev, base, ev, now);
  if (doc) tx.set(ref, doc, {merge: true});
}

/**
 * Closes the request's current attempt (expired / staff_rejected / cancelled)
 * without a read: only call it when the request is still awaiting payment
 * (paymentStatus "pending"), where the current attempt has no outcome yet.
 */
export function closeCurrentAttemptTx(
  tx: admin.firestore.Transaction,
  db: Db,
  requestId: string,
  req: Data,
  reason: TerminalHistoryReason,
  now: Date = new Date(),
): void {
  if (str(req.paymentStatus) !== "pending") return;
  const checkout = (req.paymobCheckout && typeof req.paymobCheckout === "object")
    ? req.paymobCheckout as Data
    : {};
  const attemptId = str(checkout.attemptId);
  if (!attemptId) return;
  const base = baseFieldsFromRequest(requestId, attemptId, req);
  if (!str(base.companyUID)) return;
  const status = nextHistoryStatus("pending", {kind: "terminal", reason});
  tx.set(historyRef(db, requestId, attemptId), {
    ...base,
    status,
    closedReason: reason,
    updatedAt: Timestamp.fromDate(now),
  }, {merge: true});
}

function initiatorFrom(uid: string, user: Data): Data {
  const name = str(user.name) || str(user.fullName) || str(user.displayName) ||
    [str(user.firstName), str(user.lastName)].filter(Boolean).join(" ");
  return {uid, name, role: str(user.role)};
}

/**
 * Checkout, in ONE transaction that reads the request: points
 * `paymobCheckout` at the new attempt, writes the attempt doc, writes the new
 * history entry `pending`, and marks the request's previous attempt
 * `replaced` if it is still open. Reading the previous attempt id inside the
 * transaction means two concurrent checkouts cannot both replace the same
 * older attempt and leave one of theirs pending forever (TAS-591 review 2.4).
 * The request writes happen even when the request has no company.
 */
export async function recordCheckoutAttempt(db: Db, p: {
  requestId: string;
  attemptId: string;
  callerUid: string;
  amountCents: number;
  remainingMonths?: number;
  periodCode?: string;
  now?: Date;
  requestUpdate: Data;
  attemptDoc: {path: string; data: Data};
}): Promise<void> {
  const now = p.now || new Date();
  const reqRef = db.collection("delegate_requests").doc(p.requestId);
  const newRef = historyRef(db, p.requestId, p.attemptId);
  await db.runTransaction(async (tx) => {
    const reqSnap = await tx.get(reqRef);
    const req = (reqSnap.exists ? reqSnap.data() : {}) as Data || {};
    const prevCheckout = (req.paymobCheckout && typeof req.paymobCheckout === "object")
      ? req.paymobCheckout as Data
      : {};
    const prevAttemptId = str(prevCheckout.attemptId);
    const prevRef = prevAttemptId && prevAttemptId !== p.attemptId
      ? historyRef(db, p.requestId, prevAttemptId)
      : null;
    const [userSnap, prevSnap] = await Promise.all([
      p.callerUid ? tx.get(db.collection("users").doc(p.callerUid)) : Promise.resolve(null),
      prevRef ? tx.get(prevRef) : Promise.resolve(null),
    ]);
    tx.update(reqRef, p.requestUpdate);
    tx.set(reqRef.collection(p.attemptDoc.path).doc(p.attemptId), p.attemptDoc.data);
    const base = baseFieldsFromRequest(p.requestId, p.attemptId, req);
    if (!str(base.companyUID)) return;
    if (p.periodCode) base.periodCode = p.periodCode;
    const user = (userSnap && userSnap.exists ? userSnap.data() : {}) || {};
    tx.set(newRef, {
      ...base,
      status: "pending",
      amountCents: p.amountCents,
      currency: "EGP",
      // TAS-614: present from the start, so sum('refundedAmountCents') is
      // always over a number.
      refundedAmountCents: 0,
      ...(typeof p.remainingMonths === "number" ? {remainingMonths: p.remainingMonths} : {}),
      initiatedBy: initiatorFrom(p.callerUid, user as Data),
      createdAt: Timestamp.fromDate(now),
      updatedAt: Timestamp.fromDate(now),
    }, {merge: true});
    if (prevRef && prevSnap && prevSnap.exists) {
      const prevStatus = str((prevSnap.data() || {}).status);
      if (prevStatus !== "replaced" && nextHistoryStatus(prevStatus, {kind: "replaced"}) === "replaced") {
        tx.set(prevRef, {status: "replaced", updatedAt: Timestamp.fromDate(now)}, {merge: true});
      }
    }
  });
}

/**
 * Closes a request's open attempt(s) in the history only (the request itself
 * is not touched), for any request type. Reads each entry in the transaction
 * and goes through nextHistoryStatus, so a paid / failed attempt is never
 * overwritten. Called when staff reject / cancel a request (new_delegate
 * requests never reach applyTerminalUpdate). TAS-591 review 2.2.
 */
export async function closeOpenHistoryForRequest(
  db: Db,
  requestId: string,
  reason: TerminalHistoryReason,
  now: Date = new Date(),
): Promise<number> {
  const snap = await db.collection(PAYMENT_HISTORY).where("requestId", "==", requestId).get();
  let closed = 0;
  for (const doc of snap.docs) {
    if (!OPEN.has(str(doc.get("status")))) continue;
    const didClose = await db.runTransaction(async (tx) => {
      const cur = await tx.get(doc.ref);
      if (!cur.exists) return false;
      const prev = str(cur.get("status"));
      const next = nextHistoryStatus(prev, {kind: "terminal", reason});
      if (next === prev) return false;
      tx.set(doc.ref, {status: next, closedReason: reason, updatedAt: Timestamp.fromDate(now)}, {merge: true});
      return true;
    });
    if (didClose) closed++;
  }
  return closed;
}

/**
 * Expires history attempts still `pending` after the checkout TTL, for every
 * request type (the renewal-only expiry never sees new_delegate checkouts).
 * A late success still wins: nextHistoryStatus moves expired -> paid.
 */
export async function expireStaleHistoryAttempts(
  db: Db,
  now: Date,
  ttlMs: number,
): Promise<number> {
  const snap = await db.collection(PAYMENT_HISTORY).where("status", "==", "pending").get();
  let expired = 0;
  for (const doc of snap.docs) {
    const created = doc.get("createdAt");
    const at = created && typeof created.toDate === "function" ? created.toDate() as Date : null;
    if (!at || now.getTime() < at.getTime() + ttlMs) continue;
    const didExpire = await db.runTransaction(async (tx) => {
      const cur = await tx.get(doc.ref);
      if (!cur.exists) return false;
      const prev = str(cur.get("status"));
      const next = nextHistoryStatus(prev, {kind: "terminal", reason: "expired"});
      if (next === prev) return false;
      tx.set(doc.ref, {status: next, closedReason: "expired", updatedAt: Timestamp.fromDate(now)}, {merge: true});
      return true;
    });
    if (didExpire) expired++;
  }
  return expired;
}

/**
 * A transaction on an attempt that is not the request's current one
 * (superseded success, or a failure / refund on an old attempt). Runs its own
 * transaction; errors propagate so the webhook answers 503 and Paymob retries
 * (this path is not guarded by the `duplicate` event check).
 */
export async function recordStaleAttemptTransaction(db: Db, p: {
  requestId: string;
  attemptId: string;
  event: Extract<HistoryEvent, {kind: "transaction"}>;
  now?: Date;
}): Promise<void> {
  if (!str(p.attemptId)) return;
  const reqRef = db.collection("delegate_requests").doc(p.requestId);
  const ref = historyRef(db, p.requestId, p.attemptId);
  await db.runTransaction(async (tx) => {
    const [reqSnap, prevSnap] = await Promise.all([tx.get(reqRef), tx.get(ref)]);
    if (!reqSnap.exists) return;
    const base = baseFieldsFromRequest(p.requestId, p.attemptId, (reqSnap.data() || {}) as Data);
    const ev = {...p.event};
    if (ev.isRefunded || ev.isVoided) {
      // TAS-614: same key as the main path, so a callback on the original
      // transaction never collides with the payment itself.
      ev.txId = `${p.event.txId}__${ev.isVoided ? "void" : "refund"}`;
      // A reversal smaller than what this attempt took leaves it as it is.
      const prev = prevSnap.exists ? (prevSnap.data() || {}) as Data : {};
      const paid = Number(prev.amountCents) || 0;
      const txs = (prev.transactions && typeof prev.transactions === "object") ? prev.transactions as Data : {};
      const after = refundedTotal({
        ...txs,
        [ev.txId]: {kind: ev.isVoided ? "void" : "refund", reversalCents: ev.reversalCents ?? ev.amountCents,
          cumulative: !!ev.cumulativeReversal},
      });
      if (!ev.isVoided && paid > 0 && after < paid) ev.partialReversal = true;
    }
    applyHistoryEventTx(tx, ref, prevSnap, base, ev, p.now);
  });
}

/**
 * After TAS-586 suspended the delegates of a fully refunded request
 * (`delegate_requests/{id}.refundSuspension`), copy the count onto the
 * history entry for display. Each side writes only its own collection.
 */
export async function recordRefundSuspensionInHistory(
  db: Db,
  requestId: string,
  ref: admin.firestore.DocumentReference,
): Promise<void> {
  const req = await db.collection("delegate_requests").doc(requestId).get();
  const rs = req.get("refundSuspension");
  const n = rs && typeof rs === "object" ? Number((rs as Data).suspended) : NaN;
  if (!Number.isFinite(n) || n <= 0) return;
  const cur = await ref.get();
  if (!cur.exists) return;
  await ref.set({delegatesSuspended: n}, {merge: true});
}
