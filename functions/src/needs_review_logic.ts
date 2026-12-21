/**
 * TAS-984: «محتاج مراجعة» in the super admin's subscription financial report.
 *
 * `needsReview: true` on a delegate_requests doc does not mean one thing
 * (Grok review, TAS-984 point 1): this pure classifier says WHY a request is
 * flagged, what money is at stake, and which decisions are allowed. The list
 * callable and the resolve callable both use it, so the card shows only the
 * buttons the server will accept.
 *
 * Decisions record what the super admin did outside the system; no money is
 * moved here:
 *  - "refunded" («تم الاسترداد»): the money went back to the payer outside
 *    the system (or Paymob already reversed it).
 *  - "credit" («تحويل الرصيد»): the amount is kept as a credit for the
 *    company (company_billing/{companyUID}.creditBalanceCents, its own field,
 *    never mixed with the deduction debt `balanceCents`, Grok point 5).
 *
 * | reason                  | amount                            | actions          | request after the decision |
 * |-------------------------|-----------------------------------|------------------|----------------------------|
 * | payment_after_reversal  | open superseded records           | refunded, credit | status kept                |
 * | reversed                | the reversal (already refunded)   | refunded         | status kept                |
 * | duplicate_payment       | sum of duplicatePayments          | refunded, credit | status kept (paid, active) |
 * | rejected_after_paid     | paymob.amountCents                | refunded, credit | open -> cancelled          |
 * | coverage_held_elsewhere | paymob.amountCents                | refunded, credit | open -> cancelled          |
 * | delegate_deleted        | paymob.amountCents / amountPaid   | refunded, credit | open -> cancelled          |
 * | late_paymob_event       | the event's amount (info)         | refunded         | status kept                |
 * | apply_failed            | 0 (needs a re-apply, not a refund)| none             | -                          |
 * | auto_approve_blocked    | 0 (the normal manual approval)    | none             | - (hidden once approved)   |
 * | superseded_payment      | open superseded records           | refunded, credit | request untouched          |
 * | unknown                 | 0                                 | none             | -                          |
 */

export type ReviewAction = "refunded" | "credit";

export type ReviewReason =
  | "payment_after_reversal"
  | "reversed"
  | "duplicate_payment"
  | "rejected_after_paid"
  | "coverage_held_elsewhere"
  | "delegate_deleted"
  | "late_paymob_event"
  | "apply_failed"
  | "auto_approve_blocked"
  | "superseded_payment"
  | "unknown";

export interface ReviewClassification {
  reason: ReviewReason;
  amountCents: number;
  actions: ReviewAction[];
  /** The decision closes an open request (cancelled + coverage released). */
  closesRequest: boolean;
  /** false: the request is not shown (resolved, or not a money matter). */
  listed: boolean;
}

type Data = Record<string, unknown>;

/** A paymob_superseded_payments record still waiting for its refund. */
export interface OpenSuperseded {
  id: string;
  amountCents: number;
}

const BOTH: ReviewAction[] = ["refunded", "credit"];
/** paymentError values where no money was taken (subscription_jobs). */
const NO_MONEY_ERRORS = new Set(["", "payment_failed", "refunded", "voided", "expired", "cancelled",
  "staff_rejected"]);
const OPEN_STATUSES = new Set(["", "pending", "action_required"]);

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

function cents(v: unknown): number {
  const n = Number(v);
  return Number.isFinite(n) && n > 0 ? Math.round(n) : 0;
}

function obj(v: unknown): Data | null {
  return v && typeof v === "object" && !Array.isArray(v) ? v as Data : null;
}

/** What the request's own Paymob payment took, in piastres. */
export function paidCentsOf(data: Data): number {
  const paymob = obj(data.paymob);
  const fromPaymob = paymob && paymob.success !== false ? cents(paymob.amountCents) : 0;
  if (fromPaymob) return fromPaymob;
  const amountPaid = Number(data.amountPaid);
  return Number.isFinite(amountPaid) && amountPaid > 0 ? Math.round(amountPaid * 100) : 0;
}

function sumSuperseded(open: OpenSuperseded[]): number {
  return open.reduce((s, r) => s + cents(r.amountCents), 0);
}

function result(reason: ReviewReason, amountCents: number, actions: ReviewAction[],
  closesRequest = false, listed = true): ReviewClassification {
  return {reason, amountCents, actions, closesRequest, listed};
}

/**
 * Classify one request. `open` are its paymob_superseded_payments records
 * with needs_refund == true (Grok point 3: the same money may be in both).
 */
export function classifyNeedsReview(data: Data, open: OpenSuperseded[] = []): ReviewClassification {
  const flagged = data.needsReview === true;
  if (!flagged) {
    // A superseded record whose request is no longer flagged (e.g. a clean
    // payment after a refund cleared the mark): the money is still owed.
    return open.length
      ? result("superseded_payment", sumSuperseded(open), BOTH)
      : result("unknown", 0, [], false, false);
  }
  if (obj(data.reviewResolution)) return result("unknown", 0, [], false, false);

  const pay = str(data.paymentStatus);
  const status = str(data.status);
  const isOpen = OPEN_STATUSES.has(status);
  const paidCents = paidCentsOf(data);

  if (data.refusedAfterReversal === true) {
    const amount = sumSuperseded(open) || cents((Array.isArray(data.eventsAfterReversal) ?
      (data.eventsAfterReversal as Data[]).filter((e) => str(e.kind) === "refused_success")
        .reduce((s, e) => s + cents(e.amountCents), 0) : 0));
    return result("payment_after_reversal", amount, BOTH);
  }
  if (pay === "refunded" || pay === "voided") {
    // Grok point 1: the money is back already; a credit would pay it twice.
    const reversal = obj(data.reversal) || obj(data.laterPaymobEvent);
    return result("reversed", cents(reversal?.amountCents) || paidCents, ["refunded"]);
  }
  if (pay === "paid" && Array.isArray(data.duplicatePayments) && data.duplicatePayments.length) {
    // The request itself is fine (its delegates stay active): only the extra
    // payment is owed back.
    const dup = (data.duplicatePayments as Data[]).reduce((s, d) => s + cents(d?.amountCents), 0);
    return result("duplicate_payment", dup || sumSuperseded(open), BOTH);
  }
  if (pay === "failed" && !NO_MONEY_ERRORS.has(str(data.paymentError)) && paidCents) {
    return result("rejected_after_paid", paidCents, BOTH, isOpen);
  }
  if (pay === "paid" && str(data.paymentError) === "coverage_held_elsewhere" && status !== "approved") {
    return result("coverage_held_elsewhere", paidCents, BOTH, isOpen);
  }
  if (str(data.autoApproveBlocked) === "delegate_deleted" && pay === "paid" && status !== "approved") {
    return result("delegate_deleted", paidCents, BOTH, isOpen);
  }
  const later = obj(data.laterPaymobEvent);
  if (pay === "paid" && later) {
    return result("late_paymob_event", cents(later.amountCents), ["refunded"]);
  }
  if (str(data.applyState) === "failed" || str(data.applyError) !== "") {
    return result("apply_failed", 0, []);
  }
  if (str(data.autoApproveBlocked) !== "") {
    // Grok point 2: a blocked auto-approval that staff approved by hand is
    // no money matter any more; while pending it waits for that approval.
    return result("auto_approve_blocked", 0, [], false, status !== "approved");
  }
  if (open.length) return result("superseded_payment", sumSuperseded(open), BOTH);
  return result("unknown", 0, []);
}

export type ResolvePlan =
  | {ok: false; reason: string}
  | {ok: true; classification: ReviewClassification; amountCents: number};

/** Is `action` allowed on this request right now (read inside the transaction)? */
export function planResolve(
  data: Data | null, open: OpenSuperseded[], action: string, companyUID: string,
): ResolvePlan {
  if (action !== "refunded" && action !== "credit") return {ok: false, reason: "bad_action"};
  if (!data) return {ok: false, reason: "not_found"};
  if (obj(data.reviewResolution) && open.length === 0) return {ok: false, reason: "already_resolved"};
  const c = classifyNeedsReview(data, open);
  if (!c.listed || (data.needsReview !== true && open.length === 0)) {
    return {ok: false, reason: "already_resolved"};
  }
  if (!c.actions.includes(action as ReviewAction)) {
    return {ok: false, reason: action === "credit" && c.reason === "reversed" ? "already_reversed" : "action_not_allowed"};
  }
  if (action === "credit") {
    if (!companyUID) return {ok: false, reason: "no_company"};
    if (c.amountCents <= 0) return {ok: false, reason: "no_amount"};
  }
  return {ok: true, classification: c, amountCents: c.amountCents};
}

const MESSAGES: Record<string, string> = {
  bad_action: "الإجراء غير معروف.",
  bad_request_id: "بيانات الطلب غير مكتملة.",
  not_found: "لم يتم العثور على الطلب.",
  already_resolved: "الطلب ده اتراجع خلاص.",
  already_reversed: "المبلغ اترجع من Paymob بالفعل، فمينفعش يتحوّل رصيد.",
  action_not_allowed: "الإجراء ده مش متاح للطلب ده.",
  no_company: "الطلب مش مربوط بشركة، فمينفعش يتحوّل رصيد.",
  no_amount: "مفيش مبلغ يتحوّل رصيد.",
  not_super_admin: "مراجعة الطلبات المدفوعة للسوبر أدمن فقط.",
};

export function resolveMessage(reason: string): string {
  return MESSAGES[reason] || "تعذر تسجيل القرار.";
}
