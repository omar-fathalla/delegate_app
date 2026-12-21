import {COMPANY_ADMIN_HR_ROLES, isFreeChainMethod} from "./free_chain_logic";
import * as admin from "firebase-admin";
import {autoApprovePaidNewDelegate} from "./paymob_auto_approve";
import {FieldValue, Timestamp} from "firebase-admin/firestore";
import {
  PaymentStatus,
  Period,
  Quote,
  QuoteOptions,
  REQUEST_TYPE_NEW,
  REQUEST_TYPE_RENEWAL,
  coveredUids,
  isAppAddedRegistration,
  isFreePromotion,
  isAwaitingPaymentExpired,
  parsePeriodCode,
  parseAdvanceRenewalConfig,
  parseFreePromotionLastDay,
  parseSubscriptionReminderDays,
  parseGraceReminderDays,
  previousPeriod,
  isGraceReminderDay,
  isAdvanceRenewalOpen,
  periodOf,
  nextPeriod,
  isWithinSubscriptionGrace,
  isSubscriptionReminderDay,
  isPeriodFreePromotion,
  cairoDate,
  quoteFor,
  resolvePayablePeriod,
  toCents,
  requestCoversPeriod,
  isPaymobPayableMethod,
  isCompanyDeduction,
  PAYMENT_METHOD_COMPANY_DEDUCTION,
  MAX_DELEGATES_PER_RENEWAL,
  type AdvanceRenewalConfig,
} from "./subscription_logic";
import {holdsMode, HOLDS_MODE_AUTHORITATIVE, isActionableStatus} from "./holds";
import {
  applyHistoryEventTx, baseFieldsFromRequest, closeCurrentAttemptTx, historyRef, recordRefundSuspensionInHistory,
  refundedTotal,
} from "./payment_history";
import {freeChainIds, mirrorUserStatusPlan} from "./company_chain_autolink_logic";
import {M1_SOURCE, M2_SOURCE, planExpiryHoldWrite, shouldShadowReactivateAfterExpiryClear} from "./subscription_holds";
import {
  REMINDER_RUNS,
  groupUncoveredDelegatesByCompany,
  expandReminderDeliveryUids,
  recipientUidsForSubscriptionReminder,
  supervisorCompanyInboxKey,
  subscriptionReminderAlertDoc,
  reminderRunId,
  reminderNotificationId,
  ReminderKind,
  type SubscriptionInvoiceUserCandidate,
} from "./subscription_reminder_logic";
import {requestTypeOf, requestTypeValue} from "./request_type";

type Db = admin.firestore.Firestore;
type Data = Record<string, unknown>;

const REQUESTS = "delegate_requests";
const RUNS = "subscription_suspension_runs";
const EVENTS = "subscription_payment_events";
const COVERAGE = "subscription_coverage";
const SUPER_ADMIN_ROLE = "super-admin";
const BATCH_LIMIT = 400;
const IN_LIMIT = 30;

function chunks<T>(list: T[], size: number): T[][] {
  const out: T[][] = [];
  for (let i = 0; i < list.length; i += size) out.push(list.slice(i, i + size));
  return out;
}

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/** Attach timestamps and turn a null statusReason into a delete (authoritative). */
function withWriteMeta(update: Data, ts: FirebaseFirestore.FieldValue): Data {
  const out: Data = {...update, updatedAt: ts};
  if (out.statusReason === null) out.statusReason = FieldValue.delete();
  return out;
}

/** Batched writer that commits every BATCH_LIMIT operations. */
class Batcher {
  private batch: admin.firestore.WriteBatch;
  private count = 0;
  writes = 0;
  constructor(private db: Db) {
    this.batch = db.batch();
  }
  async update(ref: admin.firestore.DocumentReference, data: Data): Promise<void> {
    this.batch.update(ref, data as admin.firestore.UpdateData<admin.firestore.DocumentData>);
    this.count++;
    this.writes++;
    if (this.count >= BATCH_LIMIT) await this.flush();
  }
  async set(ref: admin.firestore.DocumentReference, data: Data): Promise<void> {
    this.batch.set(ref, data);
    this.count++;
    this.writes++;
    if (this.count >= BATCH_LIMIT) await this.flush();
  }
  async flush(): Promise<void> {
    if (this.count === 0) return;
    await this.batch.commit();
    this.batch = this.db.batch();
    this.count = 0;
  }
}

/** Uids of every delegate created by an approved app new_delegate request. */
export async function appAddedDelegateUids(db: Db): Promise<Map<string, Data>> {
  const snap = await db.collection(REQUESTS)
    .where("requestType", "==", REQUEST_TYPE_NEW)
    .where("status", "==", "approved")
    .get();
  const out = new Map<string, Data>();
  for (const doc of snap.docs) {
    if (isAppAddedRegistration(doc.id, doc.data())) out.set(doc.id, doc.data());
  }
  return out;
}

/** Uids paid (or waived, for a free period) for `period`. */
export async function coveredDelegateUids(
  db: Db,
  period: Period,
  lastDay?: string,
): Promise<Set<string>> {
  const snap = await db.collection(REQUESTS).where("periodCode", "==", period.code).get();
  const out = new Set<string>();
  for (const doc of snap.docs) {
    if (requestCoversPeriod(doc.data(), period.code, lastDay)) {
      for (const uid of coveredUids(doc.id, doc.data())) out.add(uid);
    }
  }
  return out;
}

async function delegateDocsFor(db: Db, uids: string[]) {
  const docs: admin.firestore.QueryDocumentSnapshot[] = [];
  for (const part of chunks(uids, IN_LIMIT)) {
    const snap = await db.collectionGroup("delegates").where("uid", "in", part).get();
    docs.push(...snap.docs);
  }
  return docs;
}

/** organizations/{org}/companies/{co}/delegates/{uid} -> org, else "". */
export function chainOfDelegateDoc(ref: admin.firestore.DocumentReference): string {
  const parts = ref.path.split("/");
  return parts.length === 6 && parts[0] === "organizations" && parts[2] === "companies" ? parts[1] : "";
}

/** Free chains (فتح الله): config/subscriptions.freeChainOrgUids + org flags. */
async function loadFreeChainSet(db: Db): Promise<Set<string>> {
  const [cfg, orgs] = await Promise.all([
    db.doc("config/subscriptions").get(),
    db.collection("organizations").get(),
  ]);
  return freeChainIds(
    cfg.exists ? (cfg.data() as Data) : null,
    orgs.docs.map((d) => ({id: d.id, data: (d.data() || {}) as Data})),
  );
}

/**
 * Authoritative mode only: mirror subscription_expired onto users/{uid}.
 * Suspends the login only when the delegate has no active free-chain copy
 * (فتح الله works without paying); reactivates only a login this job
 * suspended (statusReason subscription_expired). Shadow: no writes.
 */
async function mirrorUsersForExpiry(
  db: Db,
  writer: Batcher,
  uids: string[],
  op: "suspend" | "reactivate",
  freeChains: Set<string>,
  mode: string,
): Promise<number> {
  if (mode !== HOLDS_MODE_AUTHORITATIVE || uids.length === 0) return 0;
  const docs = await delegateDocsFor(db, uids);
  const freeActive = new Set<string>();
  for (const d of docs) {
    const org = chainOfDelegateDoc(d.ref);
    const st = str(d.get("status")).toLowerCase();
    if (org && freeChains.has(org) && (st === "active" || st === "approved")) {
      freeActive.add(str(d.get("uid")) || d.ref.id);
    }
  }
  const refs = uids.map((u) => db.doc(`users/${u}`));
  let n = 0;
  for (let i = 0; i < refs.length; i += 100) {
    const snaps = await db.getAll(...refs.slice(i, i + 100));
    for (const snap of snaps) {
      if (!snap.exists) continue;
      const update = mirrorUserStatusPlan({
        op,
        user: (snap.data() || {}) as Data,
        hasActiveFreeChainCopy: freeActive.has(snap.id),
      });
      if (!update) continue;
      await writer.update(snap.ref, {
        ...update,
        ...(update.statusReason === null ? {statusReason: FieldValue.delete()} : {}),
        updatedAt: FieldValue.serverTimestamp(),
      });
      n++;
    }
  }
  return n;
}

export interface SuspensionResult {
  periodCode: string;
  skipped?: "free_promotion" | "grace_period";
  appAdded: number;
  covered: number;
  candidates: number;
  suspendedDocs: number;
  suspendedUsers: number;
  alreadySuspended: number;
  /** Expiry holds removed because the uid is already covered for this period. */
  clearedHolds?: number;
  /** Copies in free chains (فتح الله) left active. */
  skippedFreeChainDocs?: number;
  /** users/{uid} logins reactivated (authoritative mode). */
  reactivatedUsers?: number;
}

/**
 * Adds a subscription_expired hold on every app-added delegate that has no
 * paid subscription for the current period, through holds.ts. Web delegates
 * are never selected. Holds stack: a manual / admin suspension is not
 * overwritten; the expiry hold is added beside it. Shadow mode (default)
 * does not write status, statusReason, or users/{uid}. Idempotent: an
 * existing expiry hold is left as it is. Do not deploy
 * suspendExpiredSubscriptions with this change.
 */
export async function runSubscriptionSuspension(db: Db, now: Date): Promise<SuspensionResult> {
  const period = periodOf(now);
  const base: SuspensionResult = {
    periodCode: period.code, appAdded: 0, covered: 0, candidates: 0,
    suspendedDocs: 0, suspendedUsers: 0, alreadySuspended: 0,
  };
  const publicCfg = await loadPublicSubscriptionConfig(db);
  if (isFreePromotion(now, {freePromotionLastDay: publicCfg.freePromotionLastDay})) {
    const res = {...base, skipped: "free_promotion" as const};
    console.log(JSON.stringify({event: "subscription_suspension", ...res}));
    return res;
  }
  const inGrace = isWithinSubscriptionGrace(now);
  const appAdded = await appAddedDelegateUids(db);
  const covered = await coveredDelegateUids(db, period, publicCfg.freePromotionLastDay);
  const candidates = inGrace ? [] : [...appAdded.keys()].filter((uid) => !covered.has(uid));
  const res: SuspensionResult = {
    ...base,
    appAdded: appAdded.size,
    covered: covered.size,
    candidates: candidates.length,
    ...(inGrace ? {skipped: "grace_period" as const} : {}),
  };
  const ts = FieldValue.serverTimestamp();
  const writer = new Batcher(db);
  const at = now.toISOString();
  const mode = holdsMode();
  const freeChains = await loadFreeChainSet(db);
  const suspendedUids = new Set<string>();
  let skippedFreeChainDocs = 0;

  for (const doc of await delegateDocsFor(db, candidates)) {
    // فتح الله (free chains) never needs payment: leave that copy active.
    if (freeChains.has(chainOfDelegateDoc(doc.ref))) {
      skippedFreeChainDocs++;
      continue;
    }
    const planned = planExpiryHoldWrite({
      data: (doc.data() || {}) as Data,
      op: "add",
      at,
      actor: "system",
      source: M1_SOURCE,
      periodCode: period.code,
      mode,
    });
    if (!planned.ok) continue;
    if (planned.unchanged) {
      res.alreadySuspended++;
      continue;
    }
    await writer.update(doc.ref, withWriteMeta({
      ...planned.update,
      "subscription.suspendedForPeriod": period.code,
      "subscription.suspendedAt": ts,
    }, ts));
    if (planned.plan.history && Object.keys(planned.plan.history).length) {
      await writer.set(doc.ref.collection("statusHistory").doc(), {
        ...planned.plan.history,
        writtenAt: ts,
      });
    }
    res.suspendedDocs++;
    suspendedUids.add(str(doc.get("uid")) || doc.ref.id);
  }
  res.skippedFreeChainDocs = skippedFreeChainDocs;
  // Prepaid / already-covered app-added uids: drop a leftover expiry hold
  // (e.g. advance renewal paid in the previous period). Shadow mode still
  // does not write users/{uid}, but it does reactivate when no holds remain
  // (same as M2), unless a legacy non-expiry suspension is present.
  let clearedHolds = 0;
  const coveredList = [...covered];
  for (const doc of await delegateDocsFor(db, coveredList)) {
    const uid = str(doc.get("uid")) || doc.ref.id;
    if (!appAdded.has(uid)) continue;
    const planned = planExpiryHoldWrite({
      data: (doc.data() || {}) as Data,
      op: "remove",
      at,
      actor: "system",
      source: M1_SOURCE,
      periodCode: period.code,
      mode,
      inferLegacyExpiry: true,
    });
    const nextSub = doc.get("nextSubscription") as Data | undefined;
    const promote = nextSub && str(nextSub.periodCode) === period.code ? {
      subscription: nextSub,
      nextSubscription: FieldValue.delete(),
    } : {};
    if ((!planned.ok || planned.unchanged) && !Object.keys(promote).length) continue;
    const update: Data = {...(planned.ok && !planned.unchanged ? planned.update : {}), ...promote};
    // Shadow: same as M2 — a prepaid delegate must not stay suspended
    // after the expiry hold is cleared and the paid period is promoted.
    if (planned.ok && shouldShadowReactivateAfterExpiryClear(
      (doc.data() || {}) as Data,
      planned.plan.derivedStatus,
    )) {
      update.status = "active";
      update.statusReason = FieldValue.delete();
    }
    await writer.update(doc.ref, withWriteMeta(update, ts));
    if (planned.ok && !planned.unchanged && planned.plan.history && Object.keys(planned.plan.history).length) {
      await writer.set(doc.ref.collection("statusHistory").doc(), {
        ...planned.plan.history,
        writtenAt: ts,
      });
    }
    if (planned.ok && !planned.unchanged) clearedHolds++;
  }
  res.clearedHolds = clearedHolds;
  // users/{uid}: authoritative mode only (tashil-dev). Shadow writes nothing.
  res.suspendedUsers = await mirrorUsersForExpiry(db, writer, [...suspendedUids], "suspend", freeChains, mode);
  res.reactivatedUsers = await mirrorUsersForExpiry(
    db, writer, coveredList.filter((u) => appAdded.has(u)), "reactivate", freeChains, mode);
  await writer.flush();
  await db.collection(RUNS).doc(`${period.code}_${now.toISOString().slice(0, 10)}`).set({
    ...res, ranAt: ts,
  }, {merge: true});
  console.log(JSON.stringify({event: "subscription_suspension", ...res}));
  return res;
}

export class QuoteError extends Error {
  constructor(public reason: string) {
    super(reason);
  }
}

/**
 * Authoritative amount for a payable request. Engineering's Paymob module
 * must call this when creating the Paymob order and charge exactly
 * `amountCents` (EGP piasters). Never trust an amount from the client.
 */
/**
 * Read-only quote for the confirmation sheet. Does not claim coverage or
 * write the request. Expires stale awaiting-payment coverage so a preview
 * cannot be blocked by a request that already passed its checkout TTL.
 */
export async function previewRenewalQuote(
  db: Db,
  opts: {companyUID: string; organizationUID?: string; uids: string[]; at: Date; periodCode?: string},
): Promise<Quote> {
  const seen = new Set<string>();
  const uids: string[] = [];
  for (const raw of opts.uids) {
    const uid = str(raw);
    if (!uid || seen.has(uid)) continue;
    seen.add(uid);
    uids.push(uid);
  }
  if (uids.length === 0) throw new QuoteError("no_delegates");
  if (uids.length > MAX_DELEGATES_PER_RENEWAL) throw new QuoteError("too_many_delegates");
  const companyUID = str(opts.companyUID);
  if (!companyUID) throw new QuoteError("wrong_company");
  const data: Data = {
    companyUID,
    organizationUID: str(opts.organizationUID),
    requestType: REQUEST_TYPE_RENEWAL,
  };
  await assertRenewable(db, data, uids);
  const publicCfg = await loadPublicSubscriptionConfig(db);
  // Empty periodCode falls back to the current cycle only. The app must
  // still send the selected period so an advance renewal (next cycle)
  // is not quoted as the current one.
  const requested = str(opts.periodCode) || periodOf(opts.at).code;
  const payable = resolvePayablePeriod(opts.at, requested, publicCfg.advance);
  if (!payable) throw new QuoteError("period_mismatch");
  const quoteOpts = await loadDevQuoteOptions(db, data);
  const quote = quoteFor(uids, opts.at, {
    ...quoteOpts,
    periodCode: payable.code,
    freePromotionLastDay: publicCfg.freePromotionLastDay,
  });
  if (quote.amountCents <= 0) throw new QuoteError("free_period");
  await db.runTransaction(async (tx) => {
    await assertNotAlreadyCovered(tx, db, "_preview_", quote.periodCode, uids, opts.at);
  });
  return quote;
}

export async function quoteSubscriptionRequest(db: Db, requestId: string, at: Date): Promise<Quote> {
  const {data, uids, quote} = await computeQuote(db, requestId, at);
  // TAS-711 (Grok point 1): a company_deduction request is approved by the
  // super admin, never paid online: no checkout, and a Paymob payment on it
  // is refused by the webhook (then refunded like any not_payable one).
  if (!isPaymobPayableMethod(data.paymentMethod)) throw new QuoteError("not_payable");
  await db.runTransaction(async (tx) => {
    await assertNotAlreadyCovered(tx, db, requestId, quote.periodCode, uids, at);
    await persistRecomputedQuote(tx, db, requestId, data, quote, at);
    claimCoverage(tx, db, requestId, quote.periodCode, uids, "pending");
  });
  return quote;
}

/**
 * TAS-711 (Grok point 7): the checks and the authoritative amount of a
 * payable request, with no write. quoteSubscriptionRequest (Paymob) and the
 * company_deduction approval share it.
 */
export async function computeQuote(
  db: Db, requestId: string, at: Date,
): Promise<{data: Data; uids: string[]; type: string; quote: Quote}> {
  const snap = await db.collection(REQUESTS).doc(requestId).get();
  if (!snap.exists) throw new QuoteError("not_found");
  const data = snap.data() as Data;
  const status = str(data.paymentStatus) as PaymentStatus;
  if (status === "paid") throw new QuoteError("already_paid");
  const requestStatus = str(data.status);
  if (requestStatus === "rejected" || requestStatus === "cancelled") throw new QuoteError("not_payable");
  // TAS-586 (Grok review 4): an approved request is never paid again (after a
  // refund the delegate pays through a new renewal).
  if (requestStatus === "approved") throw new QuoteError("not_payable");
  // failed / expired / refunded / voided: coverage was released; the same
  // (still pending) request may be paid again.
  if (!["pending", "failed", "expired", "refunded", "voided"].includes(status)) throw new QuoteError("not_payable");
  const type = requestTypeOf(data);
  if (type !== REQUEST_TYPE_NEW && type !== REQUEST_TYPE_RENEWAL) throw new QuoteError("not_payable");
  // TAS-727: a free_chain request is never priced (waived by verifyFreeChainRequest).
  if (isFreeChainMethod(data)) throw new QuoteError("not_payable");
  const publicCfg = await loadPublicSubscriptionConfig(db);
  const payable = resolvePayablePeriod(at, str(data.periodCode), publicCfg.advance);
  if (!payable) throw new QuoteError("period_mismatch");
  const uids = coveredUids(requestId, data);
  if (uids.length === 0) throw new QuoteError("no_delegates");
  if (uids.length > MAX_DELEGATES_PER_RENEWAL) throw new QuoteError("too_many_delegates");
  await assertCreatorScope(db, data);
  if (type === REQUEST_TYPE_RENEWAL) await assertRenewable(db, data, uids);
  const quoteOpts = await loadDevQuoteOptions(db, data);
  const quote = quoteFor(uids, at, {
    ...quoteOpts,
    periodCode: payable.code,
    freePromotionLastDay: publicCfg.freePromotionLastDay,
  });
  if (quote.amountCents <= 0) throw new QuoteError("free_period");
  return {data, uids, type, quote};
}

function projectIdOf(): string {
  const fromApp = admin.apps.length ? str(admin.app().options.projectId) : "";
  return fromApp || str(process.env.GCLOUD_PROJECT || process.env.GCP_PROJECT);
}

/** Load tashil-dev-only free-period bypass flags. Never returns bypass data on prod. */
async function loadDevQuoteOptions(db: Db, data: Data): Promise<QuoteOptions> {
  const projectId = projectIdOf();
  const companyUID = str(data.companyUID);
  const opts: QuoteOptions = {projectId, companyUID};
  if (projectId !== "tashil-dev") return opts;
  const org = str(data.organizationUID);
  const [cfg, co] = await Promise.all([
    db.doc("config/subscription_dev").get(),
    companyUID && org
      ? db.doc(`organizations/${org}/companies/${companyUID}`).get()
      : Promise.resolve(null),
  ]);
  if (cfg.exists) {
    const list = cfg.get("bypassFreePeriodForCompanyUIDs");
    if (Array.isArray(list)) opts.bypassCompanyUIDs = list.map((v: unknown) => str(v)).filter(Boolean);
  }
  if (co && co.exists && co.get("subscriptionFreePeriodEnded") === true) {
    opts.companyFreePeriodEnded = true;
  }
  return opts;
}

async function loadPublicSubscriptionConfig(db: Db): Promise<{
  advance: AdvanceRenewalConfig;
  freePromotionLastDay: string;
  reminderDays: number;
  graceReminderDays: number[];
}> {
  const snap = await db.doc("config/subscriptions").get();
  const raw = snap.exists ? (snap.data() as Record<string, unknown>) : null;
  return {
    advance: parseAdvanceRenewalConfig(raw),
    freePromotionLastDay: parseFreePromotionLastDay(raw),
    reminderDays: parseSubscriptionReminderDays(raw),
    graceReminderDays: parseGraceReminderDays(raw),
  };
}

export interface ReminderResult {
  endingPeriodCode: string;
  nextPeriodCode: string;
  /** pre_end (before the period ends) or grace (1–15 Jan / Jul). */
  reminderKind?: ReminderKind;
  skipped?: "free_promotion" | "not_reminder_day" | "no_uncovered";
  reminderDays: number;
  /** Distinct reminder recipients (supervisor uids + fallback inbox keys). */
  supervisors: number;
  /** Companies with at least one uncovered app-added delegate. */
  companies?: number;
  /** Notifications written by this run (fixed ids already present are skipped). */
  notifications: number;
  /** Fixed-id notifications already present from an earlier, partial run. */
  alreadyNotified?: number;
  uncoveredDelegates: number;
  /** Uncovered app-added delegates left out: every chain copy is a free chain (فتح الله). */
  skippedNonBillableDelegates?: number;
}

/**
 * Supervisor reminders, once per company per live supervisor (fan-out to each
 * supervisor uid, else `supervisor_{companyUID}`). Not
 * `delegate_requests.supervisorUid`.
 * - pre_end: `reminderDays` before the current period ends; counts app-added
 *   delegates without paid coverage for the *next* period.
 * - grace (TAS-560): `graceReminderDays` before the first suspension day
 *   (default 10 and 15 Jan / Jul); counts coverage for the *current* period.
 * Only delegates the suspension job would hold are counted: a delegate whose
 * every chain copy is a free chain (فتح الله) is left out, as in
 * runSubscriptionSuspension. Idempotent per target period, kind and day, and
 * notification ids are fixed, so a rerun never sends twice.
 */
export async function runSubscriptionReminders(db: Db, now: Date): Promise<ReminderResult> {
  const publicCfg = await loadPublicSubscriptionConfig(db);
  const current = periodOf(now);
  let kind: ReminderKind | null = null;
  if (isSubscriptionReminderDay(now, publicCfg.reminderDays)) kind = "pre_end";
  else if (isGraceReminderDay(now, publicCfg.graceReminderDays)) kind = "grace";
  const target = kind === "grace" ? current : nextPeriod(current);
  const ending = kind === "grace" ? previousPeriod(current) : current;
  const base: ReminderResult = {
    endingPeriodCode: ending.code,
    nextPeriodCode: target.code,
    ...(kind ? {reminderKind: kind} : {}),
    reminderDays: publicCfg.reminderDays,
    supervisors: 0,
    notifications: 0,
    uncoveredDelegates: 0,
  };
  if (!kind) {
    const res = {...base, skipped: "not_reminder_day" as const};
    console.log(JSON.stringify({event: "subscription_reminder", ...res}));
    return res;
  }
  if (isPeriodFreePromotion(target, publicCfg.freePromotionLastDay)) {
    const res = {...base, skipped: "free_promotion" as const};
    console.log(JSON.stringify({event: "subscription_reminder", ...res}));
    return res;
  }
  const dayKey = isoReminderDay(now);
  const runRef = db.collection(REMINDER_RUNS).doc(reminderRunId(target.code, kind, dayKey));
  const prior = await runRef.get();
  if (prior.exists && prior.get("notifications") > 0) {
    const res: ReminderResult = {
      endingPeriodCode: String(prior.get("endingPeriodCode") || ending.code),
      nextPeriodCode: String(prior.get("nextPeriodCode") || target.code),
      reminderKind: kind,
      reminderDays: Number(prior.get("reminderDays")) || publicCfg.reminderDays,
      supervisors: Number(prior.get("supervisors")) || 0,
      companies: Number(prior.get("companies")) || undefined,
      notifications: Number(prior.get("notifications")) || 0,
      uncoveredDelegates: Number(prior.get("uncoveredDelegates")) || 0,
    };
    console.log(JSON.stringify({event: "subscription_reminder", ...res, idempotent: true}));
    return res;
  }

  const appAdded = await appAddedDelegateUids(db);
  const covered = await coveredDelegateUids(db, target, publicCfg.freePromotionLastDay);
  const uncovered = [...appAdded.keys()].filter((uid) => !covered.has(uid));
  // Same rule as runSubscriptionSuspension: only non-free chain copies get a hold.
  const freeChains = await loadFreeChainSet(db);
  const billable = new Set<string>();
  for (const doc of await delegateDocsFor(db, uncovered)) {
    if (freeChains.has(chainOfDelegateDoc(doc.ref))) continue;
    // Pending / rejected copies get no hold in runSubscriptionSuspension
    // (status_not_actionable), so they must not trigger a suspension warning.
    if (!isActionableStatus(doc.get("status"))) continue;
    billable.add(str(doc.get("uid")) || doc.ref.id);
  }
  const skippedNonBillableDelegates = uncovered.length - uncovered.filter((u) => billable.has(u)).length;
  let uncoveredDelegates = 0;
  const uncoveredEntries: {companyUID: unknown; organizationUID?: unknown; organizationId?: unknown}[] = [];
  for (const uid of uncovered) {
    if (!billable.has(uid)) continue;
    const req = appAdded.get(uid) || {};
    uncoveredDelegates++;
    if (!str(req.companyUID)) continue;
    uncoveredEntries.push({
      companyUID: req.companyUID,
      organizationUID: req.organizationUID,
      organizationId: req.organizationId,
    });
  }
  const groups = groupUncoveredDelegatesByCompany(uncoveredEntries);
  if (groups.size === 0) {
    const res = {...base, uncoveredDelegates, skippedNonBillableDelegates, skipped: "no_uncovered" as const};
    await runRef.set({...res, ranAt: FieldValue.serverTimestamp()}, {merge: true});
    console.log(JSON.stringify({event: "subscription_reminder", ...res}));
    return res;
  }

  const companyUIDs = [...groups.keys()];
  const {
    byCompany: supervisorsByCompany,
    lookupFailedCompanyUids,
    partialLookupCompanyUids,
  } = await loadCompanySupervisorCandidates(db, companyUIDs);

  const endingWasFree = isPeriodFreePromotion(ending, publicCfg.freePromotionLastDay);
  const payableNow = kind === "grace" || isAdvanceRenewalOpen(now, publicCfg.advance, current);
  const planned: {ref: admin.firestore.DocumentReference; data: Data}[] = [];
  const uniqueRecipients = new Set<string>();
  for (const g of groups.values()) {
    if (g.orgConflict) {
      console.warn(JSON.stringify({
        event: "subscription_reminder_org_conflict",
        companyUID: g.companyUID,
        organizationUIDs: g.organizationUIDs,
      }));
    }
    const candidates = supervisorsByCompany.get(g.companyUID) || [];
    const recipientUids = expandReminderDeliveryUids({
      companyUID: g.companyUID,
      organizationUID: g.organizationUID,
      candidates,
      partialLookupRecovery: partialLookupCompanyUids.has(g.companyUID),
    });
    const inboxKey = supervisorCompanyInboxKey(g.companyUID);
    if (
      recipientUids.length === 1 && recipientUids[0] === inboxKey &&
      lookupFailedCompanyUids.has(g.companyUID)
    ) {
      console.error(JSON.stringify({
        event: "subscription_reminder_supervisor_lookup_failed",
        companyUID: g.companyUID,
        companyUIDs: [g.companyUID],
        fallbackInbox: inboxKey,
        fallbackDueToLookupFailure: true,
      }));
    }
    for (const recipientUid of recipientUids) {
      uniqueRecipients.add(recipientUid);
      const doc = subscriptionReminderAlertDoc({
        recipientUid,
        organizationUID: g.organizationUID,
        companyUID: g.companyUID,
        endingPeriod: ending,
        nextPeriod: target,
        uncoveredCount: g.count,
        reminderDays: publicCfg.reminderDays,
        kind,
        endingWasFree,
        payableNow,
      });
      const id = reminderNotificationId({
        targetPeriodCode: target.code, kind, cairoDay: dayKey, companyUID: g.companyUID, recipientUid,
      });
      planned.push({ref: db.collection("notifications").doc(id), data: doc});
    }
  }
  const writer = new Batcher(db);
  let notifications = 0;
  let alreadyNotified = 0;
  for (const part of chunks(planned, IN_LIMIT)) {
    const snaps = await db.getAll(...part.map((p) => p.ref));
    for (let i = 0; i < part.length; i++) {
      if (snaps[i].exists) {
        alreadyNotified++;
        continue;
      }
      await writer.set(part[i].ref, {...part[i].data, createdAt: FieldValue.serverTimestamp()});
      notifications++;
    }
  }
  await writer.flush();
  const res: ReminderResult = {
    ...base,
    supervisors: uniqueRecipients.size,
    companies: groups.size,
    notifications,
    alreadyNotified,
    uncoveredDelegates,
    skippedNonBillableDelegates,
  };
  await runRef.set({...res, ranAt: FieldValue.serverTimestamp()}, {merge: true});
  console.log(JSON.stringify({event: "subscription_reminder", ...res}));
  return res;
}

function isoReminderDay(now: Date): string {
  const d = cairoDate(now);
  return `${d.year}-${String(d.month).padStart(2, "0")}-${String(d.day).padStart(2, "0")}`;
}

export interface SupervisorCandidateLookup {
  byCompany: Map<string, SubscriptionInvoiceUserCandidate[]>;
  lookupFailedCompanyUids: Set<string>;
  companyUidFieldChunkFailed: Set<string>;
  companyIdFieldIngested: Set<string>;
  /** companyUID chunk failed; supervisors recovered via companyId field. */
  partialLookupCompanyUids: Set<string>;
}

/**
 * Loads user docs that may be supervisor recipients. Avoids stacking two `in`
 * filters (company × role), which exceeds Firestore's 30-disjunction cap when
 * 16+ companies are due the same day. Role and active-state filtering happen in
 * recipientUidsForSubscriptionReminder.
 */
export async function loadCompanySupervisorCandidates(
  db: Db,
  companyUIDs: string[],
): Promise<SupervisorCandidateLookup> {
  const out = new Map<string, SubscriptionInvoiceUserCandidate[]>();
  const lookupFailedCompanyUids = new Set<string>();
  const companyUidFieldChunkFailed = new Set<string>();
  const companyIdFieldIngested = new Set<string>();
  const seenDocIds = new Set<string>();
  const uniqueCompanies = [...new Set(companyUIDs.filter(Boolean))];
  const ingest = (doc: admin.firestore.QueryDocumentSnapshot, viaField: "companyUID" | "companyId") => {
    if (seenDocIds.has(doc.id)) return;
    seenDocIds.add(doc.id);
    const co = str(doc.get("companyUID") || doc.get("companyId"));
    if (!co) return;
    if (viaField === "companyId") companyIdFieldIngested.add(co);
    const list = out.get(co) || [];
    list.push({
      uid: doc.id,
      role: doc.get("role"),
      companyUID: doc.get("companyUID"),
      companyId: doc.get("companyId"),
      organizationUID: doc.get("organizationUID"),
      organizationId: doc.get("organizationId"),
      isActive: doc.get("isActive"),
      status: doc.get("status"),
    });
    out.set(co, list);
  };
  const runChunkedInQuery = async (field: "companyUID" | "companyId") => {
    for (const part of chunks(uniqueCompanies, IN_LIMIT)) {
      try {
        const snap = await db.collection("users").where(field, "in", part).get();
        for (const doc of snap.docs) ingest(doc, field);
      } catch (err) {
        for (const co of part) {
          lookupFailedCompanyUids.add(co);
          if (field === "companyUID") companyUidFieldChunkFailed.add(co);
        }
        console.error(JSON.stringify({
          event: "subscription_reminder_supervisor_lookup_failed",
          field,
          companyUIDs: part,
          fallbackDueToLookupFailure: false,
          error: String(err),
        }));
      }
    }
  };
  const partialLookupCompanyUids = new Set<string>();
  await runChunkedInQuery("companyUID");
  await runChunkedInQuery("companyId");
  for (const co of companyUidFieldChunkFailed) {
    const candidates = out.get(co);
    if (!candidates?.length) continue;
    if (!companyIdFieldIngested.has(co)) continue;
    partialLookupCompanyUids.add(co);
    const recipients = recipientUidsForSubscriptionReminder({companyUID: co, candidates});
    const inbox = supervisorCompanyInboxKey(co);
    const supervisorRecipientCount = recipients.filter((u) => u !== inbox).length;
    console.log(JSON.stringify({
      event: "subscription_reminder_supervisor_lookup_partial",
      companyUID: co,
      companyUIDChunkFailed: true,
      companyIdChunkSucceeded: true,
      supervisorRecipientCount,
    }));
  }
  return {
    byCompany: out,
    lookupFailedCompanyUids,
    companyUidFieldChunkFailed,
    companyIdFieldIngested,
    partialLookupCompanyUids,
  };
}

/**
 * The request creator (users/{supervisorUid}) must belong to the request's
 * company; missing or empty companyUID is a denial. Super-admin is exempt.
 * Server-side counterpart of createDelegateRequestOk:
 * - org-admin (isOa): own organization and own company;
 * - company staff (isCoStaff: supervisor, company admin, HR): own company,
 *   on any chain (decision 2026-11-17; since TAS-254 every new delegate is
 *   requested on the base chain, TAS-725);
 * - any other role: organization and company, as before.
 */
export async function assertCreatorScope(db: Db, request: Data): Promise<void> {
  const creatorUid = str(request.supervisorUid);
  if (!creatorUid) throw new QuoteError("creator_missing");
  const snap = await db.collection("users").doc(creatorUid).get();
  if (!snap.exists) throw new QuoteError("creator_missing");
  const role = str(snap.get("role"));
  if (role === SUPER_ADMIN_ROLE) return;
  const creatorOrg = str(snap.get("organizationUID") || snap.get("organizationId"));
  const creatorCompany = str(snap.get("companyUID") || snap.get("companyId"));
  const requestOrg = str(request.organizationUID || request.organizationId);
  const requestCompany = str(request.companyUID || request.companyId);
  if (!COMPANY_ADMIN_HR_ROLES.has(role) && (!creatorOrg || creatorOrg !== requestOrg)) {
    throw new QuoteError("creator_wrong_org");
  }
  if (!creatorCompany || creatorCompany !== requestCompany) throw new QuoteError("creator_wrong_company");
}

export function coverageDocId(periodCode: string, uid: string): string {
  return `${periodCode}_${uid}`;
}

function coverageRef(db: Db, periodCode: string, uid: string) {
  return db.collection(COVERAGE).doc(coverageDocId(periodCode, uid));
}

function asDate(v: unknown): Date | null {
  if (v instanceof Date && !isNaN(v.getTime())) return v;
  if (v && typeof v === "object" && typeof (v as {toDate?: () => Date}).toDate === "function") {
    const d = (v as {toDate: () => Date}).toDate();
    return isNaN(d.getTime()) ? null : d;
  }
  if (typeof v === "string" || typeof v === "number") {
    const d = new Date(v);
    return isNaN(d.getTime()) ? null : d;
  }
  if (v && typeof v === "object" && typeof (v as {seconds?: number}).seconds === "number") {
    return new Date((v as {seconds: number}).seconds * 1000);
  }
  return null;
}

export function quotedAtOf(data: Data): Date | null {
  return asDate(data.quotedAt) || asDate(data.updatedAt) || asDate(data.createdAt) || asDate(data.createdAtServer);
}

function coverageBlocks(other: admin.firestore.DocumentSnapshot, now: Date): boolean {
  if (!other.exists) return false;
  const paymentStatus = str(other.get("paymentStatus"));
  // A paid request always blocks, even if staff later set status to
  // cancelled or rejected. Payment, not status, is the coverage source.
  if (paymentStatus === "paid") return true;
  const status = str(other.get("status"));
  if (status === "cancelled" || status === "rejected" || status === "expired") return false;
  if (paymentStatus === "expired" || paymentStatus === "failed" || paymentStatus === "waived" || paymentStatus === "not_required") {
    return false;
  }
  if (paymentStatus !== "pending") return false;
  if (isAwaitingPaymentExpired((other.data() || {}) as Data, now)) return false;
  return true;
}

export type TerminalReason = "staff_rejected" | "expired" | "cancelled";

function applyTerminalUpdate(
  tx: admin.firestore.Transaction,
  db: Db,
  requestId: string,
  data: Data,
  reason: TerminalReason,
): void {
  const paymentStatus = reason === "expired" ? "expired" : "failed";
  const update: admin.firestore.UpdateData<admin.firestore.DocumentData> = {
    paymentStatus,
    paymentError: reason,
    updatedAt: FieldValue.serverTimestamp(),
  };
  if (reason === "staff_rejected" && str(data.status) !== "rejected") update.status = "rejected";
  if (reason === "cancelled" && str(data.status) !== "cancelled") update.status = "cancelled";
  if (reason === "expired" && str(data.status) !== "expired") update.status = "expired";
  tx.update(db.collection(REQUESTS).doc(requestId), update);
  // TAS-591: close the current checkout attempt in the company's payment history.
  closeCurrentAttemptTx(tx, db, requestId, data, reason);
}

export async function readCoverageSnaps(
  tx: admin.firestore.Transaction,
  db: Db,
  periodCode: string,
  uids: string[],
): Promise<admin.firestore.DocumentSnapshot[]> {
  const snaps: admin.firestore.DocumentSnapshot[] = [];
  for (const uid of uids) {
    snaps.push(await tx.get(coverageRef(db, periodCode, uid)));
  }
  return snaps;
}

/**
 * Release a coverage claim only when this request still owns it. A late
 * finalize or failed Paymob callback must not overwrite a newer request's
 * claim. All snaps must have been read before any write in this transaction.
 */
export function releaseCoverageIfOwned(
  tx: admin.firestore.Transaction,
  db: Db,
  requestId: string,
  periodCode: string,
  uids: string[],
  snaps: admin.firestore.DocumentSnapshot[],
): void {
  for (let i = 0; i < uids.length; i++) {
    const uid = uids[i];
    const cov = snaps[i];
    if (!cov || !cov.exists) continue;
    if (str(cov.get("requestId")) !== requestId) continue;
    tx.set(coverageRef(db, periodCode, uid), {
      requestId,
      uid,
      periodCode,
      status: "failed",
      updatedAt: FieldValue.serverTimestamp(),
    });
  }
}

function canClaimCoverage(snap: admin.firestore.DocumentSnapshot | undefined, requestId: string): boolean {
  if (!snap || !snap.exists) return true;
  const owner = str(snap.get("requestId"));
  if (!owner || owner === requestId) return true;
  const status = str(snap.get("status"));
  return status === "failed";
}

/**
 * Mark a renewal terminal (rejected / cancelled / expired) and release its
 * coverage so the same uids can be renewed again. No-op for paid requests.
 */
export async function finalizeTerminalRenewal(db: Db, requestId: string, reason: TerminalReason): Promise<void> {
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(db.collection(REQUESTS).doc(requestId));
    if (!snap.exists) return;
    const data = snap.data() as Data;
    if (requestTypeOf(data) !== REQUEST_TYPE_RENEWAL) return;
    if (str(data.paymentStatus) === "paid") return;
    const periodCode = str(data.periodCode);
    const uids = coveredUids(requestId, data);
    const covs = periodCode && uids.length ? await readCoverageSnaps(tx, db, periodCode, uids) : [];
    applyTerminalUpdate(tx, db, requestId, data, reason);
    if (periodCode && uids.length) releaseCoverageIfOwned(tx, db, requestId, periodCode, uids, covs);
  });
}

/**
 * Body of the `finalizeSubscriptionRenewalOnStatus` trigger. Exported so
 * tests can drive the same rejected→cancelled re-fire path without standing
 * up the functions emulator.
 */
export async function finalizeRenewalOnStatusChange(
  db: Db,
  requestId: string,
  before: Data,
  after: Data,
): Promise<void> {
  if (requestTypeOf(after) !== REQUEST_TYPE_RENEWAL) return;
  const status = str(after.status);
  if (status !== "rejected" && status !== "cancelled") return;
  const payment = str(after.paymentStatus);
  if (payment === "paid" || payment === "expired") return;
  if (payment === "failed" && str(after.paymentError) === (status === "rejected" ? "staff_rejected" : "cancelled")) {
    return;
  }
  const beforeStatus = str(before.status);
  if (beforeStatus === status && payment !== "pending") return;
  await finalizeTerminalRenewal(db, requestId, status === "rejected" ? "staff_rejected" : "cancelled");
}

/**
 * Scheduled / test hook: expire pending renewals whose quote is no longer
 * valid (end of the Cairo month it was quoted in, or the period end,
 * whichever comes first) and finish rejected/cancelled ones whose payment
 * is still pending.
 */
export async function expireAbandonedRenewals(db: Db, now: Date): Promise<{scanned: number, expired: number, finalized: number}> {
  const snap = await db.collection(REQUESTS)
    .where("requestType", "==", REQUEST_TYPE_RENEWAL)
    .where("paymentStatus", "==", "pending")
    .get();
  let expired = 0;
  let finalized = 0;
  let advance: AdvanceRenewalConfig | undefined;
  for (const doc of snap.docs) {
    const data = doc.data() as Data;
    const payment = str(data.paymentStatus);
    const status = str(data.status);
    if (payment === "paid" || payment === "expired") continue;
    if (status === "rejected" && payment === "pending") {
      await finalizeTerminalRenewal(db, doc.id, "staff_rejected");
      finalized++;
      continue;
    }
    if (status === "cancelled" && payment === "pending") {
      await finalizeTerminalRenewal(db, doc.id, "cancelled");
      finalized++;
      continue;
    }
    if (payment !== "pending") continue;
    // TAS-711 (Grok point 6): a company_deduction renewal waits for the super
    // admin, not for a checkout. It expires only once its period can no
    // longer be paid, never after the checkout TTL or at the month end.
    if (isCompanyDeduction(data)) {
      advance ??= (await loadPublicSubscriptionConfig(db)).advance;
      if (!resolvePayablePeriod(now, str(data.periodCode), advance)) {
        await finalizeTerminalRenewal(db, doc.id, "expired");
        expired++;
      }
      continue;
    }
    if (isAwaitingPaymentExpired(data, now)) {
      await finalizeTerminalRenewal(db, doc.id, "expired");
      expired++;
    }
  }
  return {scanned: snap.size, expired, finalized};
}

/**
 * Transactional: a uid already on another pending or paid renewal for this
 * period cannot be quoted (or later charged) again. Cancelled, rejected,
 * failed, and expired requests do not block a retry. An abandoned pending
 * request past its coverage expiry is finalized in this transaction and
 * does not block. The same request may be re-quoted (refreshing expiry).
 */
async function assertNotAlreadyCovered(
  tx: admin.firestore.Transaction,
  db: Db,
  requestId: string,
  periodCode: string,
  uids: string[],
  now: Date,
): Promise<void> {
  const others = new Map<string, admin.firestore.DocumentSnapshot>();
  const coverageByUid = new Map<string, admin.firestore.DocumentSnapshot>();
  for (const uid of uids) {
    const cov = await tx.get(coverageRef(db, periodCode, uid));
    coverageByUid.set(uid, cov);
    if (!cov.exists) continue;
    const otherId = str(cov.get("requestId"));
    if (!otherId || otherId === requestId) continue;
    if (!others.has(otherId)) {
      others.set(otherId, await tx.get(db.collection(REQUESTS).doc(otherId)));
    }
  }
  for (const [otherId, other] of others) {
    if (!other.exists) continue;
    const data = (other.data() || {}) as Data;
    const status = str(data.status);
    const payment = str(data.paymentStatus);
    const otherUids = coveredUids(otherId, data).filter((u) => uids.includes(u));
    const release = () => {
      if (!periodCode || !otherUids.length) return;
      const owned: string[] = [];
      const snaps: admin.firestore.DocumentSnapshot[] = [];
      for (const uid of otherUids) {
        const snap = coverageByUid.get(uid);
        if (!snap) continue;
        owned.push(uid);
        snaps.push(snap);
      }
      releaseCoverageIfOwned(tx, db, otherId, periodCode, owned, snaps);
    };
    if (status === "rejected" && payment === "pending") {
      applyTerminalUpdate(tx, db, otherId, data, "staff_rejected");
      release();
      continue;
    }
    if (status === "cancelled" && payment === "pending") {
      applyTerminalUpdate(tx, db, otherId, data, "cancelled");
      release();
      continue;
    }
    if (payment === "pending" && isAwaitingPaymentExpired(data, now)) {
      applyTerminalUpdate(tx, db, otherId, data, "expired");
      release();
      continue;
    }
    if (coverageBlocks(other, now)) throw new QuoteError("already_covered");
  }
}

function claimCoverage(
  tx: admin.firestore.Transaction,
  db: Db,
  requestId: string,
  periodCode: string,
  uids: string[],
  status: "pending" | "paid" | "failed",
  method?: string,
): void {
  for (const uid of uids) {
    tx.set(coverageRef(db, periodCode, uid), {
      requestId,
      uid,
      periodCode,
      status,
      ...(method ? {method} : {}),
      updatedAt: FieldValue.serverTimestamp(),
    });
  }
}

/**
 * TAS-711 (Grok point 3): the coverage part of a company_deduction approval,
 * inside the approval transaction. A pending company_deduction request
 * never claims coverage, so the approval checks it here (another paid or
 * live Paymob request for the same delegate wins: already_covered) and
 * claims it "paid" with method company_deduction: every reader of a paid
 * coverage (billing_counter, id_review_restore, doc re-upload) keeps working.
 *
 * assertNotAlreadyCovered may write (it finalizes an abandoned request), so
 * the caller does all its other reads BEFORE this call. The claim itself is
 * returned, to run with the caller's writes.
 */
export async function planCompanyDeductionCoverageTx(
  tx: admin.firestore.Transaction,
  db: Db,
  requestId: string,
  periodCode: string,
  uids: string[],
  now: Date,
): Promise<() => void> {
  await assertNotAlreadyCovered(tx, db, requestId, periodCode, uids, now);
  return () => claimCoverage(tx, db, requestId, periodCode, uids, "paid", PAYMENT_METHOD_COMPANY_DEDUCTION);
}

/**
 * When the calendar month changes inside the same period, the prorated
 * fee changes (500 × remainingMonths / 6). Write the fresh quote onto the
 * pending request so checkout charges the new amount, not a stale one.
 */
async function persistRecomputedQuote(
  tx: admin.firestore.Transaction,
  db: Db,
  requestId: string,
  data: Data,
  quote: Quote,
  at: Date,
): Promise<void> {
  const storedCents = toCents(Number(data.amountDue ?? data.fee ?? 0));
  const storedMonths = Number(data.remainingMonths ?? 0);
  const quotedAt = Timestamp.fromDate(at);
  if (storedCents === quote.amountCents && storedMonths === quote.remainingMonths) {
    tx.update(db.collection(REQUESTS).doc(requestId), {
      quotedAt,
      paymentStatus: "pending",
      paymentError: FieldValue.delete(),
      updatedAt: FieldValue.serverTimestamp(),
    });
    return;
  }
  const existingItems = Array.isArray(data.items) ? data.items as Data[] : [];
  const nameByUid = new Map(existingItems.map((i) => [str(i.uid), str(i.fullName)]));
  const items = quote.items.map((i) => ({
    uid: i.uid,
    fullName: nameByUid.get(i.uid) || "",
    fee: i.fee,
  }));
  tx.update(db.collection(REQUESTS).doc(requestId), {
    amountDue: quote.amount,
    fee: quote.amount,
    remainingMonths: quote.remainingMonths,
    items,
    quotedAt,
    paymentStatus: "pending",
    paymentError: FieldValue.delete(),
    updatedAt: FieldValue.serverTimestamp(),
  });
}

/** Every renewed uid must be an app-added delegate of the requesting company. */
async function assertRenewable(db: Db, request: Data, uids: string[]): Promise<void> {
  const company = str(request.companyUID);
  const regs = await db.getAll(...uids.map((uid) => db.collection(REQUESTS).doc(uid)));
  for (const reg of regs) {
    if (!reg.exists || !isAppAddedRegistration(reg.id, reg.data() as Data)) {
      throw new QuoteError("not_app_added");
    }
    if (company === "" || str(reg.get("companyUID")) !== company) throw new QuoteError("wrong_company");
  }
}

export interface VerifiedPayment {
  /** delegate_requests doc id that Engineering put in the Paymob order (merchant_order_id / extras). */
  requestId: string;
  paymobTransactionId: string;
  paymobOrderId?: string;
  success: boolean;
  amountCents: number;
  currency: string;
  /**
   * When the verified webhook was received (TAS-588: not Paymob's transaction
   * time; a late or retried webhook can arrive after midnight).
   */
  paidAt: Date;
  isVoided?: boolean;
  isRefunded?: boolean;
  /**
   * Checkout attempt from the Paymob special reference ("" for legacy refs).
   * TAS-591 (company history) and TAS-588 (quote at the attempt's time).
   */
  attemptId?: string;
  /**
   * TAS-586 (Grok review 3): for a refund / void, the Paymob transaction it
   * reverses. A refund is a NEW child transaction (has_parent_transaction,
   * parent_transaction); a callback on the original one carries its own id.
   */
  reversalOf?: string;
  /** Refunded amount (child amount_cents, or the parent's refunded_amount_cents). */
  reversalCents?: number;
}

/** TAS-588 (Grok point 5): an attempt's own quote is trusted this long after its checkout. */
export const ATTEMPT_QUOTE_MAX_AGE_MS = 90 * 60 * 1000;
const CHECKOUT_ATTEMPTS = "paymob_checkout_attempts";

/**
 * The time to quote a payment at: its checkout attempt's quotedAt when the
 * attempt is known, carries the quote (TAS-588 fields) and is younger than
 * ATTEMPT_QUOTE_MAX_AGE_MS; else the payment time (legacy behaviour).
 */
export async function attemptQuoteTime(
  db: Db, p: {requestId: string; attemptId?: string; paidAt: Date},
): Promise<{at: Date; periodCode?: string; uids?: string[]}> {
  const attemptId = str(p.attemptId);
  if (!attemptId) return {at: p.paidAt};
  const snap = await db.collection(REQUESTS).doc(p.requestId).collection(CHECKOUT_ATTEMPTS).doc(attemptId).get();
  if (!snap.exists) return {at: p.paidAt};
  const quotedAt = asDate(snap.get("quotedAt"));
  const createdAt = asDate(snap.get("createdAt")) || quotedAt;
  const periodCode = str(snap.get("periodCode"));
  if (!quotedAt || !createdAt || !periodCode) return {at: p.paidAt};
  if (p.paidAt.getTime() - createdAt.getTime() > ATTEMPT_QUOTE_MAX_AGE_MS) return {at: p.paidAt};
  const items = snap.get("items");
  const uids = Array.isArray(items)
    ? items.map((i) => str((i as Data | null)?.uid)).filter(Boolean)
    : undefined;
  return {at: quotedAt, periodCode, ...(uids && uids.length ? {uids} : {})};
}

/**
 * TAS-636: the stored partial refunds of the paying transaction `paidTx`
 * (others are dropped). A refund recorded before TAS-636 is only on
 * laterPaymobEvent (partial: true): it seeds the map (Grok point 4).
 */
export function partialReversalsOf(data: Data, paidTx: string): Record<string, Data> {
  const out: Record<string, Data> = {};
  if (!paidTx) return out;
  const raw = (data.partialReversals && typeof data.partialReversals === "object")
    ? data.partialReversals as Data : {};
  for (const [k, v] of Object.entries(raw)) {
    if (v && typeof v === "object" && str((v as Data).ofTransaction) === paidTx) out[k] = {...(v as Data)};
  }
  if (Object.keys(out).length) return out;
  const later = (data.laterPaymobEvent && typeof data.laterPaymobEvent === "object")
    ? data.laterPaymobEvent as Data : null;
  if (later && str(later.kind) === "refund" && later.partial === true &&
      str(later.ofTransaction) === paidTx && str(later.transactionId)) {
    const id = str(later.transactionId);
    out[id] = {kind: "refund", ofTransaction: paidTx, cumulative: id === paidTx,
      reversalCents: Number(later.amountCents) || 0};
  }
  return out;
}

export type ApplyOutcome =
  | "duplicate" | "not_found" | "already_paid" | "ignored_after_paid"
  | "reversed_after_paid" | "already_reversed" | "ignored_after_reversal" | "duplicate_payment"
  | "failed" | "rejected" | "paid";

/**
 * Hook for Engineering's Paymob webhook. Call ONLY after the Paymob HMAC has
 * been verified server-side. Idempotent per Paymob transaction id.
 * - success=false: request -> failed, nobody is (re)activated.
 * - amount/period/delegate mismatch: request -> failed + needsReview, nobody is activated.
 * - success: request -> paid; renewal delegates are reactivated for the period;
 *   a Paymob new_delegate is then approved on the server (TAS-586,
 *   paymob_auto_approve.ts), or left pending + needsReview when a check fails.
 */
export async function applyVerifiedSubscriptionPayment(db: Db, p: VerifiedPayment): Promise<ApplyOutcome> {
  const txId = str(p.paymobTransactionId);
  if (txId === "" || str(p.requestId) === "") throw new Error("requestId and paymobTransactionId are required");
  const isReversal = !!p.isVoided || !!p.isRefunded;
  const reversalKind = p.isVoided ? "void" : "refund";
  // A refund / void callback on the ORIGINAL transaction carries the payment's
  // own id: its event gets its own key, else it would be a "duplicate".
  // TAS-636: a refund callback on the original carries the CUMULATIVE refunded
  // amount; a larger one (after another partial refund) is a new event, the
  // same amount again stays a duplicate.
  const refundOnOriginal = !!p.isRefunded && !p.isVoided && (str(p.reversalOf) || txId) === txId;
  const eventKey = !isReversal ? txId : refundOnOriginal
    ? `${txId}__refund__${Number(p.reversalCents ?? p.amountCents) || 0}`
    : `${txId}__${reversalKind}`;
  const eventRef = db.collection(EVENTS).doc(eventKey);
  const reqRef = db.collection(REQUESTS).doc(p.requestId);
  const ts = FieldValue.serverTimestamp();
  const paymob = {
    transactionId: txId,
    orderId: str(p.paymobOrderId),
    amountCents: p.amountCents,
    currency: p.currency,
    success: p.success,
    paidAt: Timestamp.fromDate(p.paidAt),
  };

  let rejectReason = "";
  // TAS-609 (Grok review 6 point 2): a success on a request still refunded /
  // voided (no new checkout since, which would have re-quoted it to pending)
  // is not a payment of it: no quote (it would persist pending and claim
  // coverage), it is only recorded.
  const pre = p.success ? (await reqRef.get()).data() || {} : {};
  const preStatus = str(pre.paymentStatus);
  if (p.success && (preStatus === "refunded" || preStatus === "voided")) {
    rejectReason = "payment_after_reversal";
  } else if (p.success) {
    try {
      // TAS-588: a fresh attempt is re-quoted at its own checkout time, so the
      // amount and the persisted quote are the checkout's, also when the
      // payment lands after midnight. Its period must still be payable now.
      const at = await attemptQuoteTime(db, p);
      if (at.periodCode) {
        const cfg = await loadPublicSubscriptionConfig(db);
        const payable = resolvePayablePeriod(p.paidAt, at.periodCode, cfg.advance);
        if (!payable || payable.code !== at.periodCode) throw new QuoteError("period_mismatch");
      }
      if (at.uids) {
        // Grok point 1: the delegates paid for are the attempt's, also when
        // one was swapped for another of the same fee after the checkout.
        const now = (await db.collection(REQUESTS).doc(p.requestId).get()).data() || {};
        const current = new Set(coveredUids(p.requestId, now as Data));
        if (current.size !== at.uids.length || at.uids.some((u) => !current.has(u))) {
          throw new QuoteError("delegates_changed");
        }
      }
      const quote = await quoteSubscriptionRequest(db, p.requestId, at.at);
      if (str(p.currency).toUpperCase() !== "EGP") rejectReason = "currency_mismatch";
      else if (quote.amountCents !== p.amountCents) rejectReason = "amount_mismatch";
    } catch (e) {
      rejectReason = e instanceof QuoteError ? e.reason : "quote_failed";
    }
  }

  const attemptId = str(p.attemptId);
  const histRef = historyRef(db, p.requestId, attemptId, str(p.reversalOf) || txId);
  const outcome = await db.runTransaction(async (tx): Promise<ApplyOutcome> => {
    const [event, req, histSnap] = await Promise.all([tx.get(eventRef), tx.get(reqRef), tx.get(histRef)]);
    const data = (req.exists ? (req.data() || {}) : {}) as Data;
    const periodCode = str(data.periodCode);
    const uids = req.exists ? coveredUids(p.requestId, data) : [];
    const covs = periodCode && uids.length ? await readCoverageSnaps(tx, db, periodCode, uids) : [];
    if (event.exists) return "duplicate";
    // TAS-984 (Grok point 4): once the super admin recorded a decision
    // («تم الاسترداد» / «تحويل الرصيد»), the refund / void Paymob sends for it
    // is recorded but does not flag the request for review again.
    const reviewFlag = isReversal && data.reviewResolution && typeof data.reviewResolution === "object"
      ? {} : {needsReview: true};
    tx.set(eventRef, {
      requestId: p.requestId, ...paymob, receivedAt: ts,
      isVoided: !!p.isVoided, isRefunded: !!p.isRefunded,
    });
    if (!req.exists) return "not_found";
    // TAS-591: the company's payment history, in this same transaction. A
    // refund / void is keyed on what it reverses; `partial` keeps the status
    // (a partial or foreign reversal does not unpay the request either).
    const history = (success: boolean, failureReason?: string, partial = false) => applyHistoryEventTx(
      tx, histRef, histSnap, baseFieldsFromRequest(p.requestId, attemptId, data), {
        kind: "transaction", txId: eventKey,
        orderId: str(p.paymobOrderId), success,
        isRefunded: !!p.isRefunded, isVoided: !!p.isVoided, partialReversal: partial,
        ...(isReversal ? {reversalCents: Number(p.reversalCents ?? p.amountCents) || 0,
          cumulativeReversal: (str(p.reversalOf) || txId) === txId} : {}),
        amountCents: p.amountCents, currency: p.currency, at: p.paidAt, failureReason,
      });
    // TAS-586 (Grok review 4): the same refund / void can come twice (the
    // child transaction and a callback on the original): the second one is
    // recorded and changes nothing (paymentStatus, paymob, coverage stay).
    const currentPay = str(req.get("paymentStatus"));
    if (isReversal && (currentPay === "refunded" || currentPay === "voided")) {
      tx.update(reqRef, {
        repeatedReversal: {transactionId: txId, kind: reversalKind, ofTransaction: str(p.reversalOf) || txId,
          receivedAt: ts},
        updatedAt: ts,
      });
      return "already_reversed";
    }
    // TAS-588 (Grok point 2) / TAS-616 (#725 Grok minor points 1-2): money
    // taken that pays nothing gets its refund record, with its real reason,
    // inside the payment transaction, so a failed alert can never lose it.
    const recordRefundTx = (reason: string) => tx.set(db.collection("paymob_superseded_payments").doc(txId), {
      requestId: p.requestId, attemptId: str(p.attemptId), paymobTransactionId: txId,
      paymobOrderId: str(p.paymobOrderId), amountCents: p.amountCents, currency: p.currency,
      needs_refund: true, reason,
      companyUID: str(data.companyUID) || str(data.companyId),
      organizationUID: str(data.organizationUID) || str(data.organizationId),
      paidAt: Timestamp.fromDate(p.paidAt), receivedAt: ts,
    }, {merge: true});
    if (str(req.get("paymentStatus")) === "paid") {
      // TAS-586 (user decision 30 Nov, Grok review 3): a FULL refund / void of
      // the very payment that paid this request unpays it: paymentStatus
      // refunded / voided, coverage released (so the M1 job no longer counts
      // it and the company can pay again), and the delegates are suspended
      // after the transaction. Anything else (a failed event, a partial
      // refund, a refund of another / duplicate payment) is only flagged.
      const paidPaymob = (data.paymob && typeof data.paymob === "object") ? data.paymob as Data : {};
      const paidTx = str(paidPaymob.transactionId);
      const reversedTx = str(p.reversalOf) || txId;
      const paidCents = Number(paidPaymob.amountCents) || 0;
      const reversedCents = Number(p.reversalCents ?? p.amountCents) || 0;
      // TAS-636 (user decision 30 Nov): partial refunds of the paying
      // transaction add up; when they reach the paid amount it is a full
      // refund. Same sum as the payment history (refundedTotal: distinct
      // child refunds, the cumulative callback on the original as a floor).
      const partials = partialReversalsOf(data, paidTx);
      if (isReversal && !p.isVoided && paidTx !== "" && reversedTx === paidTx) {
        const cumulative = txId === paidTx;
        const prior = Number(partials[txId]?.reversalCents) || 0;
        partials[txId] = {
          kind: "refund", ofTransaction: paidTx, cumulative,
          reversalCents: cumulative ? Math.max(prior, reversedCents) : reversedCents,
        };
      }
      const refundedSoFar = refundedTotal(partials);
      const full = !!p.isVoided || (paidCents > 0 && reversedCents >= paidCents) ||
        (paidCents > 0 && reversedTx === paidTx && refundedSoFar >= paidCents);
      const partialsWrite = Object.keys(partials).length ? {partialReversals: partials} : {};
      if (isReversal && paidTx !== "" && reversedTx === paidTx && full) {
        const reversalRecord = {
          transactionId: txId, orderId: str(p.paymobOrderId), kind: reversalKind,
          ofTransaction: paidTx, amountCents: Math.max(reversedCents, p.isVoided ? 0 : refundedSoFar),
        };
        tx.update(reqRef, {
          ...partialsWrite,
          paymentStatus: p.isVoided ? "voided" : "refunded",
          ...reviewFlag,
          laterPaymobEvent: {...reversalRecord, receivedAt: ts},
          // TAS-609 (Grok review 6 point 1): the reversal's own mark, never
          // overwritten by a later event; a clean new payment clears it.
          reversal: {...reversalRecord, at: Timestamp.fromDate(new Date())},
          autoApproveQueue: FieldValue.delete(),
          updatedAt: ts,
        });
        if (periodCode && uids.length) releaseCoverageIfOwned(tx, db, p.requestId, periodCode, uids, covs);
        history(false);
        return "reversed_after_paid";
      }
      // A later failed / partial / foreign void / refund webhook must not unpay a success.
      history(!isReversal && p.success, undefined, isReversal);
      if (isReversal || !p.success) {
        tx.update(reqRef, {
          ...reviewFlag,
          laterPaymobEvent: {
            transactionId: txId,
            orderId: str(p.paymobOrderId),
            kind: p.isRefunded ? "refund" : p.isVoided ? "void" : "failed",
            ...(isReversal ? {ofTransaction: reversedTx, amountCents: reversedCents, partial: !full} : {}),
            receivedAt: ts,
          },
          ...(isReversal && reversedTx === paidTx ? partialsWrite : {}),
          updatedAt: ts,
        });
        return "ignored_after_paid";
      }
      // TAS-609 (Grok review 6 point 3): a second, different successful
      // payment of a paid request (two checkouts paid): recorded for a refund.
      if (paidTx !== "" && txId !== paidTx) {
        tx.update(reqRef, {
          needsReview: true,
          duplicatePayments: FieldValue.arrayUnion({
            transactionId: txId, orderId: str(p.paymobOrderId), amountCents: p.amountCents,
            at: Timestamp.fromDate(new Date()),
          }),
          updatedAt: ts,
        });
        recordRefundTx("duplicate_payment");
        return "duplicate_payment";
      }
      return "already_paid";
    }
    // TAS-609 (Grok review 5 point 3): on a refunded / voided request, anything
    // but a clean new payment is only recorded: paymentStatus and the paymob
    // record of the reversed payment stay. A success that was refused (e.g.
    // not_payable on an approved one) took money: it needs review.
    const wasReversed = currentPay === "refunded" || currentPay === "voided";
    // TAS-616 (Grok point 1): payment_after_reversal was decided before the
    // transaction; a checkout in between re-quoted the request to pending,
    // but the money still pays nothing: same record, not "rejected".
    const afterReversal = wasReversed || rejectReason === "payment_after_reversal";
    if (afterReversal && (!p.success || (rejectReason !== "" && rejectReason !== "already_paid"))) {
      // TAS-609 (Grok review 6 point 1): never over laterPaymobEvent / reversal.
      tx.update(reqRef, {
        eventsAfterReversal: FieldValue.arrayUnion({
          transactionId: txId, orderId: str(p.paymobOrderId), kind: p.success ? "refused_success" : "failed",
          ...(rejectReason ? {reason: rejectReason} : {}), amountCents: p.amountCents,
          at: Timestamp.fromDate(new Date()),
        }),
        ...(p.success ? {needsReview: true, refusedAfterReversal: true} : {}),
        updatedAt: ts,
      });
      if (p.success) recordRefundTx(rejectReason || "payment_after_reversal");
      return "ignored_after_reversal";
    }
    if (isReversal || !p.success) {
      const paymentError = p.isRefunded ? "refunded" : p.isVoided ? "voided" : "payment_failed";
      history(false, paymentError);
      tx.update(reqRef, {paymentStatus: "failed", paymob, paymentError, updatedAt: ts});
      if (periodCode && uids.length) releaseCoverageIfOwned(tx, db, p.requestId, periodCode, uids, covs);
      return "failed";
    }
    // The quote before this payment puts paymentStatus back to pending: the
    // earlier refund / void is known by its own mark (reversal), or (TAS-616,
    // Grok point 3: refunds written by the #717 code, before the mark existed)
    // by a laterPaymobEvent of kind refund / void that was a full one (a
    // partial or foreign one is written with partial: true and never unpaid
    // the request; TAS-616 review point 2).
    const later = (data.laterPaymobEvent && typeof data.laterPaymobEvent === "object")
      ? data.laterPaymobEvent as Data : null;
    const legacyReversal = later && (str(later.kind) === "refund" || str(later.kind) === "void") &&
      later.partial !== true ? later : null;
    const reversalMark = (data.reversal && typeof data.reversal === "object") ? data.reversal as Data : legacyReversal;
    if (rejectReason !== "" && rejectReason !== "already_paid") {
      history(false, rejectReason);
      tx.update(reqRef, {
        paymentStatus: "failed", paymob, paymentError: rejectReason, needsReview: true, updatedAt: ts,
        // TAS-616 (Grok point 1): a refused payment after a refund keeps a
        // mark next to the reversal (its money is in paymob_superseded_payments).
        ...(p.success && reversalMark ? {refusedAfterReversal: true} : {}),
      });
      // TAS-588 (Grok point 2): the money was taken: its refund record lands
      // with the payment event, so a failed alert can never lose it.
      if (p.success) recordRefundTx(rejectReason);
      if (periodCode && uids.length) releaseCoverageIfOwned(tx, db, p.requestId, periodCode, uids, covs);
      return "rejected";
    }
    const hadReversal = wasReversed || reversalMark !== null;
    const isRenewal = requestTypeValue(req.get("requestType")) === REQUEST_TYPE_RENEWAL;
    const stealsCoverage = periodCode && uids.length && covs.some((s) => !canClaimCoverage(s, p.requestId));
    history(true);
    tx.update(reqRef, {
      paymentStatus: "paid",
      paymob,
      amountPaid: p.amountCents / 100,
      paidAt: paymob.paidAt,
      paymentError: FieldValue.delete(),
      applyState: "pending",
      // TAS-609 (Grok review 5 point 1): a clean payment after a refund before
      // the approval: the old reversal is kept aside, the request is clean
      // again and joins the auto-approval like any payment.
      ...(hadReversal ? {
        ...(reversalMark ? {previousReversals: FieldValue.arrayUnion(reversalMark)} : {}),
        reversal: FieldValue.delete(),
        laterPaymobEvent: FieldValue.delete(),
        // TAS-636 (Grok point 3): the old payment's partial refunds never add
        // up with refunds of the new one.
        partialReversals: FieldValue.delete(),
        // TAS-616 (Grok point 2): the auto-approval goes on. Money refused
        // after the refund has its own needs_refund record and alert in
        // paymob_superseded_payments, so the review mark is cleared too.
        needsReview: FieldValue.delete(),
        refusedAfterReversal: FieldValue.delete(),
        autoApproveBlocked: FieldValue.delete(),
        autoApproveBlockedText: FieldValue.delete(),
      } : {}),
      ...(isRenewal ? {status: "approved", reviewedBy: "Paymob", reviewedAt: new Date().toISOString()} : {}),
      ...(stealsCoverage ? {needsReview: true, paymentError: "coverage_held_elsewhere"} : {}),
      // TAS-586: only a clean payment made after this code is live joins the
      // auto-approval queue (a request paid before stays a manual approval).
      ...(!isRenewal && !stealsCoverage &&
        requestTypeValue(req.get("requestType")) === REQUEST_TYPE_NEW &&
        str(req.get("paymentMethod")) === "paymob" ? {autoApproveQueue: "pending"} : {}),
      updatedAt: ts,
    });
    if (periodCode && uids.length && !stealsCoverage) {
      claimCoverage(tx, db, p.requestId, periodCode, uids, "paid");
    }
    return "paid";
  });

  if (outcome === "paid") await applyPaidRequest(db, p.requestId, p.paidAt);
  // TAS-586: a paid Paymob new_delegate is approved on the server right away
  // (also on a replayed webhook, already_paid). A failure here never fails
  // the payment: the 15-minute sweep tries again.
  if (outcome === "paid" || outcome === "already_paid") {
    try {
      await autoApprovePaidNewDelegate(db, p.requestId);
    } catch (e) {
      console.error(JSON.stringify({event: "paymob_auto_approve_error", requestId: p.requestId,
        error: e instanceof Error ? e.message : String(e)}));
    }
  }
  // TAS-586, user decision 30 Nov («لو الفلوس رجعت المندوب يتوقف اوتوماتيك»):
  // a full refund / void of the payment that paid the request suspends its delegates.
  if (outcome === "reversed_after_paid") {
    try {
      await suspendAfterPaymobRefund(db, p.requestId, txId, reversalKind);
    } catch (e) {
      console.error(JSON.stringify({event: "paymob_refund_suspend_error", requestId: p.requestId,
        error: e instanceof Error ? e.message : String(e)}));
    }
  }
  // TAS-591: show how many delegates the refund suspended (display only).
  if (outcome === "reversed_after_paid") {
    try {
      await recordRefundSuspensionInHistory(db, p.requestId, histRef);
    } catch (e) {
      console.error(JSON.stringify({event: "payment_history_suspension_error", requestId: p.requestId}));
    }
  }
  console.log(JSON.stringify({event: "subscription_payment", requestId: p.requestId, txId, outcome, rejectReason}));
  return outcome;
}

/** Source of the expiry hold a Paymob refund / void adds (TAS-586). */
export const PAYMOB_REFUND_SOURCE = "paymob_refund";

/**
 * TAS-586 (user decision 30 Nov): the money of a paid Paymob request came
 * back (refund / void). The request is already refunded / voided with its
 * coverage released (applyVerifiedSubscriptionPayment). Every delegate it
 * covered is suspended at once with the subscription_expired hold (source
 * paymob_refund): the delegate sees "subscription expired", and a new
 * payment (a renewal) clears it like any renewal. The delegate docs' status
 * is written whatever HOLDS_AUTHORITY_MODE is (a real stop, also before
 * 16 Jan); users/{uid} follows holdsMode(), the same as the reactivation,
 * so a new payment always undoes what this did. A request refunded before
 * it was approved gets no hold (nothing is active; the manual approval is
 * refused because it is no longer paid). Free chains (فتح الله) stay
 * active. Idempotent per transaction; the supervisor is notified once.
 */
export async function suspendAfterPaymobRefund(
  db: Db,
  requestId: string,
  transactionId: string,
  kind: "refund" | "void",
  now = new Date(),
): Promise<number> {
  const reqRef = db.collection(REQUESTS).doc(requestId);
  const snap = await reqRef.get();
  if (!snap.exists) return 0;
  const data = snap.data() as Data;
  const done = data.refundSuspension as Data | undefined;
  if (done && str(done.transactionId) === transactionId) return 0;
  if (str(data.status) !== "approved") {
    // Grok review 3 point 5: refunded before approval, nothing to suspend.
    await reqRef.update({
      refundSuspension: {transactionId, kind, reason: "payment_refunded_before_approval", suspended: 0,
        at: FieldValue.serverTimestamp()},
      updatedAt: FieldValue.serverTimestamp(),
    });
    return 0;
  }
  const uids = coveredUids(requestId, data);
  const companyUID = str(data.companyUID);
  const period = str(data.periodCode) || periodOf(now).code;
  const ts = FieldValue.serverTimestamp();
  const at = now.toISOString();
  const writer = new Batcher(db);
  const freeChains = await loadFreeChainSet(db);
  const suspendedUids = new Set<string>();
  let suspended = 0;
  for (const doc of await delegateDocsFor(db, uids)) {
    if (!doc.ref.path.startsWith("organizations/")) continue;
    if (companyUID && str(doc.get("companyUID")) !== companyUID) continue;
    if (freeChains.has(chainOfDelegateDoc(doc.ref))) continue;
    const planned = planExpiryHoldWrite({
      data: (doc.data() || {}) as Data,
      op: "add",
      at,
      actor: "paymob",
      source: PAYMOB_REFUND_SOURCE,
      periodCode: period,
      requestId,
      mode: HOLDS_MODE_AUTHORITATIVE,
    });
    if (!planned.ok || planned.unchanged) continue;
    await writer.update(doc.ref, withWriteMeta({
      ...planned.update,
      "subscription.paymentStatus": kind === "refund" ? "refunded" : "voided",
      "subscription.suspendedAt": ts,
    }, ts));
    if (planned.plan.history && Object.keys(planned.plan.history).length) {
      await writer.set(doc.ref.collection("statusHistory").doc(), {...planned.plan.history, writtenAt: ts});
    }
    suspended++;
    suspendedUids.add(str(doc.get("uid")) || doc.ref.id);
  }
  await mirrorUsersForExpiry(db, writer, [...suspendedUids], "suspend", freeChains, holdsMode());
  await writer.update(reqRef, {
    refundSuspension: {transactionId, kind, reason: "payment_refunded", suspended, at: ts},
    updatedAt: ts,
  });
  const supUid = str(data.supervisorUid);
  if (supUid && suspendedUids.size > 0) {
    await writer.set(db.collection("notifications").doc(`paymob_refund_${requestId}_${transactionId}`), {
      delegateUid: supUid,
      title: "تم إيقاف مناديب بسبب استرداد الدفع",
      body: `تم ${kind === "refund" ? "استرداد" : "إلغاء"} دفعة Paymob للطلب، فتم إيقاف ` +
        `${suspendedUids.size} ${suspendedUids.size === 1 ? "مندوب" : "مناديب"} لحين الدفع مرة أخرى.`,
      type: "subscription_refunded",
      senderName: "الإدارة العامة",
      senderRole: "superAdmin",
      requestId,
      isRead: false,
      createdAt: ts,
    });
  }
  await writer.flush();
  console.log(JSON.stringify({event: "paymob_refund_suspended", requestId, kind, suspended}));
  return suspended;
}

/**
 * Writes the paid subscription onto the delegate docs. A paid renewal
 * removes the subscription_expired hold through holds.ts (renewal only;
 * other holds stay). Shadow mode does not write users/{uid}; it still reactivates when only an expiry hold (or legacy expiry reason) remains.
 * Re-runnable: call it again for a request whose applyState is not "applied".
 */
function resolveApplyAsOf(asOf: Date | undefined, data: Data): Date {
  if (asOf instanceof Date && !Number.isNaN(asOf.getTime())) return asOf;
  const raw = data.paidAt;
  if (raw instanceof Timestamp) return raw.toDate();
  if (raw instanceof Date && !Number.isNaN(raw.getTime())) return raw;
  if (typeof raw === "string") {
    const d = new Date(raw);
    if (!Number.isNaN(d.getTime())) return d;
  }
  if (raw && typeof raw === "object" && typeof (raw as {toDate?: unknown}).toDate === "function") {
    const d = (raw as {toDate: () => Date}).toDate();
    if (d instanceof Date && !Number.isNaN(d.getTime())) return d;
  }
  return new Date();
}

export async function applyPaidRequest(db: Db, requestId: string, asOf?: Date): Promise<number> {
  const reqRef = db.collection(REQUESTS).doc(requestId);
  const req = await reqRef.get();
  if (!req.exists || str(req.get("paymentStatus")) !== "paid") return 0;
  const data = req.data() as Data;
  const period = parsePeriodCode(data.periodCode);
  if (!period) return 0;
  const now = resolveApplyAsOf(asOf, data);
  const isRenewal = requestTypeOf(data) === REQUEST_TYPE_RENEWAL;
  const byCompany = isCompanyDeduction(data);
  // Only drop the expiry hold when the payment is for the current period.
  // An advance payment for the next period must not reactivate early.
  const clearsExpiryHold = isRenewal && period.code === periodOf(now).code;
  const uids = coveredUids(requestId, data);
  const fees = new Map<string, number>();
  if (Array.isArray(data.items)) {
    for (const item of data.items as Data[]) fees.set(str(item.uid), Number(item.fee) || 0);
  }
  const ts = FieldValue.serverTimestamp();
  const writer = new Batcher(db);
  let reactivated = 0;
  const subscriptionFor = (uid: string) => ({
    periodCode: period.code,
    periodStart: period.startDay,
    periodEnd: period.endDay,
    amountDue: fees.get(uid) ?? (Number(data.amountDue) || 0),
    paymentStatus: "paid",
    renewalRequestId: isRenewal ? requestId : null,
    registrationRequestId: isRenewal ? null : requestId,
    paidAt: data.paidAt ?? null,
    // TAS-711 (Grok point 4): a company_deduction approval is "paid" for
    // every reader (mapCoversPeriod in TS and Dart, app 1.15.x included);
    // the method says who pays (the company's balance, company_billing).
    ...(byCompany ? {paymentMethod: PAYMENT_METHOD_COMPANY_DEDUCTION} : {}),
  });
  const at = now.toISOString();
  const mode = holdsMode();
  const found = new Set<string>();
  for (const doc of await delegateDocsFor(db, uids)) {
    const uid = str(doc.get("uid")) || doc.ref.id;
    found.add(uid);
    const update: Data = {};
    const sub = subscriptionFor(uid);
    // An advance payment for a future period must not overwrite the
    // current subscription map. It is stored separately as nextSubscription.
    if (isRenewal && !clearsExpiryHold) {
      update.nextSubscription = sub;
    } else {
      update.subscription = sub;
      const existingNext = doc.get("nextSubscription") as Data | undefined;
      if (existingNext && str(existingNext.periodCode) === period.code) {
        update.nextSubscription = FieldValue.delete();
      }
    }
    // Renewal payment only: remove the expiry hold. Other holds stay.
    // new_delegate payments never reactivate (V1). Future-period
    // (advance) payments write coverage now and leave the hold until
    // that period starts (M1 then clears it for covered uids).
    if (clearsExpiryHold) {
      const planned = planExpiryHoldWrite({
        data: (doc.data() || {}) as Data,
        op: "remove",
        at,
        actor: byCompany ? PAYMENT_METHOD_COMPANY_DEDUCTION : "paymob",
        source: M2_SOURCE,
        requestId: requestId,
        periodCode: period.code,
        mode,
        inferLegacyExpiry: true,
      });
      if (planned.ok && !planned.unchanged) {
        Object.assign(update, planned.update);
        if (planned.plan.history && Object.keys(planned.plan.history).length) {
          await writer.set(doc.ref.collection("statusHistory").doc(), {
            ...planned.plan.history,
            writtenAt: ts,
          });
        }
      }
      // Even in shadow mode: if no holds remain, reactivate like the
      // legacy path so a paid delegate is not left suspended. Do not
      // clear a legacy admin / device-unbind / manual suspension that
      // has no holds map.
      if (planned.ok && shouldShadowReactivateAfterExpiryClear(
        (doc.data() || {}) as Data,
        planned.plan.derivedStatus,
      )) {
        update.status = "active";
        update.statusReason = FieldValue.delete();
        reactivated++;
      } else if (planned.ok && !planned.unchanged) {
        reactivated++;
      }
    }
    await writer.update(doc.ref, withWriteMeta(update, ts));
  }
  // users/{uid}: reactivate a login the expiry job suspended (authoritative
  // mode only). The autoLinkOnDelegateWrite trigger then re-links the chains.
  if (clearsExpiryHold) {
    await mirrorUsersForExpiry(db, writer, [...found], "reactivate", await loadFreeChainSet(db), mode);
  }
  await writer.flush();
  const missing = uids.filter((uid) => !found.has(uid));
  const update: Data = {applyState: "applied", reactivatedDocs: reactivated, appliedAt: ts};
  // Partial success: deleted or moved delegates are skipped; the rest stay paid.
  if (missing.length) {
    update.needsReview = true;
    update.applyError = "partial_apply";
    update.missingDelegateUids = missing;
  }
  await reqRef.update(update);
  return reactivated;
}
