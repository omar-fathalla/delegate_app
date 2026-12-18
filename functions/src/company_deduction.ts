/**
 * TAS-711 (user decision 6 Dec 2026): «يخصم من الشركة».
 *
 * approveCompanyDeductionRequest: the super admin (only) approves a
 * company_deduction new_delegate or renewal. One transaction:
 * - the request becomes approved + paymentStatus "paid" (method stays
 *   company_deduction, billedToCompany: true): every reader of "paid" keeps
 *   working, the app's old versions included (Grok points 3, 4, 6);
 * - the coverage of the period is claimed "paid" (method company_deduction),
 *   after the same already_covered check as a Paymob quote (Grok point 3);
 * - the amount (computeQuote: the server's prorated price, Grok point 7) is
 *   added to company_billing/{companyUID}, one entry per delegate.
 * Then applyPaidRequest writes the subscription map on the delegate docs (and
 * lifts the expiry hold of a current-period renewal), and a new_delegate gets
 * the same follow-ups as the Paymob auto-approval (users/{uid}, notifications).
 * A rejection stays the app's existing reject (nothing is billed).
 *
 * settleCompanyBalance: «تم التحصيل», the super admin records that the
 * company paid its balance: the balance goes back to zero (company_billing_logic).
 * It never suspends anyone.
 *
 * Deploy: functions:tashil-mobile-notifications:approveCompanyDeductionRequest,
 *         functions:tashil-mobile-notifications:settleCompanyBalance
 */
import * as admin from "firebase-admin";
import * as functions from "firebase-functions/v1";
import {FieldValue, Timestamp} from "firebase-admin/firestore";
import {approverRoleFromClaims, reasonMessage} from "./approve_delegate_documents_logic";
import {ApprovalError, ApprovalExtras} from "./delegate_approval_tx";
import {Blocked, approveNewDelegateOnServer, runAutoApproveFollowUps} from "./paymob_auto_approve";
import {autoApproveReasonText} from "./paymob_auto_approve_logic";
import {
  BillingInput,
  COMPANY_BILLING,
  balanceAfterApproval,
  billingEntries,
  currentCycle,
  planSettlement,
  settleReasonMessage,
} from "./company_billing_logic";
import {QuoteError, applyPaidRequest, computeQuote, planCompanyDeductionCoverageTx} from "./subscription_jobs";
import {
  PAYMENT_METHOD_COMPANY_DEDUCTION,
  REQUEST_TYPE_RENEWAL,
  Quote,
  billingMonth,
  isCompanyDeduction,
} from "./subscription_logic";
import {requestTypeOf} from "./request_type";

type Db = admin.firestore.Firestore;
type Data = Record<string, unknown>;

const opts = {timeoutSeconds: 120, memory: "256MB" as const};

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/** Thrown by the approval: reason + Arabic message for the app. */
export class DeductionError extends Error {
  constructor(public readonly reason: string, public readonly code: functions.https.FunctionsErrorCode = "failed-precondition") {
    super(reason);
  }
}

const QUOTE_MESSAGES: Record<string, string> = {
  not_found: "لم يتم العثور على الطلب.",
  not_payable: "الطلب لم يعد قيد المراجعة.",
  period_mismatch: "فترة الاشتراك في الطلب انتهت. يعمل المشرف طلباً جديداً.",
  no_delegates: "الطلب لا يحتوي على مناديب.",
  too_many_delegates: "عدد المناديب في الطلب أكبر من المسموح.",
  free_period: "الاشتراك مجاني في هذه الفترة، فلا يوجد مبلغ يُخصم من الشركة.",
  already_covered: "أحد المناديب مشترك بالفعل في هذه الفترة بطلب آخر (دفع إلكتروني أو خصم سابق).",
  wrong_company: "أحد المناديب لا يخص شركة هذا الطلب.",
  not_app_added: "أحد المناديب لم يُضف من التطبيق، فلا يُجدَّد اشتراكه من هنا.",
  creator_missing: "صاحب الطلب لم يعد موجوداً، فلا يُعتمد الطلب.",
  creator_wrong_company: "صاحب الطلب لم يعد تابعاً لهذه الشركة.",
  creator_wrong_org: "صاحب الطلب لم يعد تابعاً لهذه السلسلة.",
  delegates_changed: "قائمة المناديب في الطلب اتغيرت.",
  not_company_deduction: "هذا الطلب ليس «يخصم من الشركة».",
  checkout_open: "عليه محاولة دفع إلكتروني مفتوحة، فلا يُعتمد بالخصم من الشركة.",
  request_not_pending: "الطلب لم يعد قيد المراجعة.",
  delegate_deleted: "المندوب اتحذف قبل اعتماد الطلب، فمايتعتمدش.",
  not_super_admin: "اعتماد «يخصم من الشركة» للسوبر أدمن فقط.",
};

export function deductionMessage(reason: string): string {
  if (QUOTE_MESSAGES[reason]) return QUOTE_MESSAGES[reason];
  // An approval refusal (approveRequestTx), else a server pre-check (Blocked).
  const approval = reasonMessage(reason);
  return approval !== reasonMessage("") ? approval : autoApproveReasonText(reason);
}

function billingRef(db: Db, companyUID: string) {
  return db.collection(COMPANY_BILLING).doc(companyUID);
}

/** The item names: a new_delegate is its own delegate, a renewal lists them. */
function billingItems(requestId: string, data: Data, quote: Quote): BillingInput["items"] {
  const names = new Map<string, string>();
  if (Array.isArray(data.items)) {
    for (const i of data.items as Data[]) names.set(str(i.uid), str(i.fullName));
  }
  if (requestTypeOf(data) === "new_delegate") names.set(requestId, str(data.fullName));
  return quote.items.map((i) => ({
    uid: i.uid,
    fullName: names.get(i.uid) || "",
    amountCents: Math.round(i.fee * 100),
  }));
}

/**
 * The billing part of the approval, inside its transaction (beforeWrites of
 * approveRequestTx, or the renewal's own transaction). All reads first.
 */
export function companyDeductionExtras(
  db: Db,
  input: {requestId: string; quote: Quote; billing: BillingInput; now: Date},
): (tx: admin.firestore.Transaction, req: admin.firestore.DocumentData) => Promise<ApprovalExtras> {
  return async (tx, req) => {
    if (!isCompanyDeduction(req)) throw new DeductionError("not_company_deduction");
    if (str(req.paymentStatus) === "paid") throw new DeductionError("not_payable");
    if (req.paymobCheckout) throw new DeductionError("checkout_open");
    if (str(req.status) !== "pending") throw new DeductionError("request_not_pending");
    const {requestId, quote, billing, now} = input;
    const ref = billingRef(db, billing.companyUID);
    const balanceSnap = await tx.get(ref);
    const balance = balanceSnap.exists ? (balanceSnap.data() || {}) : null;
    const uids = quote.items.map((i) => i.uid);
    // Last read (it may write: it finalizes an abandoned request).
    const claim = await planCompanyDeductionCoverageTx(tx, db, requestId, quote.periodCode, uids, now);
    const at = Timestamp.fromDate(now);
    const names = new Map(billing.items.map((i) => [i.uid, i.fullName]));
    return {
      write: () => {
        claim();
        tx.set(ref, {
          ...balanceAfterApproval(balance, billing),
          lastBilledAt: at,
          updatedAt: FieldValue.serverTimestamp(),
        }, {merge: true});
        for (const e of billingEntries(billing, currentCycle(balance))) {
          tx.set(ref.collection("entries").doc(e.id), {...e.data, approvedAt: at});
        }
      },
      requestFields: {
        paymentStatus: "paid",
        billedToCompany: true,
        isDeductedFromCompany: true,
        billedAt: at,
        billedAmountCents: quote.amountCents,
        paidAt: at,
        periodCode: quote.periodCode,
        amountDue: quote.amount,
        fee: quote.amount,
        remainingMonths: quote.remainingMonths,
        items: quote.items.map((i) => ({uid: i.uid, fullName: names.get(i.uid) || "", fee: i.fee})),
        quotedAt: at,
        applyState: "pending",
        paymentError: FieldValue.delete(),
        needsReview: FieldValue.delete(),
      },
      delegateFields: {
        "subscription.paymentStatus": "paid",
        "subscription.paymentMethod": PAYMENT_METHOD_COMPANY_DEDUCTION,
      },
    };
  };
}

export interface ApproveOutcome {
  ok: true;
  alreadyApproved: boolean;
  requestType: string;
  amountCents: number;
  delegates: number;
}

/** The whole approval (callable body without auth). Throws DeductionError. */
export async function approveCompanyDeduction(
  db: Db, requestId: string, caller: {uid: string; name: string}, now = new Date(),
): Promise<ApproveOutcome> {
  const reqRef = db.collection("delegate_requests").doc(requestId);
  let computed: Awaited<ReturnType<typeof computeQuote>>;
  try {
    computed = await computeQuote(db, requestId, now);
  } catch (e) {
    if (!(e instanceof QuoteError)) throw e;
    if (e.reason === "already_paid" || e.reason === "not_payable") {
      // A retry after a success: nothing more to do.
      const cur = (await reqRef.get()).data() || {};
      if (isCompanyDeduction(cur) && cur.status === "approved" && str(cur.paymentStatus) === "paid") {
        // A crash after the transaction: finish what did not run (both are idempotent).
        if (str(cur.applyState) !== "applied") await applyPaidRequest(db, requestId, now);
        if (str(cur.autoApproveFollowUps) === "pending") await runAutoApproveFollowUps(db, requestId, now);
        return {ok: true, alreadyApproved: true, requestType: requestTypeOf(cur),
          amountCents: Number(cur.billedAmountCents) || 0, delegates: 0};
      }
    }
    throw new DeductionError(e.reason);
  }
  const {data, quote, type} = computed;
  if (!isCompanyDeduction(data)) throw new DeductionError("not_company_deduction");
  if (data.paymobCheckout) throw new DeductionError("checkout_open");
  const billing: BillingInput = {
    companyUID: str(data.companyUID),
    companyName: str(data.companyName),
    organizationUID: str(data.organizationUID),
    organizationName: str(data.organizationName),
    requestId,
    requestType: type,
    periodCode: quote.periodCode,
    month: billingMonth(now),
    items: billingItems(requestId, data, quote),
    approvedByUid: caller.uid,
    approvedByName: caller.name,
  };
  const extras = companyDeductionExtras(db, {requestId, quote, billing, now});

  if (type === REQUEST_TYPE_RENEWAL) {
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(reqRef);
      const req = snap.data() || {};
      // Grok point 2: the delegates priced by computeQuote must still be the request's.
      if (!sameDelegates(req, quote.items.map((i) => i.uid))) throw new DeductionError("delegates_changed");
      const x = await extras(tx, req);
      x.write();
      tx.update(reqRef, {
        ...x.requestFields,
        status: "approved",
        reviewedBy: caller.name,
        reviewedByUid: caller.uid,
        reviewedAt: now.toISOString(),
        updatedAt: FieldValue.serverTimestamp(),
      });
    });
    await applyPaidRequest(db, requestId, now);
    await notifyRenewalApproved(db, requestId, data, quote);
  } else {
    try {
      const r = await approveNewDelegateOnServer(db, requestId, data, now, {
        actor: {kind: "company_deduction", uid: caller.uid},
        reviewerName: caller.name,
        beforeWrites: extras,
      });
      if (r.alreadyApproved) {
        return {ok: true, alreadyApproved: true, requestType: type, amountCents: 0, delegates: 0};
      }
    } catch (e) {
      if (e instanceof Blocked || e instanceof ApprovalError) throw new DeductionError(e.reason);
      throw e;
    }
    await applyPaidRequest(db, requestId, now);
    await runAutoApproveFollowUps(db, requestId, now);
  }
  console.log(JSON.stringify({event: "company_deduction_approved", requestId, requestType: type,
    companyUID: billing.companyUID, amountCents: quote.amountCents, delegates: quote.items.length}));
  return {ok: true, alreadyApproved: false, requestType: type, amountCents: quote.amountCents,
    delegates: quote.items.length};
}

/** The renewal's delegates (coveredDelegateUids, else items) are exactly `uids`. */
export function sameDelegates(req: Data, uids: string[]): boolean {
  const list = Array.isArray(req.coveredDelegateUids) && req.coveredDelegateUids.length ?
    (req.coveredDelegateUids as unknown[]).map(str) :
    Array.isArray(req.items) ? (req.items as Data[]).map((i) => str(i.uid)) : [];
  const a = [...new Set(list)].sort();
  const b = [...new Set(uids)].sort();
  return a.length === b.length && a.every((u, i) => u === b[i]);
}

/** Approvals older than this whose apply did not finish are picked up by the 15-minute job. */
export const UNFINISHED_APPLY_AFTER_MS = 5 * 60 * 1000;

/**
 * Grok review on 43ffb862, point 1: after this many failed tries the job
 * stops retrying a request (applyState "failed" + needsReview), so one
 * request that always fails no longer takes a slot of the batch every run.
 * 5 tries, one every 15 minutes: about an hour and a quarter.
 */
export const MAX_FINISH_ATTEMPTS = 5;

/** What one failed try writes on the request (pure, unit-tested). */
export function finishFailureUpdate(prevAttempts: unknown, error: string): {
  applyAttempts: number; applyError: string; gaveUp: boolean; applyState?: "failed"; needsReview?: true;
} {
  const n = Number(prevAttempts);
  const attempts = (Number.isFinite(n) && n > 0 ? Math.floor(n) : 0) + 1;
  const applyError = `finish_failed: ${error}`.slice(0, 300);
  if (attempts < MAX_FINISH_ATTEMPTS) return {applyAttempts: attempts, applyError, gaveUp: false};
  return {applyAttempts: attempts, applyError, gaveUp: true, applyState: "failed", needsReview: true};
}

/** The steps the job runs on one request; tests replace them to simulate a crash. */
export interface FinishSteps {
  apply: (db: Db, requestId: string, now: Date) => Promise<unknown>;
  followUps: (db: Db, requestId: string, now: Date) => Promise<unknown>;
}

const DEFAULT_FINISH_STEPS: FinishSteps = {apply: applyPaidRequest, followUps: runAutoApproveFollowUps};

/**
 * Grok point 1: an approval whose transaction ran but whose apply crashed
 * (approved + paid, applyState pending) is finished here: the delegates'
 * hold is lifted, the follow-ups run and the renewal notice is sent. All
 * three are idempotent. Runs from reconcileSubscriptionPaymentsScheduled.
 * Only approved + paid requests are read (review on 43ffb862, point 1), and
 * a request that fails MAX_FINISH_ATTEMPTS times leaves the job with
 * applyState "failed" + needsReview, so it never blocks the others.
 */
export async function finishUnfinishedCompanyDeductions(
  db: Db, now = new Date(), steps: FinishSteps = DEFAULT_FINISH_STEPS,
): Promise<number> {
  // Equality filters only: served by the single-field indexes, no composite index.
  const snap = await db.collection("delegate_requests")
    .where("paymentMethod", "==", PAYMENT_METHOD_COMPANY_DEDUCTION)
    .where("applyState", "==", "pending")
    .where("status", "==", "approved")
    .where("paymentStatus", "==", "paid")
    .limit(100).get();
  let finished = 0;
  for (const d of snap.docs) {
    const data = d.data();
    const billedAt = data.billedAt && typeof data.billedAt.toDate === "function" ? data.billedAt.toDate() as Date : null;
    if (billedAt && now.getTime() - billedAt.getTime() < UNFINISHED_APPLY_AFTER_MS) continue;
    try {
      await steps.apply(db, d.id, now);
      if (str(data.autoApproveFollowUps) === "pending") await steps.followUps(db, d.id, now);
      if (requestTypeOf(data) === REQUEST_TYPE_RENEWAL) {
        const items = Array.isArray(data.items) ? data.items as Data[] : [];
        await notifyRenewalApproved(db, d.id, data, {items} as unknown as Quote);
      }
      finished++;
    } catch (e) {
      const error = e instanceof Error ? e.message : String(e);
      const f = finishFailureUpdate(data.applyAttempts, error);
      console.error(JSON.stringify({event: f.gaveUp ? "company_deduction_finish_gave_up" : "company_deduction_finish_error",
        requestId: d.id, attempts: f.applyAttempts, error}));
      try {
        // Only while the apply is still pending: a concurrent success (the callable) wins.
        await db.runTransaction(async (tx) => {
          const cur = await tx.get(d.ref);
          if (str(cur.get("applyState")) !== "pending") return;
          const update: Data = {applyAttempts: f.applyAttempts, applyError: f.applyError,
            updatedAt: FieldValue.serverTimestamp()};
          if (f.gaveUp) Object.assign(update, {applyState: f.applyState, needsReview: f.needsReview});
          tx.update(d.ref, update);
        });
      } catch (w) {
        console.error(JSON.stringify({event: "company_deduction_finish_mark_error", requestId: d.id,
          error: w instanceof Error ? w.message : String(w)}));
      }
    }
  }
  return finished;
}

/** gRPC ALREADY_EXISTS, what create() throws on an existing doc. */
const ALREADY_EXISTS = 6;

/**
 * The renewal notice, written once (review on 43ffb862, point 2): create(),
 * so a retry by the job never turns a notice the supervisor already read
 * back into an unread one with a new date.
 */
async function notifyRenewalApproved(db: Db, requestId: string, data: Data, quote: Quote): Promise<void> {
  const sup = str(data.supervisorUid);
  if (!sup) return;
  try {
    await db.collection("notifications").doc(`company_deduction_renewal_${requestId}`).create({
      type: "subscription_approved",
      senderName: "الإدارة العامة",
      senderRole: "superAdmin",
      isRead: false,
      delegateUid: sup,
      requestId,
      title: "تم اعتماد تجديد الاشتراك",
      body: `تم اعتماد تجديد اشتراك ${quote.items.length} مندوب بالخصم من حساب الشركة.`,
      createdAt: FieldValue.serverTimestamp(),
    });
  } catch (e) {
    if ((e as {code?: unknown}).code === ALREADY_EXISTS) return;
    throw e;
  }
}

async function callerName(db: Db, uid: string): Promise<string> {
  const u = (await db.collection("users").doc(uid).get()).data() || {};
  return String(u.fullName ?? u.name ?? u.displayName ?? "").trim().slice(0, 120) || "السوبر أدمن";
}

function requireSuperAdmin(ctx: functions.https.CallableContext, fn: string): string {
  if (!ctx.auth || ctx.auth.token.firebase?.sign_in_provider === "anonymous") {
    throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.", {reason: "sign_in_required"});
  }
  if (!ctx.app) console.warn(`${fn}: no App Check token (monitoring only)`);
  if (approverRoleFromClaims(ctx.auth.token) !== "super_admin") {
    throw new functions.https.HttpsError("permission-denied", deductionMessage("not_super_admin"),
      {reason: "not_super_admin"});
  }
  return ctx.auth.uid;
}

export const approveCompanyDeductionRequest = functions
  .region("us-central1")
  .runWith(opts)
  .https.onCall(async (data, ctx) => {
    const uid = requireSuperAdmin(ctx, "approveCompanyDeductionRequest");
    const requestId = str((data as Data | null)?.requestId);
    if (!requestId || requestId.includes("/")) {
      throw new functions.https.HttpsError("invalid-argument", "بيانات الطلب غير مكتملة.", {reason: "bad_request_id"});
    }
    const db = admin.firestore();
    try {
      return await approveCompanyDeduction(db, requestId, {uid, name: await callerName(db, uid)});
    } catch (e) {
      if (e instanceof DeductionError) {
        throw new functions.https.HttpsError(e.code, deductionMessage(e.reason), {reason: e.reason});
      }
      throw e;
    }
  });

/** «تم التحصيل» (callable body without auth). */
export async function settleCompanyBalanceTx(
  db: Db, input: {companyUID: string; expectedBalanceCents: number; note: string},
  caller: {uid: string; name: string},
): Promise<{ok: true; amountCents: number; settlementId: string}> {
  const ref = billingRef(db, input.companyUID);
  const settlementRef = ref.collection("settlements").doc();
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const plan = planSettlement(snap.exists ? (snap.data() || {}) : null, input.expectedBalanceCents);
    if (!plan.ok) throw new DeductionError(plan.reason);
    const at = FieldValue.serverTimestamp();
    tx.set(ref, {...plan.balance, lastSettledAt: at, updatedAt: at}, {merge: true});
    tx.set(settlementRef, {
      ...plan.settlement,
      note: input.note,
      settledByUid: caller.uid,
      settledByName: caller.name,
      settledAt: at,
    });
    return {ok: true as const, amountCents: Number(plan.settlement.amountCents), settlementId: settlementRef.id};
  });
}

export const settleCompanyBalance = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 60, memory: "256MB" as const})
  .https.onCall(async (data, ctx) => {
    const uid = requireSuperAdmin(ctx, "settleCompanyBalance");
    const d = (data || {}) as Data;
    const companyUID = str(d.companyUID);
    const expected = Number(d.expectedBalanceCents);
    if (!companyUID || companyUID.includes("/") || !Number.isInteger(expected) || expected <= 0) {
      throw new functions.https.HttpsError("invalid-argument", "بيانات التحصيل غير مكتملة.", {reason: "bad_input"});
    }
    const note = str(d.note).slice(0, 300);
    const db = admin.firestore();
    try {
      const r = await settleCompanyBalanceTx(db, {companyUID, expectedBalanceCents: expected, note},
        {uid, name: await callerName(db, uid)});
      console.log(JSON.stringify({event: "company_balance_settled", companyUID, amountCents: r.amountCents}));
      return r;
    } catch (e) {
      if (e instanceof DeductionError) {
        throw new functions.https.HttpsError("failed-precondition", settleReasonMessage(e.reason), {reason: e.reason});
      }
      throw e;
    }
  });
