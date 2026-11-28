/**
 * TAS-395: pure logic of hrAddManualAttendance (no Firebase imports).
 *
 * HR (or the company admin / company supervisor) adds a full session for a
 * delegate who could not record one, e.g. while a new phone waits for
 * approval (TAS-367), so the day is not counted absent in payroll. The
 * server checks who may do it and writes the check-in, the check-out and the
 * audit record in one batch. `isManualEntry` is a server-only field
 * (firestore.rules attendanceServerKeys).
 *
 * Times are a Cairo calendar day + minutes from its midnight (review of 28
 * Nov): the server builds the instants in Africa/Cairo, so an HR browser on
 * another time zone cannot shift the session, and a session never crosses
 * midnight.
 */
import {cairoDay} from "./attendance_callables_logic";

type Doc = Record<string, unknown> | null | undefined;

const MINUTES_PER_DAY = 24 * 60;
const HOUR_MS = 3600 * 1000;
export const MAX_REASON = 200;
export const MAX_NOTES = 500;

export interface ManualInput {
  delegateId: string;
  organizationId: string;
  companyId: string;
  branchId: string;
  branchName: string;
  /** Cairo calendar day, "YYYY-MM-DD". */
  day: string;
  inMs: number;
  outMs: number;
  reason: string;
  notes: string;
}

export type ManualRefusal = {ok: false; code: "invalid-argument" | "permission-denied" | "failed-precondition";
  reason: string; message: string};

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

function int(v: unknown): number | null {
  return typeof v === "number" && Number.isFinite(v) ? Math.round(v) : null;
}

function refuse(code: ManualRefusal["code"], reason: string, message: string): ManualRefusal {
  return {ok: false, code, reason, message};
}

export function isManualRefusal(x: unknown): x is ManualRefusal {
  return !!x && typeof x === "object" && (x as {ok?: unknown}).ok === false;
}

/** Cairo UTC offset in hours (2, or 3 in summer time) on that calendar day. */
function cairoOffsetHours(y: number, m: number, d: number): number {
  const noonUtc = Date.UTC(y, m - 1, d, 12);
  const h = parseInt(new Intl.DateTimeFormat("en-GB", {timeZone: "Africa/Cairo", hour: "2-digit",
    hourCycle: "h23"}).format(new Date(noonUtc)), 10);
  return h - 12;
}

/** Midnight (ms) of the Cairo calendar day "YYYY-MM-DD", or null when invalid. */
export function cairoMidnightMs(day: string): number | null {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(day);
  if (!m) return null;
  const [y, mo, d] = [parseInt(m[1], 10), parseInt(m[2], 10), parseInt(m[3], 10)];
  const probe = new Date(Date.UTC(y, mo - 1, d));
  if (probe.getUTCFullYear() !== y || probe.getUTCMonth() !== mo - 1 || probe.getUTCDate() !== d) return null;
  return Date.UTC(y, mo - 1, d) - cairoOffsetHours(y, mo, d) * HOUR_MS;
}

/** Start (ms) of the Cairo calendar day that contains [ms]. */
export function cairoDayStartMs(ms: number): number {
  return cairoMidnightMs(cairoDay(ms)) as number;
}

/** Parses and checks the request against the clock (nowMs). */
export function parseManual(data: unknown, nowMs: number): ManualInput | ManualRefusal {
  const d = (data && typeof data === "object") ? data as Record<string, unknown> : {};
  const delegateId = str(d.delegateId);
  const organizationId = str(d.organizationId);
  const companyId = str(d.companyId);
  if (!delegateId || !organizationId || !companyId) {
    return refuse("invalid-argument", "missing_delegate", "بيانات المندوب غير مكتملة.");
  }
  const day = str(d.day);
  const midnight = cairoMidnightMs(day);
  if (midnight == null) return refuse("invalid-argument", "missing_day", "حدّد اليوم.");
  const inMin = int(d.checkInMinutes);
  const outMin = int(d.checkOutMinutes);
  if (inMin == null || outMin == null) {
    return refuse("invalid-argument", "missing_time", "حدّد وقت الحضور ووقت الانصراف.");
  }
  if (inMin < 0 || outMin > MINUTES_PER_DAY || outMin <= inMin) {
    return refuse("invalid-argument", "out_before_in",
      "يجب أن يكون وقت الانصراف بعد وقت الحضور في اليوم نفسه.");
  }
  const inMs = midnight + inMin * 60000;
  const outMs = midnight + outMin * 60000;
  if (outMs > nowMs) {
    return refuse("invalid-argument", "future", "لا يمكن إضافة حضور لوقت لم يأتِ بعد.");
  }
  const reason = str(d.reason);
  if (!reason) return refuse("invalid-argument", "no_reason", "اختر سبب الحضور اليدوي.");
  if (reason.length > MAX_REASON) return refuse("invalid-argument", "reason_too_long", "السبب طويل جدًا.");
  const notes = str(d.notes);
  if (notes.length > MAX_NOTES) return refuse("invalid-argument", "notes_too_long", "الملاحظة طويلة جدًا.");
  return {delegateId, organizationId, companyId, branchId: str(d.branchId), branchName: str(d.branchName),
    day, inMs, outMs, reason, notes};
}

/**
 * Who may add a manual session: the super admin anywhere; HR, the company
 * admin and the company supervisor (one role: user decision 28 Nov) only in
 * their own company. Not the accountant, branches marketing, the chain
 * admin, technical support or a delegate. [canonRole] is
 * canonicalStaffRole(users.role) of the caller's users doc.
 */
export function mayAddManual(canonRole: string, caller: Doc, organizationId: string, companyId: string): boolean {
  if (canonRole === "super-admin") return true;
  if (!["hr", "company-admin", "supervisor"].includes(canonRole)) return false;
  const c = caller || {};
  const co = str(c.companyUID) || str(c.companyId);
  const org = str(c.organizationUID) || str(c.organizationId);
  return !!co && co === companyId && (!org || org === organizationId);
}

/** One of the delegate's attendance records, as the conflict check needs it. */
export interface ExistingRecord {
  type?: unknown;
  atMs: number | null;
  /** A check-in with no check-out yet (no checkOutTime / checkOutDocId). */
  open?: boolean;
}

/**
 * Why the manual session would clash with the delegate's records, or null:
 *  - a check-in on the same Cairo day (HR then edits that session instead);
 *  - any record (check-in or check-out) inside [inMs, outMs];
 *  - a check-in still open from the previous 24 h.
 */
export function manualConflict(records: ExistingRecord[], inMs: number, outMs: number): string | null {
  const day = cairoDay(inMs);
  for (const r of records) {
    if (r.atMs == null) continue;
    const isOut = str(r.type) === "check_out";
    if (!isOut && cairoDay(r.atMs) === day) return "day_has_session";
    if (r.atMs >= inMs && r.atMs <= outMs) return "overlap";
    if (!isOut && r.open === true && r.atMs < inMs && r.atMs >= inMs - 24 * HOUR_MS) return "open_session";
  }
  return null;
}

/**
 * The three documents to write. Times are Timestamps built by the caller
 * ([ts]); server timestamps by [now] (FieldValue.serverTimestamp()).
 * The audit record has the shape HRAttendanceAdjustmentsScreen reads
 * (same keys as the HR adjustment in hr_delegate_attendance_detail_screen),
 * plus `type: manual_entry`.
 */
export function buildManualDocs(
  x: ManualInput,
  ids: {checkInId: string; checkOutId: string; auditId: string},
  by: {uid: string; name: string; role: string},
  delegate: {name: string; phone: string; photoUrl: string; role: string},
  ts: (ms: number) => unknown,
  now: unknown,
): {checkIn: Record<string, unknown>; checkOut: Record<string, unknown>; audit: Record<string, unknown>} {
  const common = {
    delegateId: x.delegateId,
    userId: x.delegateId,
    companyId: x.companyId,
    organizationId: x.organizationId,
    ...(x.branchId ? {branchId: x.branchId} : {}),
    ...(x.branchName ? {branchName: x.branchName} : {}),
    ...(delegate.name ? {delegateName: delegate.name} : {}),
    deviceInfo: "حضور يدوي بواسطة الموارد البشرية",
    source: "hr_manual",
    isManualEntry: true,
    adjustmentReason: x.reason,
    ...(x.notes ? {adjustmentNotes: x.notes} : {}),
    lastAdjustedBy: by.name,
    lastAdjustedAt: now,
    createdBy: by.uid,
    createdByName: by.name,
    createdAt: now,
  };
  const minutes = Math.round((x.outMs - x.inMs) / 60000);
  return {
    checkIn: {
      ...common,
      type: "check_in",
      timestamp: ts(x.inMs),
      checkOutTime: ts(x.outMs),
      checkOutDocId: ids.checkOutId,
    },
    checkOut: {
      ...common,
      type: "check_out",
      timestamp: ts(x.outMs),
      relatedCheckInId: ids.checkInId,
    },
    audit: {
      type: "manual_entry",
      companyUID: x.companyId,
      organizationUID: x.organizationId,
      delegateUID: x.delegateId,
      delegateName: delegate.name,
      delegatePhone: delegate.phone,
      ...(delegate.photoUrl ? {delegatePhotoUrl: delegate.photoUrl} : {}),
      delegateRole: delegate.role || "delegate",
      branchName: x.branchName,
      attendanceSessionId: ids.checkInId,
      checkInDocId: ids.checkInId,
      checkOutDocId: ids.checkOutId,
      sessionDate: ts(cairoMidnightMs(x.day) as number),
      // No session existed: "original" = the new times, so the screen shows
      // the added session and its full duration as the difference.
      originalCheckInTime: ts(x.inMs),
      newCheckInTime: ts(x.inMs),
      wasCheckInModified: true,
      originalCheckOutTime: null,
      newCheckOutTime: ts(x.outMs),
      wasCheckOutModified: true,
      isNewCheckOutCreated: true,
      originalDurationMinutes: 0,
      newDurationMinutes: minutes,
      adjustedByUID: by.uid,
      adjustedByName: by.name,
      adjustedByRole: by.role || "HR",
      reason: x.reason,
      notes: x.notes || null,
      adjustedAt: now,
    },
  };
}
