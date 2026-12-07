/**
 * TAS-502 (user decision 30 Nov: «السيرفر هو اللي يزوّد totalApprovedDelegates»):
 * pure rules of the server billing counter. No firebase-admin here.
 */
import {HOLD_BILLING_CYCLE_RESET, canonicalStatus} from "./holds";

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
