/**
 * TAS-362: which check-ins are forgotten sessions, and what the job writes.
 *
 * A check-in with no check-out 11.5 h after it started is marked
 * `missingCheckOut: true` (no check-out time, so zero hours) and waits for HR
 * to set the check-out. The delegate gets one notification per session.
 */

/** Same window as the app (kAttendanceAutoCloseAfter). */
export const FORGOTTEN_AFTER_MS = (11 * 60 + 30) * 60 * 1000;
/** How far back the hourly job looks (older ones were handled by earlier runs). */
export const LOOKBACK_MS = 48 * 60 * 60 * 1000;

type Doc = Record<string, unknown> | null | undefined;

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/** Where the rule start date lives (same doc the app reads, MissingCheckOutRule). */
export const RULE_CONFIG_PATH = "system_config/attendance_rules";
export const RULE_FROM_FIELD = "missingCheckOutRuleFrom";

/**
 * Start of the rule in ms from the config doc, or null when the rule is off
 * (doc missing, field missing, or not a Timestamp). Sessions that started
 * before this date are never marked or notified (user decision 2026-12-18:
 * the rule starts from the deploy date, not retroactive).
 */
export function ruleFromMs(config: Doc): number | null {
  const v = (config || {})[RULE_FROM_FIELD] as {toMillis?: unknown} | null | undefined;
  if (v == null || typeof v !== "object" || typeof v.toMillis !== "function") return null;
  const ms = (v.toMillis as () => unknown)();
  return typeof ms === "number" && Number.isFinite(ms) ? ms : null;
}

/**
 * The time window of check-ins the job queries: [now-48h, now-11.5h], and
 * never before the rule start date.
 */
export function window(nowMs: number, ruleFrom: number | null = null): {fromMs: number; toMs: number} {
  const fromMs = Math.max(nowMs - LOOKBACK_MS, ruleFrom ?? -Infinity);
  return {fromMs, toMs: nowMs - FORGOTTEN_AFTER_MS};
}

/**
 * True when the record is an open check-in old enough to be forgotten and not
 * handled yet, and it started on or after the rule start date ([ruleFrom];
 * null = rule off = false). Firestore cannot query a missing field, so the
 * job queries by type + time and filters here.
 */
export function isForgotten(
  data: Doc,
  checkInMs: number | null,
  nowMs: number,
  ruleFrom: number | null,
): boolean {
  const d = data || {};
  if (ruleFrom == null) return false; // rule off: mark nothing
  if (str(d.type) !== "check_in") return false;
  if (checkInMs == null || nowMs - checkInMs < FORGOTTEN_AFTER_MS) return false;
  if (checkInMs < ruleFrom) return false; // started before the rule: never marked
  if (d.checkOutTime != null) return false; // closed (by the delegate, HR, or an old app build)
  if (d.missingCheckOut === true || d.isAutoCheckOut === true) return false;
  return true;
}

/** Fields stamped on the check-in (the server timestamp is added by the caller). */
export function markFields(): Record<string, unknown> {
  return {missingCheckOut: true, missingCheckOutBy: "server"};
}

/** Delegate notification (message 3.17 in USER-SCENARIOS/01-delegate-messages.md). */
export function notificationFor(checkInId: string, data: Doc): {id: string; doc: Record<string, unknown>} | null {
  const d = data || {};
  const delegateId = str(d.delegateId) || str(d.userId);
  if (!delegateId) return null;
  const branch = str(d.branchName);
  const where = branch ? `في ${branch} ` : "";
  return {
    // One notification per session, whatever the number of runs.
    id: `missing_checkout_${checkInId}`,
    doc: {
      delegateUid: delegateId,
      organizationId: str(d.organizationId) || str(d.organizationUID),
      companyId: str(d.companyId) || str(d.companyUID),
      title: "ماسجلتش انصراف",
      body: `حضورك ${where}مالوش انصراف، فساعاته مش محسوبة لحد ما الـ HR يسجلها. كلّم المشرف.`,
      type: "attendance_missing_checkout",
      attendanceId: checkInId,
      isRead: false,
    },
  };
}
