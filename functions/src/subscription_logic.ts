/**
 * Pure subscription rules (no Firestore). Mirrors
 * lib/core/utils/subscription_cycle_helper.dart; both must agree.
 *
 * - Periods: H1 = 1 Jan..30 Jun, H2 = 1 Jul..31 Dec, in Africa/Cairo time.
 * - Fee: 500 EGP per delegate per period, prorated by remaining months
 *   (the join month counts in full): 500 * remaining / 6, rounded to 2 dp.
 * - Free promotion: everything up to and including 2026-12-31 (Cairo) is free.
 * - One subscription per delegate covers all chains (add_organization is free).
 */

import {requestTypeOf} from "./request_type";

export const TIME_ZONE = "Africa/Cairo";
export const PERIOD_FEE_EGP = 500;
export const MONTHS_PER_PERIOD = 6;
/** Mohamed policy (PR #212): max delegates per single renewal / Paymob payment. */
export const MAX_DELEGATES_PER_RENEWAL = 100;
/** Last free day (inclusive), Cairo calendar date. */
export const FREE_PROMOTION_LAST_DAY = "2026-12-31";

export const REQUEST_TYPE_NEW = "new_delegate";
export const REQUEST_TYPE_RENEWAL = "renewal";
export const REQUEST_TYPE_ADD_ORG = "add_organization";

export type PaymentStatus = "pending" | "paid" | "failed" | "expired" | "waived" | "not_required";

export interface CairoDate {
  year: number;
  month: number; // 1..12
  day: number;
}

const cairoFormatter = new Intl.DateTimeFormat("en-CA", {
  timeZone: TIME_ZONE,
  year: "numeric",
  month: "2-digit",
  day: "2-digit",
  hour: "2-digit",
  hourCycle: "h23",
});

function parts(at: Date): Record<string, number> {
  const out: Record<string, number> = {};
  for (const p of cairoFormatter.formatToParts(at)) {
    if (p.type !== "literal") out[p.type] = Number(p.value);
  }
  return out;
}

/** Calendar date of an instant in Cairo. */
export function cairoDate(at: Date): CairoDate {
  const p = parts(at);
  return {year: p.year, month: p.month, day: p.day};
}

export function isoDay(d: CairoDate): string {
  const mm = String(d.month).padStart(2, "0");
  const dd = String(d.day).padStart(2, "0");
  return `${d.year}-${mm}-${dd}`;
}

/** UTC instant of 00:00 Cairo time on the given calendar day (DST-aware). */
export function cairoMidnight(year: number, month: number, day: number): Date {
  // Cairo is UTC+2 or UTC+3 (summer time). Try both, keep the one that lands on 00:00.
  for (const offsetHours of [2, 3]) {
    const guess = new Date(Date.UTC(year, month - 1, day, -offsetHours));
    const p = parts(guess);
    if (p.year === year && p.month === month && p.day === day && p.hour === 0) return guess;
  }
  return new Date(Date.UTC(year, month - 1, day, -2));
}

export interface Period {
  code: string; // e.g. 2027_H1
  year: number;
  half: 1 | 2;
  /** Inclusive Cairo calendar days. */
  startDay: string;
  endDay: string;
  /** UTC instants: start = 00:00 Cairo on the first day; endsAt = 00:00 Cairo on the next period's first day. */
  startsAt: Date;
  endsAt: Date;
}

export function periodFor(year: number, half: 1 | 2): Period {
  const startMonth = half === 1 ? 1 : 7;
  const next = half === 1 ? {y: year, m: 7} : {y: year + 1, m: 1};
  return {
    code: `${year}_H${half}`,
    year,
    half,
    startDay: isoDay({year, month: startMonth, day: 1}),
    endDay: half === 1 ? `${year}-06-30` : `${year}-12-31`,
    startsAt: cairoMidnight(year, startMonth, 1),
    endsAt: cairoMidnight(next.y, next.m, 1),
  };
}

export function periodOf(at: Date): Period {
  const d = cairoDate(at);
  return periodFor(d.year, d.month <= 6 ? 1 : 2);
}

export function parsePeriodCode(code: unknown): Period | null {
  if (typeof code !== "string") return null;
  const m = /^(\d{4})_H([12])$/.exec(code.trim());
  if (!m) return null;
  return periodFor(Number(m[1]), Number(m[2]) as 1 | 2);
}

/** The period after [period] (H1 → H2 in the same year, H2 → H1 of the next). */
export function nextPeriod(period: Period): Period {
  return period.half === 1 ? periodFor(period.year, 2) : periodFor(period.year + 1, 1);
}

/** Default length of the advance-renewal window, in Cairo calendar days. */
export const DEFAULT_ADVANCE_RENEWAL_DAYS = 30;
/** tashil-dev window so User Test can exercise the path before late December. */
export const DEV_ADVANCE_RENEWAL_DAYS = 60;
/** Default supervisor reminder: Cairo calendar days before each period end day. */
export const DEFAULT_SUBSCRIPTION_REMINDER_DAYS = 14;
/** Grace days after period end (30 Jun / 31 Dec Cairo): 1–15 Jan/Jul; suspension from the 16th. */
export const SUBSCRIPTION_GRACE_DAYS = 15;

export interface AdvanceRenewalConfig {
  enabled: boolean;
  days: number;
}

export function parseAdvanceRenewalConfig(raw?: Record<string, unknown> | null): AdvanceRenewalConfig {
  const n = Number(raw?.advanceRenewalDays);
  const days = Number.isFinite(n) && n >= 1 && n <= 180 ? Math.trunc(n) : DEFAULT_ADVANCE_RENEWAL_DAYS;
  return {enabled: raw?.advanceRenewalEnabled === true, days};
}

/** `config/subscriptions.subscriptionReminderDays`, else [DEFAULT_SUBSCRIPTION_REMINDER_DAYS]. */
export function parseSubscriptionReminderDays(raw?: Record<string, unknown> | null): number {
  const n = Number(raw?.subscriptionReminderDays);
  return Number.isFinite(n) && n >= 1 && n <= 60 ? Math.trunc(n) : DEFAULT_SUBSCRIPTION_REMINDER_DAYS;
}

const AR_MONTHS = [
  "", "يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو",
  "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر",
];

/** Short Arabic label for a period code (mirrors Dart getCycleShortTitleArabic). */
export function periodShortTitleArabic(period: Period): string {
  return period.half === 1 ? `النصف الأول ${period.year}` : `النصف الثاني ${period.year}`;
}

export function formatCairoDayArabic(dayIso: string): string {
  const [y, m, d] = dayIso.split("-").map(Number);
  if (!y || !m || !d || m < 1 || m > 12) return dayIso;
  return `${d} ${AR_MONTHS[m]}`;
}

/**
 * True on 1–15 January (H1 grace) and 1–15 July (H2 grace) in Cairo time:
 * unpaid app-added delegates are not suspended until the 16th (TAS-558).
 */
export function isWithinSubscriptionGrace(now: Date): boolean {
  const d = cairoDate(now);
  if (d.month === 1 && d.day <= SUBSCRIPTION_GRACE_DAYS) return true;
  if (d.month === 7 && d.day <= SUBSCRIPTION_GRACE_DAYS) return true;
  return false;
}

/** The period before [period] (H1 → H2 of the previous year, H2 → H1 of the same year). */
export function previousPeriod(period: Period): Period {
  return period.half === 1 ? periodFor(period.year - 1, 2) : periodFor(period.year, 1);
}

/** Last Cairo grace day of [period]: `YYYY-01-15` for H1, `YYYY-07-15` for H2. */
export function lastGraceDay(period: Period): string {
  return isoDay({year: period.year, month: period.half === 1 ? 1 : 7, day: SUBSCRIPTION_GRACE_DAYS});
}

/** First Cairo day the 00:05 job suspends unpaid app-added delegates of [period] (the 16th). */
export function suspensionStartDay(period: Period): string {
  return isoDay({year: period.year, month: period.half === 1 ? 1 : 7, day: SUBSCRIPTION_GRACE_DAYS + 1});
}

/**
 * Default grace reminders (TAS-560): Cairo days before [suspensionStartDay],
 * so 10 and 15 Jan / Jul. Every value is <= SUBSCRIPTION_GRACE_DAYS, so each
 * reminder falls inside grace, before the first suspension run.
 */
export const DEFAULT_GRACE_REMINDER_DAYS: readonly number[] = [6, 1];

/** `config/subscriptions.graceReminderDays` (1..15, distinct), else [DEFAULT_GRACE_REMINDER_DAYS]. */
export function parseGraceReminderDays(raw?: Record<string, unknown> | null): number[] {
  const v = raw?.graceReminderDays;
  const list = Array.isArray(v) ?
    [...new Set(v.map(Number).filter((n) => Number.isInteger(n) && n >= 1 && n <= SUBSCRIPTION_GRACE_DAYS))] :
    [];
  return (list.length ? list : [...DEFAULT_GRACE_REMINDER_DAYS]).sort((a, b) => b - a);
}

/** Cairo `YYYY-MM-DD` N days before [suspensionStartDay] of [period]. */
export function graceReminderCairoDay(period: Period, daysBeforeSuspension: number): string {
  const n = Math.max(1, Math.min(SUBSCRIPTION_GRACE_DAYS, Math.trunc(daysBeforeSuspension) || 1));
  return isoDay({year: period.year, month: period.half === 1 ? 1 : 7, day: SUBSCRIPTION_GRACE_DAYS + 1 - n});
}

export function isGraceReminderDay(now: Date, days: readonly number[]): boolean {
  const today = isoDay(cairoDate(now));
  const period = periodOf(now);
  return days.some((n) => graceReminderCairoDay(period, n) === today);
}

/** Cairo `YYYY-MM-DD` N days before [period.endDay] (N=14 → 16 Jun for H1). */
export function subscriptionReminderCairoDay(period: Period, daysBeforeEnd: number): string {
  const safe = Math.max(1, Math.min(60, Math.trunc(daysBeforeEnd) || DEFAULT_SUBSCRIPTION_REMINDER_DAYS));
  const [y, m, d] = period.endDay.split("-").map(Number);
  const remind = new Date(Date.UTC(y, m - 1, d - safe));
  return isoDay({
    year: remind.getUTCFullYear(),
    month: remind.getUTCMonth() + 1,
    day: remind.getUTCDate(),
  });
}

export function isSubscriptionReminderDay(now: Date, daysBeforeEnd?: number): boolean {
  const days = daysBeforeEnd ?? DEFAULT_SUBSCRIPTION_REMINDER_DAYS;
  const current = periodOf(now);
  return isoDay(cairoDate(now)) === subscriptionReminderCairoDay(current, days);
}

/** ISO calendar day `YYYY-MM-DD` from config, else [FREE_PROMOTION_LAST_DAY]. */
export function parseFreePromotionLastDay(raw?: Record<string, unknown> | null): string {
  const d = typeof raw?.freePromotionLastDay === "string" ? raw.freePromotionLastDay.trim() : "";
  return /^\d{4}-\d{2}-\d{2}$/.test(d) ? d : FREE_PROMOTION_LAST_DAY;
}

/**
 * 00:00 Cairo on the first day of the last `days` calendar days of [period]
 * (the period end day is included).
 */
export function advanceWindowOpensAt(period: Period, days: number): Date {
  const safe = Math.max(1, Math.min(180, Math.trunc(days) || DEFAULT_ADVANCE_RENEWAL_DAYS));
  const [y, m, d] = period.endDay.split("-").map(Number);
  const start = new Date(Date.UTC(y, m - 1, d - (safe - 1)));
  return cairoMidnight(start.getUTCFullYear(), start.getUTCMonth() + 1, start.getUTCDate());
}

export function isAdvanceRenewalOpen(
  at: Date,
  cfg: AdvanceRenewalConfig,
  current: Period = periodOf(at),
): boolean {
  if (!cfg.enabled) return false;
  const opens = advanceWindowOpensAt(current, cfg.days);
  return at.getTime() >= opens.getTime() && at.getTime() < current.endsAt.getTime();
}

/**
 * The period a request may be quoted for at `at`. Current period always
 * qualifies. The next period qualifies only when advance renewal is open.
 * Returns null on mismatch (caller throws period_mismatch).
 */
export function resolvePayablePeriod(
  at: Date,
  requestedPeriodCode: string,
  cfg: AdvanceRenewalConfig,
): Period | null {
  const current = periodOf(at);
  if (requestedPeriodCode === current.code) return current;
  const next = nextPeriod(current);
  if (requestedPeriodCode === next.code && isAdvanceRenewalOpen(at, cfg, current)) return next;
  return null;
}

/**
 * Exclusive end of the Cairo calendar month containing `at` (00:00 Cairo
 * on the first day of the next month). A quote's fee is constant until then.
 */
export function endOfCairoMonth(at: Date): Date {
  const d = cairoDate(at);
  return d.month === 12 ? cairoMidnight(d.year + 1, 1, 1) : cairoMidnight(d.year, d.month + 1, 1);
}

/**
 * When this renewal's coverage expires: the earlier of quote validity
 * (end of the Cairo month the quote was computed in, when the prorated
 * fee would change) and the end of its subscription period.
 */
export function renewalCoverageExpiryAt(quotedAt: Date, periodCode?: string): Date {
  const quoteEnd = endOfCairoMonth(quotedAt);
  const period = (periodCode && parsePeriodCode(periodCode)) || periodOf(quotedAt);
  return quoteEnd.getTime() <= period.endsAt.getTime() ? quoteEnd : period.endsAt;
}

export function isRenewalCoverageExpired(quotedAt: Date, now: Date, periodCode?: string): boolean {
  return now.getTime() >= renewalCoverageExpiryAt(quotedAt, periodCode).getTime();
}

/**
 * Default time a pending checkout / quote may wait for a Paymob webhook.
 * TAS-616: the app waits the same 60 minutes before it offers a new checkout
 * (`DelegateSubscriptionRequest.paymobCheckoutTtl`): change both together.
 */
export const DEFAULT_CHECKOUT_TTL_MINUTES = 60;
export const CHECKOUT_IN_PROGRESS_SECONDS = 20;

export function checkoutTtlMs(minutes?: number): number {
  const n = Number(minutes);
  const mins = Number.isFinite(n) && n >= 30 && n <= 60 ? Math.trunc(n) : DEFAULT_CHECKOUT_TTL_MINUTES;
  return mins * 60 * 1000;
}

function asDate(value: unknown): Date | null {
  if (!value) return null;
  if (value instanceof Date && !Number.isNaN(value.getTime())) return value;
  if (typeof value === "string") {
    const d = new Date(value);
    return Number.isNaN(d.getTime()) ? null : d;
  }
  if (typeof value === "object" && typeof (value as {toDate?: unknown}).toDate === "function") {
    const d = (value as {toDate: () => Date}).toDate();
    return d instanceof Date && !Number.isNaN(d.getTime()) ? d : null;
  }
  return null;
}

/**
 * When an awaiting-payment request should auto-expire so it cannot stay
 * pending forever. Prefer the checkout start, then the quote, then create.
 * The Cairo-month coverage window remains an upper bound.
 */
export function awaitingStartedAt(data: Record<string, unknown>): Date | null {
  const checkout = (data.paymobCheckout && typeof data.paymobCheckout === "object")
    ? data.paymobCheckout as Record<string, unknown>
    : {};
  return asDate(checkout.createdAt) || asDate(data.quotedAt) || asDate(data.createdAt);
}

export function isAwaitingPaymentExpired(
  data: Record<string, unknown>,
  now: Date,
  ttlMinutes?: number,
): boolean {
  const payment = typeof data.paymentStatus === "string" ? data.paymentStatus : "";
  if (payment === "paid" || payment === "waived" || payment === "not_required") return false;
  // TAS-588 (Grok point 1): a checkout already started lives its TTL even
  // across midnight / the month end: its webhook is applied at the
  // checkout's quote (applyVerifiedSubscriptionPayment), not today's.
  const checkout = (data.paymobCheckout && typeof data.paymobCheckout === "object")
    ? data.paymobCheckout as Record<string, unknown>
    : {};
  const checkoutAt = asDate(checkout.createdAt);
  if (checkoutAt) return now.getTime() >= checkoutAt.getTime() + checkoutTtlMs(ttlMinutes);
  const started = awaitingStartedAt(data);
  if (started && now.getTime() >= started.getTime() + checkoutTtlMs(ttlMinutes)) return true;
  const quoted = asDate(data.quotedAt);
  const period = typeof data.periodCode === "string" ? data.periodCode : "";
  return !!(quoted && isRenewalCoverageExpired(quoted, now, period));
}

/** Months left in the period including the current month (1..6). */
export function remainingMonths(at: Date): number {
  const {month} = cairoDate(at);
  return MONTHS_PER_PERIOD - ((month - 1) % MONTHS_PER_PERIOD);
}

/** The single rounding rule: half-up to 2 decimals. */
export function roundMoney(value: number): number {
  return Math.round((value + Number.EPSILON) * 100) / 100;
}

export function feeForMonths(months: number): number {
  const m = Math.max(1, Math.min(MONTHS_PER_PERIOD, Math.trunc(months)));
  return roundMoney((PERIOD_FEE_EGP * m) / MONTHS_PER_PERIOD);
}

/**
 * Optional quote context. The free-period bypass is honored ONLY when
 * `projectId` is exactly "tashil-dev". The same company flag or config
 * list on practice-firebase-72df1 (prod) is ignored.
 */
export interface QuoteOptions {
  projectId?: string;
  companyUID?: string;
  bypassCompanyUIDs?: string[];
  companyFreePeriodEnded?: boolean;
  /** When set, the quote is for this period (advance renewal uses next). */
  periodCode?: string;
  /** Cairo calendar last free day, from config/subscriptions (else the compiled default). */
  freePromotionLastDay?: string;
}

const TASHIL_DEV_PROJECT = "tashil-dev";

export function shouldBypassFreePeriod(opts?: QuoteOptions): boolean {
  if (!opts) return false;
  if ((opts.projectId || "").trim() !== TASHIL_DEV_PROJECT) return false;
  const company = (opts.companyUID || "").trim();
  if (!company) return false;
  if (opts.companyFreePeriodEnded === true) return true;
  return (opts.bypassCompanyUIDs || []).some((id) => (id || "").trim() === company);
}

export function isFreePromotion(at: Date, opts?: QuoteOptions): boolean {
  if (shouldBypassFreePeriod(opts)) return false;
  const last = parseFreePromotionLastDay({freePromotionLastDay: opts?.freePromotionLastDay});
  return isoDay(cairoDate(at)) <= last;
}

/** True when the whole [period] still falls inside the free promotion (end day inclusive). */
export function isPeriodFreePromotion(period: Period, lastDay?: string): boolean {
  const last = parseFreePromotionLastDay({freePromotionLastDay: lastDay});
  return period.endDay <= last;
}

/** Fee one delegate pays when subscribing or renewing at `at`. */
export function feeAt(at: Date, opts?: QuoteOptions): number {
  return isFreePromotion(at, opts) ? 0 : feeForMonths(remainingMonths(at));
}

export function toCents(amount: number): number {
  return Math.round(roundMoney(amount) * 100);
}

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/**
 * A delegate is "app-added" when it was created by an approved mobile
 * new_delegate request: the delegate uid is the request doc id. Angular/web
 * delegates never have such a request, so they are never suspended.
 */
export function isAppAddedRegistration(requestId: string, data: Record<string, unknown>): boolean {
  return (
    requestTypeOf(data) === REQUEST_TYPE_NEW &&
    str(data.status) === "approved" &&
    str(data.supervisorUid) !== "" &&
    str(data.existingDelegateUid) === "" &&
    requestId.trim() !== ""
  );
}

/** Delegate uids a request pays for (new_delegate: itself; renewal: the selected list). */
export function coveredUids(requestId: string, data: Record<string, unknown>): string[] {
  const type = requestTypeOf(data);
  if (type === REQUEST_TYPE_NEW) return [requestId];
  if (type === REQUEST_TYPE_RENEWAL && Array.isArray(data.coveredDelegateUids)) {
    return [...new Set(data.coveredDelegateUids.map(str).filter((u) => u !== ""))];
  }
  return [];
}

/** A paid (or, for free periods, waived) request covers its delegates for its period. */
export function requestCoversPeriod(
  data: Record<string, unknown>,
  periodCode: string,
  lastDay: string = FREE_PROMOTION_LAST_DAY,
): boolean {
  if (str(data.periodCode) !== periodCode) return false;
  const status = str(data.paymentStatus);
  if (status === "paid") return true;
  const period = parsePeriodCode(periodCode);
  const last = parseFreePromotionLastDay({freePromotionLastDay: lastDay});
  return status === "waived" && period !== null && period.endDay <= last;
}

/** Statuses the period-end job moves to "suspended". */
export function shouldSuspendStatus(status: unknown): boolean {
  const s = str(status).toLowerCase();
  return s === "active" || s === "approved";
}

export const SUSPEND_REASON = "subscription_expired";

/**
 * TAS-711 (user decision 6 Dec 2026): two ways to pay from 2027.
 * - paymob: online, a paid new_delegate is approved at once (TAS-586).
 * - company_deduction: a request the super admin approves or rejects; the
 *   approval marks it paid and adds the amount to the company's balance
 *   (company_billing), settled by hand.
 */
export const PAYMENT_METHOD_PAYMOB = "paymob";
export const PAYMENT_METHOD_COMPANY_DEDUCTION = "company_deduction";

/** Only a Paymob request (or a legacy one with no method) may take a Paymob checkout / payment. */
export function isPaymobPayableMethod(method: unknown): boolean {
  const m = str(method);
  return m === "" || m === PAYMENT_METHOD_PAYMOB;
}

export function isCompanyDeduction(data: Record<string, unknown>): boolean {
  return str(data.paymentMethod) === PAYMENT_METHOD_COMPANY_DEDUCTION;
}

/** "YYYY-MM" of an instant in Cairo: the month a company_deduction approval is billed in. */
export function billingMonth(at: Date): string {
  const d = cairoDate(at);
  return `${d.year}-${String(d.month).padStart(2, "0")}`;
}

export interface QuoteItem {
  uid: string;
  fee: number;
}

export interface Quote {
  periodCode: string;
  remainingMonths: number;
  items: QuoteItem[];
  amount: number;
  amountCents: number;
}

/** Authoritative amount for a payable request at `at` (sum of per-delegate prorated fees). */
export function quoteFor(uids: string[], at: Date, opts?: QuoteOptions): Quote {
  const current = periodOf(at);
  const period = (opts?.periodCode && parsePeriodCode(opts.periodCode)) || current;
  // A future period is quoted at its start (full 500, not today's remaining
  // months, and not zeroed by a free promotion that only covers today).
  const feeAtInstant = period.code === current.code ? at : period.startsAt;
  const fee = feeAt(feeAtInstant, opts);
  const items = uids.map((uid) => ({uid, fee}));
  const amount = roundMoney(items.reduce((s, i) => s + i.fee, 0));
  return {
    periodCode: period.code,
    remainingMonths: remainingMonths(feeAtInstant),
    items,
    amount,
    amountCents: toCents(amount),
  };
}

/**
 * TAS-23 (user decision 25 Nov): who may pay / quote for a company, from the
 * caller's claim-backed role and scope (claimBackedCaller).
 * - super-admin: any company.
 * - organization admin: any company of its own chain. The caller must also
 *   check server-side that organizations/{callerOrg}/companies/{company}
 *   exists ("needs_company_check"); the request's own organizationUID is
 *   never trusted on its own.
 * - company staff (company admin / supervisor / HR): its own company only.
 */
export type PayScope = "allow" | "needs_company_check" | "out_of_scope";

export function payScopeDecision(input: {
  role: string;
  callerOrg: string;
  callerCompany: string;
  requestOrg: string;
  requestCompany: string;
}): PayScope {
  const role = input.role.trim().toLowerCase().replace(/[^a-z]/g, "");
  if (role === "superadmin") return "allow";
  if (!input.requestCompany) return "out_of_scope";
  if (role === "organizationadmin" || role === "orgadmin") {
    if (!input.callerOrg || input.requestOrg !== input.callerOrg) return "out_of_scope";
    return "needs_company_check";
  }
  if (!input.callerCompany || input.callerCompany !== input.requestCompany) return "out_of_scope";
  return "allow";
}
