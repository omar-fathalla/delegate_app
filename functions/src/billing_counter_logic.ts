/**
 * TAS-502 (user decision 30 Nov: «السيرفر هو اللي يزوّد totalApprovedDelegates»):
 * pure rules of the server billing counter. No firebase-admin here.
 */
import {
  HOLD_ADMIN_SUSPEND,
  HOLD_BILLING_CYCLE_RESET,
  HOLD_SUBSCRIPTION_EXPIRED,
  canonicalStatus,
  hasAnyHold,
  inferHoldsFromStatusReason,
  parseHolds,
} from "./holds";
import {periodCodeAt} from "./billing_cycle";

export const BILLING_LEDGER = "billing_ledger";
export const BILLING_CONFIG_DOC = "config/billing";
export const SERVER_COUNTS_FLAG = "serverCountsDelegates";

type Data = Record<string, unknown>;

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/** A real move into active: from nothing / pending / suspended (Grok 17:42 point 2). */
export function isRealActivation(before: Data | null | undefined, after: Data | null | undefined): boolean {
  if (!after) return false;
  const from = before ? canonicalStatus(before.status) : "";
  return (from === "" || from === "pending" || from === "suspended") &&
    canonicalStatus(after.status) === "active";
}

/** The delegate as the reset sees it: billing_cycle_reset never decides (Grok 09:32 point 3). */
export function withoutResetHold(data: Data): Data {
  const holds = (data.holds && typeof data.holds === "object" && !Array.isArray(data.holds))
    ? {...(data.holds as Data)} : {};
  delete holds[HOLD_BILLING_CYCLE_RESET];
  return {...data, status: "active", holds};
}

export function ledgerId(companyId: string, uid: string): string {
  return `${str(companyId)}_${str(uid)}`;
}

function ms(v: unknown): number {
  if (typeof v === "string") {
    const t = Date.parse(v);
    return Number.isFinite(t) ? t : 0;
  }
  if (v && typeof v === "object" && typeof (v as {toMillis?: () => number}).toMillis === "function") {
    return (v as {toMillis: () => number}).toMillis();
  }
  if (v instanceof Date) return v.getTime();
  return 0;
}

/** Latest reset of the target chain: marker app/web times and the web audit rows. */
export function lastResetMs(marker: Data | null | undefined, auditAts: unknown[]): number {
  let out = 0;
  const m = marker || {};
  for (const part of [m.app, m.web]) {
    if (part && typeof part === "object") out = Math.max(out, ms((part as Data).at));
  }
  for (const a of auditAts) out = Math.max(out, ms(a));
  return out;
}

export type CountDecision =
  | {count: true}
  | {count: false; reason: "already_counted" | "same_event"};

/**
 * Once per person and company per period (Fathalla target): counted again
 * only in a new period or after a reset that came after the last count.
 */
export function planBilledCount(input: {
  ledger: Data | null;
  periodCode: string;
  lastResetMs: number;
  eventId: string;
}): CountDecision {
  const l = input.ledger;
  if (!l) return {count: true};
  if (str(l.lastEventId) && str(l.lastEventId) === input.eventId) return {count: false, reason: "same_event"};
  if (str(l.periodCode) !== input.periodCode) return {count: true};
  if (input.lastResetMs > ms(l.countedAt)) return {count: true};
  return {count: false, reason: "already_counted"};
}

/**
 * TAS-519 (Grok 23:20 point 2): a retried event older than this writes
 * nothing; it is logged with the fee for a manual fix.
 */
export const MAX_EVENT_AGE_MS = 60 * 60 * 1000;

/** The event is older than MAX_EVENT_AGE_MS (no / bad time = fresh). */
export function eventTooOld(eventTime: unknown, now: Date): boolean {
  const t = ms(eventTime);
  return t > 0 && now.getTime() - t > MAX_EVENT_AGE_MS;
}

/** The web's parseBool (delegate-approval.ts). */
export function parseBool(v: unknown): boolean {
  return v === true || v === "true" || v === "Yes" || v === "yes";
}

/** The doc was suspended by a billing-cycle reset (hold or legacy statusReason). */
export function hadResetHold(before: Data | null | undefined): boolean {
  if (!before) return false;
  const holds = before.holds;
  if (holds && typeof holds === "object" && !Array.isArray(holds) && (holds as Data)[HOLD_BILLING_CYCLE_RESET]) {
    return true;
  }
  return str(before.statusReason).toLowerCase().replace(/-/g, "_") === HOLD_BILLING_CYCLE_RESET;
}

/**
 * TAS-1184: the delegate price by Cairo year. 2026: Advertising 100, any other
 * type 500. From 2027: Advertising 600, Product 1000, other types stay 500.
 * Keep the same as itemPrice (tashil-web functions) and delegateFee (tashil-web).
 */
export function defaultDelegateFee(companyType: string, at: Date): number {
  const from2027 = Number(periodCodeAt(at).slice(0, 4)) >= 2027;
  const type = str(companyType);
  if (type === "Advertising") return from2027 ? 600 : 100;
  return from2027 && type === "Product" ? 1000 : 500;
}

/**
 * TAS-519: the activation fee the web charged until now, charged here only
 * with a count of this period (decision 1: only on a web approval write,
 * versionRaised). Deducted (the request's value is on `after`, decision 4)
 * or back from a billing-cycle reset (TAS-202). Amount: paymentAmount when
 * above zero, else defaultDelegateFee of the delegate's own company type
 * (decision 2) on the day of the activation.
 */
export function activationFee(input: {
  before: Data | null;
  after: Data;
  versionRaised: boolean;
  companyType: string;
  /** When the delegate was activated. */
  at: Date;
}): number {
  if (!input.versionRaised) return 0;
  if (!parseBool(input.after.isDeductedFromCompany) && !hadResetHold(input.before)) return 0;
  const n = Number(input.after.paymentAmount);
  if (Number.isFinite(n) && n > 0) return n;
  return defaultDelegateFee(input.companyType, input.at);
}

/** TAS-519: lastEventId of every ledger written by seed-billing-ledger.js. */
export const SEED_EVENT_ID = "seed-tas519";

export type SeedGroup = "active" | "pending_reupload" | "admin_suspend_hold" | "legacy_suspended";
export type SeedSkip =
  | "reset_or_expired_hold" | "legacy_reset_or_expired" | "suspended_before_period" | "not_counted_status";

/**
 * TAS-519 (Grok 23:20 point 1, 23:32 decision 3, 01:39 point 1): who was
 * already counted this period by the web, so the server counter must not
 * count (and charge) them again on their next return. `since` is
 * max(last reset of the counting chain, start of the period).
 * - active; pending after a supervisor ID re-upload (was active, TAS-772);
 * - suspended by hand (holds.admin_suspend) after `since` (no time on the
 *   hold = no trusted date = seeded);
 * - legacy suspended with no holds whose statusReason maps to admin_suspend
 *   (the web's inferHoldsFromStatusReason), unless its history shows the
 *   suspension came before `since` (no history = seeded: one missed count
 *   is better than a second fee).
 * Never: a non-active doc held by billing_cycle_reset or subscription_expired
 * (hold or legacy statusReason): those were not counted after the reset.
 */
export function seedGroupFor(data: Data, input: {sinceMs: number; lastSuspendedAtMs: number}):
  {group: SeedGroup} | {skip: SeedSkip} {
  const status = canonicalStatus(data.status);
  if (status === "active") return {group: "active"};
  const holds = parseHolds(data.holds);
  if (holds[HOLD_BILLING_CYCLE_RESET] || holds[HOLD_SUBSCRIPTION_EXPIRED]) return {skip: "reset_or_expired_hold"};
  if (status === "pending") {
    return str(data.statusReason) === "supervisor_id_reupload" ? {group: "pending_reupload"} : {skip: "not_counted_status"};
  }
  if (status !== "suspended") return {skip: "not_counted_status"};
  if (hasAnyHold(holds)) {
    const admin = holds[HOLD_ADMIN_SUSPEND];
    if (!admin) return {skip: "not_counted_status"};
    const at = ms(admin.at);
    return at === 0 || at > input.sinceMs ? {group: "admin_suspend_hold"} : {skip: "suspended_before_period"};
  }
  const inferred = inferHoldsFromStatusReason(data.status, data.statusReason, "", "seed");
  if (!inferred[HOLD_ADMIN_SUSPEND]) return {skip: "legacy_reset_or_expired"};
  if (input.lastSuspendedAtMs > 0 && input.lastSuspendedAtMs <= input.sinceMs) return {skip: "suspended_before_period"};
  return {group: "legacy_suspended"};
}

/** Latest move into suspended in a delegate's statusHistory rows (0 = none). */
export function lastSuspendedAtMs(rows: Data[]): number {
  let out = 0;
  for (const r of rows) {
    if (canonicalStatus(r.to) !== "suspended") continue;
    out = Math.max(out, ms(r.at), ms(r.writtenAt));
  }
  return out;
}
