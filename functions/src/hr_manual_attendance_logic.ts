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
 * Times are a calendar day + minutes from its midnight in the company's zone
 * (review of 28 Nov; TAS-786: Asia/Dubai for an AED company, else
 * Africa/Cairo): the server builds the instants in that zone, so an HR browser on
 * another time zone cannot shift the session, and a session never crosses
 * midnight. Each chosen wall time is converted on its own (Codex review of
 * 29 Nov): a time that does not exist on the spring-forward day is refused,
 * and a time of the repeated hour on the fall-back day is its first
 * occurrence.
 */
import {cairoDay} from "./attendance_callables_logic";
import {CAIRO_ZONE, zoneDay, zoneLocalMs, zoneMidnightMs} from "./company_zone_logic";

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
  /** Calendar day in the company's zone, "YYYY-MM-DD". */
  day: string;
  /** TAS-786: IANA zone of the company (company_zone_logic.zoneFor). */
  zone: string;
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

/** Wall clock in Africa/Cairo of an instant: calendar day and minutes from its midnight. */
function cairoWall(ms: number): {day: string; minutes: number} {
  const parts = new Intl.DateTimeFormat("en-CA", {timeZone: "Africa/Cairo", year: "numeric", month: "2-digit",
    day: "2-digit", hour: "2-digit", minute: "2-digit", hourCycle: "h23"}).formatToParts(new Date(ms));
  const get = (t: string) => parts.find((p) => p.type === t)?.value || "";
  return {day: `${get("year")}-${get("month")}-${get("day")}`,
    minutes: parseInt(get("hour"), 10) * 60 + parseInt(get("minute"), 10)};
}

function parseDay(day: string): [number, number, number] | null {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(day);
  if (!m) return null;
  const [y, mo, d] = [parseInt(m[1], 10), parseInt(m[2], 10), parseInt(m[3], 10)];
  const probe = new Date(Date.UTC(y, mo - 1, d));
  if (probe.getUTCFullYear() !== y || probe.getUTCMonth() !== mo - 1 || probe.getUTCDate() !== d) return null;
  return [y, mo, d];
}

/**
 * The instant of Cairo wall time [minutes] (0..1440) on [day], or null when
 * the day is invalid. Cairo is UTC+2, or UTC+3 in summer time. `gap` is true
 * when that wall time does not exist (the skipped hour of the spring-forward
 * day); `ms` is then the switch instant. On the fall-back day the repeated
 * hour maps to its first occurrence. 1440 is the start of the next day.
 */
export function cairoLocalMs(day: string, minutes: number): {ms: number; gap: boolean} | null {
  const ymd = parseDay(day);
  if (!ymd) return null;
  const base = Date.UTC(ymd[0], ymd[1] - 1, ymd[2]) + minutes * 60000;
  const u = new Date(base); // its UTC fields = the requested Cairo wall time
  const want = {day: `${u.getUTCFullYear()}-${String(u.getUTCMonth() + 1).padStart(2, "0")}-` +
    `${String(u.getUTCDate()).padStart(2, "0")}`, minutes: u.getUTCHours() * 60 + u.getUTCMinutes()};
  const hits = [2, 3].map((o) => base - o * HOUR_MS).filter((t) => {
    const w = cairoWall(t);
    return w.day === want.day && w.minutes === want.minutes;
  });
  if (hits.length === 0) return {ms: base - 2 * HOUR_MS, gap: true};
  return {ms: Math.min(...hits), gap: false};
}

/** Start (ms) of the Cairo calendar day "YYYY-MM-DD", or null when invalid. */
export function cairoMidnightMs(day: string): number | null {
  const r = cairoLocalMs(day, 0);
  return r ? r.ms : null;
}

/** Start (ms) of the Cairo calendar day after "YYYY-MM-DD". */
export function cairoNextDayStartMs(day: string): number {
  return (cairoLocalMs(day, MINUTES_PER_DAY) as {ms: number}).ms;
}

/** Start (ms) of the Cairo calendar day that contains [ms]. */
export function cairoDayStartMs(ms: number): number {
  return cairoMidnightMs(cairoDay(ms)) as number;
}

/** Parses and checks the request against the clock (nowMs). */
export function parseManual(data: unknown, nowMs: number, zone: string = CAIRO_ZONE): ManualInput | ManualRefusal {
  const d = (data && typeof data === "object") ? data as Record<string, unknown> : {};
  const delegateId = str(d.delegateId);
  const organizationId = str(d.organizationId);
  const companyId = str(d.companyId);
  if (!delegateId || !organizationId || !companyId) {
    return refuse("invalid-argument", "missing_delegate", "بيانات المندوب غير مكتملة.");
  }
  const day = str(d.day);
  const midnight = zoneMidnightMs(day, zone);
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
  const inAt = zoneLocalMs(day, inMin, zone) as {ms: number; gap: boolean};
  const outAt = zoneLocalMs(day, outMin, zone) as {ms: number; gap: boolean};
  if (inAt.gap || (outAt.gap && outMin !== MINUTES_PER_DAY)) {
    return refuse("invalid-argument", "time_not_exist",
      "هذا الوقت غير موجود في هذا اليوم بسبب تغيير الساعة.");
  }
  const inMs = inAt.ms;
  const outMs = outAt.ms;
  if (outMs <= inMs) {
    return refuse("invalid-argument", "out_before_in",
      "يجب أن يكون وقت الانصراف بعد وقت الحضور في اليوم نفسه.");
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
    day, zone, inMs, outMs, reason, notes};
}

/**
 * Who may add a manual session: the super admin anywhere; HR, the company
 * admin and the company supervisor (one role: user decision 28 Nov) only in
 * their own company. Not the accountant, branches marketing, the chain
 * admin, technical support or a delegate. [canonRole] is
 * canonicalStaffRole(users.role) of the caller's users doc.
 *
 * TAS-578: a company role is scoped by its company only, not by the
 * organization the request names. Same as staffTargetOk in firestore.rules
 * (company roles reach their company's delegates in every chain). A delegate
 * linked to several chains (TAS-254) reaches the HR screen as the copy of any
 * of them, and the app sends that copy's organization; requiring it to be
 * the HR's own organization refused most delegates. The request's
 * organization still has to hold the delegate (membership check in
 * hrAddManualAttendance) and the branch, so it cannot widen the scope.
 */
export function mayAddManual(canonRole: string, caller: Doc, organizationId: string, companyId: string): boolean {
  if (canonRole === "super-admin") return true;
  if (!["hr", "company-admin", "supervisor"].includes(canonRole)) return false;
  const c = caller || {};
  const co = str(c.companyUID) || str(c.companyId);
  return !!co && !!str(organizationId) && co === companyId;
}

/**
 * The delegate's membership doc is a current member: it exists and is not
 * deleted, removed or archived (same rule as decideCheckIn). Adding a day
 * for a delegate who has left the company is refused.
 */
export function membershipActive(membership: Doc): boolean {
  if (!membership) return false;
  const status = str(membership.status).toLowerCase();
  return !["deleted", "removed", "archived"].includes(status);
}

/**
 * The ids the delegate's attendance may be keyed by: the requested id and
 * the ids on the server's membership doc (uid / userId / delegateId), at
 * most 10 (Firestore `in`).
 */
export function delegateIds(delegateId: string, membership: Doc): string[] {
  const m = membership || {};
  const ids = [delegateId, str(m.uid), str(m.userId), str(m.delegateId)].filter((v) => !!v);
  return [...new Set(ids)].slice(0, 10);
}

/** One of the delegate's attendance records, as the conflict check needs it. */
export interface ExistingRecord {
  id?: string;
  type?: unknown;
  atMs: number | null;
  /** Check-out time stored on the check-in (checkOutTime), if any. */
  endMs?: number | null;
  /** The check-in is closed (check-out, auto check-out or missing check-out). */
  closed?: boolean;
  /** On a check-in: the id of its check-out doc. */
  checkOutDocId?: string;
  /** On a check-out: the id of its check-in doc. */
  relatedCheckInId?: string;
}

/** Reduces a stored attendance doc to an ExistingRecord. */
export function toExistingRecord(id: string, data: Doc, toMs: (v: unknown) => number | null): ExistingRecord {
  const d = data || {};
  return {
    id,
    type: d.type,
    atMs: toMs(d.timestamp),
    endMs: toMs(d.checkOutTime),
    closed: d.checkOutTime != null || !!str(d.checkOutDocId) || d.isAutoCheckOut === true ||
      d.missingCheckOut === true,
    checkOutDocId: str(d.checkOutDocId),
    relatedCheckInId: str(d.relatedCheckInId),
  };
}

/**
 * Why the manual session [inMs, outMs] would clash with the delegate's
 * records (all of them in the company, by every id), or null:
 *  - day_has_session: a check-in on the same Cairo day (HR edits that
 *    session instead);
 *  - overlap: a record inside the period, or a session whose span (check-in
 *    to its check-out, read from checkOutTime or the linked check-out doc)
 *    covers part of it, e.g. a night shift 22:00-06:00 around 01:00-03:00;
 *  - open_session: a check-in with no check-out from the previous 24 h.
 * [sameDayOk] (TAS-1104, correcting an existing session) skips the
 * day_has_session rule.
 */
export function manualConflict(records: ExistingRecord[], inMs: number, outMs: number,
  zone: string = CAIRO_ZONE, sameDayOk = false): string | null {
  const day = zoneDay(inMs, zone);
  const outById = new Map<string, number>();
  const outByCheckIn = new Map<string, number>();
  for (const r of records) {
    if (str(r.type) !== "check_out" || r.atMs == null) continue;
    if (r.id) outById.set(r.id, r.atMs);
    if (r.relatedCheckInId) outByCheckIn.set(r.relatedCheckInId, r.atMs);
  }
  for (const r of records) {
    if (r.atMs == null) continue;
    if (str(r.type) === "check_out") {
      if (r.atMs >= inMs && r.atMs <= outMs) return "overlap";
      continue;
    }
    // TAS-1104: an approved correction of one session may share its day
    // with another session; only an overlap or an open session clashes.
    if (!sameDayOk && zoneDay(r.atMs, zone) === day) return "day_has_session";
    const end = r.endMs ?? (r.checkOutDocId ? outById.get(r.checkOutDocId) : undefined) ??
      (r.id ? outByCheckIn.get(r.id) : undefined) ?? null;
    if (end != null) {
      if (r.atMs <= outMs && end >= inMs) return "overlap";
    } else if (r.closed === true) {
      if (r.atMs >= inMs && r.atMs <= outMs) return "overlap";
    } else if (r.atMs <= outMs && r.atMs >= inMs - 24 * HOUR_MS) {
      return r.atMs >= inMs ? "overlap" : "open_session";
    }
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
      sessionDate: ts(zoneMidnightMs(x.day, x.zone || CAIRO_ZONE) as number),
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
