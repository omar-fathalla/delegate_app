/**
 * TAS-395: pure logic of hrAddManualAttendance (no Firebase imports).
 *
 * HR (or the company admin / company supervisor) adds a full session for a
 * delegate who could not record one, e.g. while a new phone waits for
 * approval (TAS-367), so the day is not counted absent in payroll. The
 * server checks who may do it and writes the check-in, the check-out and the
 * audit record in one batch. `isManualEntry` is a server-only field
 * (firestore.rules attendanceServerKeys).
 */
import {cairoDay} from "./attendance_callables_logic";

type Doc = Record<string, unknown> | null | undefined;

/** Longest session HR may add (a day shift with overtime fits). */
export const MAX_SESSION_MS = 24 * 60 * 60 * 1000;
export const MAX_REASON = 200;
export const MAX_NOTES = 500;

export interface ManualInput {
  delegateId: string;
  organizationId: string;
  companyId: string;
  branchId: string;
  branchName: string;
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

/** Parses and checks the request against the clock (nowMs). */
export function parseManual(data: unknown, nowMs: number): ManualInput | ManualRefusal {
  const d = (data && typeof data === "object") ? data as Record<string, unknown> : {};
  const delegateId = str(d.delegateId);
  const organizationId = str(d.organizationId);
  const companyId = str(d.companyId);
  if (!delegateId || !organizationId || !companyId) {
    return refuse("invalid-argument", "missing_delegate", "بيانات المندوب غير مكتملة.");
  }
  const inMs = int(d.checkInMs);
  const outMs = int(d.checkOutMs);
  if (inMs == null || outMs == null) {
    return refuse("invalid-argument", "missing_time", "حدّد وقت الحضور ووقت الانصراف.");
  }
  if (outMs <= inMs) {
    return refuse("invalid-argument", "out_before_in", "يجب أن يكون وقت الانصراف بعد وقت الحضور.");
  }
  if (outMs - inMs > MAX_SESSION_MS) {
    return refuse("invalid-argument", "too_long", "لا يمكن أن تزيد الجلسة على 24 ساعة.");
  }
  if (outMs > nowMs) {
    return refuse("invalid-argument", "future", "لا يمكن إضافة حضور لوقت لم يأتِ بعد.");
  }
  const reason = str(d.reason);
  if (!reason) return refuse("invalid-argument", "no_reason", "اختر سبب الحضور اليدوي.");
  if (reason.length > MAX_REASON) return refuse("invalid-argument", "reason_too_long", "السبب طويل جدًا.");
  const notes = str(d.notes);
  if (notes.length > MAX_NOTES) return refuse("invalid-argument", "notes_too_long", "الملاحظة طويلة جدًا.");
  return {delegateId, organizationId, companyId, branchId: str(d.branchId), branchName: str(d.branchName),
    inMs, outMs, reason, notes};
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

/** Start (ms) of the Cairo calendar day that contains [ms]. */
export function cairoDayStartMs(ms: number): number {
  const day = cairoDay(ms);
  const [y, m, dd] = day.split("-").map((x) => parseInt(x, 10));
  const noonUtc = Date.UTC(y, m - 1, dd, 12);
  // Cairo hour at 12:00 UTC gives the offset (2, or 3 in summer time).
  const h = parseInt(new Intl.DateTimeFormat("en-GB", {timeZone: "Africa/Cairo", hour: "2-digit",
    hourCycle: "h23"}).format(new Date(noonUtc)), 10);
  return Date.UTC(y, m - 1, dd) - (h - 12) * 3600 * 1000;
}

/** True when one of the delegate's records is a check-in on the same Cairo day. */
export function hasCheckInSameDay(records: Array<{type?: unknown; atMs: number | null}>, inMs: number): boolean {
  const day = cairoDay(inMs);
  return records.some((r) => r.atMs != null && str(r.type) !== "check_out" && cairoDay(r.atMs) === day);
}

/**
 * The three documents to write. Times are Timestamps built by the caller
 * ([ts]); server timestamps by [now] (FieldValue.serverTimestamp()).
 */
export function buildManualDocs(
  x: ManualInput,
  ids: {checkInId: string; checkOutId: string; auditId: string},
  by: {uid: string; name: string},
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
      delegateId: x.delegateId,
      attendanceId: ids.checkInId,
      checkOutDocId: ids.checkOutId,
      newCheckInTime: ts(x.inMs),
      newCheckOutTime: ts(x.outMs),
      newDurationMinutes: Math.round((x.outMs - x.inMs) / 60000),
      reason: x.reason,
      ...(x.notes ? {notes: x.notes} : {}),
      adjustedBy: by.name,
      adjustedByUid: by.uid,
      adjustedAt: now,
    },
  };
}
