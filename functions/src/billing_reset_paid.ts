/**
 * TAS-877: "paid for the current period" for lifting billing_cycle_reset in a
 * paid chain through setDelegateHold. Same rule as the web gate (TAS-821,
 * youssefathalla/tashil delegate-status.ts loadBillingResetGate):
 *   subscription_coverage/{periodCodeAt(now)}_{uid} with status "paid", or
 *   the app registration delegate_requests/{uid} covering the period
 *   (requestCoversPeriod: paid, or waived for a period that ends on or before
 *   the default last free-promotion day).
 * The uid is the one of the request path (organizations/../delegates/{uid}),
 * the same doc applyHoldChange writes. Any read failure = not paid (fail
 * closed: the caller gets hold_not_allowed, not a generic error).
 * On purpose, as on the web: the default last free day (not the config
 * value, the same choice startBillingCycle makes); coverage is per person,
 * not per chain; the current period is periodCodeAt(now) (no grace days);
 * the read is outside the hold transaction (a refund right after suspends
 * the delegate again, TAS-586).
 */
import {periodCodeAt} from "./billing_cycle";
import {HOLD_BILLING_CYCLE_RESET, isOrgAdminRole, isTechSupportRole} from "./holds";
import {requestCoversPeriod} from "./subscription_logic";
import {coverageDocId} from "./subscription_jobs";

type Data = Record<string, unknown>;

interface DocLike {
  exists: boolean;
  data(): Data | undefined;
}

/** The few Firestore calls this needs (admin.firestore() fits). */
export interface PaidReadDb {
  collection(path: string): {doc(id: string): {get(): Promise<DocLike>}};
}

export const COVERAGE_COLLECTION = "subscription_coverage";
export const REQUESTS_COLLECTION = "delegate_requests";

/**
 * Only a billing_cycle_reset remove in a paid chain by a chain admin or
 * technical support needs the read: super-admin lifts it anyway, and a
 * company admin (or any other role) is refused anyway, so no read for them.
 */
export function needsPaidForPeriodRead(a: {
  hold: unknown; op: unknown; freeChain: boolean; uid: string; callerRole: unknown;
}): boolean {
  return a.hold === HOLD_BILLING_CYCLE_RESET && a.op === "remove" && !a.freeChain &&
    a.uid.trim() !== "" && (isOrgAdminRole(a.callerRole) || isTechSupportRole(a.callerRole));
}

/** Pure: true when the coverage doc is paid or the registration covers [periodCode]. */
export function paidForPeriodFrom(
  coverage: Data | null | undefined,
  registration: Data | null | undefined,
  periodCode: string,
): boolean {
  const status = typeof coverage?.status === "string" ? coverage.status.trim() : "";
  if (status === "paid") return true;
  return !!registration && requestCoversPeriod(registration, periodCode);
}

export async function loadPaidForPeriod(
  db: PaidReadDb,
  uid: string,
  now: Date,
  warn?: (msg: string, meta: Data) => void,
): Promise<boolean> {
  const id = typeof uid === "string" ? uid.trim() : "";
  if (!id) return false;
  const periodCode = periodCodeAt(now);
  try {
    const [cov, reg] = await Promise.all([
      db.collection(COVERAGE_COLLECTION).doc(coverageDocId(periodCode, id)).get(),
      db.collection(REQUESTS_COLLECTION).doc(id).get(),
    ]);
    return paidForPeriodFrom(
      cov.exists ? cov.data() : null,
      reg.exists ? reg.data() : null,
      periodCode,
    );
  } catch (e) {
    warn?.("setDelegateHold: paid-for-period read failed; treated as not paid", {uid: id, message: String(e)});
    return false;
  }
}
