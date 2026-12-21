/**
 * TAS-1104: pure logic of the attendance correction request (no Firebase
 * imports). A delegate asks to fix a past day (a missed check-out, a wrong
 * time, or a whole day with no record); HR, the company admin or the
 * company supervisor approves or rejects it. Everything is written by the
 * server (attendance_regularization.ts): the request, the lock that keeps
 * one pending request per company, delegate and day, and on approval the
 * attendance records and the attendance_adjustment_logs entry.
 *
 * Times are a day + minutes from its midnight in the company's zone, the
 * same rules as hrAddManualAttendance (parseManual, TAS-786).
 */
import {isManualRefusal, ManualRefusal, MAX_REASON, parseManual} from "./hr_manual_attendance_logic";
import {CAIRO_ZONE, zoneDay, zoneMidnightMs} from "./company_zone_logic";
import {SUPERVISOR_BROADCAST_PREFIX} from "./supervisor_broadcast_push";

type Doc = Record<string, unknown> | null | undefined;

/** How many days back a delegate may ask (same as an excused absence, TAS-370). */
export const MAX_BACK_DAYS = 7;
export const MAX_NOTE = 300;
export const MAX_PATH = 300;

export const REQUESTS = "attendance_regularization_requests";
export const LOCKS = "attendance_regularization_locks";

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/** A refusal: the HttpsError code, a stable reason for the app, an Arabic message. */
export type Refusal = {ok: false; code: ManualRefusal["code"] | "already-exists" | "not-found";
  reason: string; message: string};

function refuse(code: Refusal["code"], reason: string, message: string): Refusal {
  return {ok: false, code, reason, message};
}

export function isRefusal(x: unknown): x is Refusal {
  return isManualRefusal(x);
}

export interface RegularizationInput {
  organizationId: string;
  companyId: string;
  day: string;
  zone: string;
  inMs: number;
  outMs: number;
  reason: string;
  /** The check-in being corrected, or "" for a day with no record. */
  sessionId: string;
  attachmentPath: string;
}

/**
 * Parses the delegate's request. [delegateId] is the caller's own id
 * (callerDelegateId), never a value from the request.
 */
export function parseRegularization(data: unknown, delegateId: string, nowMs: number,
  zone: string = CAIRO_ZONE): RegularizationInput | Refusal {
  const d = (data && typeof data === "object") ? data as Record<string, unknown> : {};
  const base = parseManual({...d, delegateId, branchId: "", notes: ""}, nowMs, zone);
  if (isManualRefusal(base)) {
    if (base.reason === "no_reason") return refuse("invalid-argument", "no_reason", "اكتب سبب طلب التعديل.");
    return base;
  }
  const today = zoneMidnightMs(zoneDay(nowMs, zone), zone) as number;
  const dayStart = zoneMidnightMs(base.day, zone) as number;
  // Calendar days between the two midnights (23/25 h on a clock change).
  const back = Math.round((today - dayStart) / (24 * 3600 * 1000));
  if (back > MAX_BACK_DAYS) {
    return refuse("invalid-argument", "too_old", `يمكن طلب التعديل لآخر ${MAX_BACK_DAYS} أيام فقط.`);
  }
  if (base.reason.length > MAX_REASON) return refuse("invalid-argument", "reason_too_long", "السبب طويل جدًا.");
  const sessionId = str(d.attendanceSessionId);
  if (sessionId.includes("/")) return refuse("invalid-argument", "bad_session", "الجلسة غير صحيحة.");
  return {organizationId: base.organizationId, companyId: base.companyId, day: base.day, zone,
    inMs: base.inMs, outMs: base.outMs, reason: base.reason, sessionId, attachmentPath: str(d.attachmentPath)};
}

/**
 * The attachment is a file the delegate uploaded to its own leave
 * attachments folder of this company (storage.rules, TAS-679), or nothing.
 * Anything else (another delegate, another company, a path trick) is refused.
 */
export function attachmentOk(path: string, organizationId: string, companyId: string, selfIds: string[]): boolean {
  if (!path) return true;
  if (path.length > MAX_PATH || path.startsWith("/") || path.includes("..") || path.includes("//") ||
    path.includes("%") || path.includes("\\")) return false;
  return selfIds.filter(Boolean).some((id) => {
    const prefix = `organizations/${organizationId}/companies/${companyId}/leave_attachments/${id}/`;
    return path.startsWith(prefix) && path.length > prefix.length;
  });
}

/** One pending request per company, delegate and day. */
export function lockId(companyId: string, delegateId: string, day: string): string {
  return `${companyId}_${delegateId}_${day}`;
}

/** An attendance record of the delegate, reduced to what the request needs. */
export interface SessionRecord {
  id: string;
  type: string;
  atMs: number | null;
  checkOutTimeMs: number | null;
  checkOutDocId: string;
  relatedCheckInId: string;
  delegateId: string;
  userId: string;
  companyId: string;
  branchId: string;
  branchName: string;
  missingCheckOut: boolean;
}

export function toSessionRecord(id: string, data: Doc, toMs: (v: unknown) => number | null): SessionRecord {
  const d = data || {};
  return {
    id,
    type: str(d.type),
    atMs: toMs(d.timestamp),
    checkOutTimeMs: toMs(d.checkOutTime),
    checkOutDocId: str(d.checkOutDocId),
    relatedCheckInId: str(d.relatedCheckInId),
    delegateId: str(d.delegateId),
    userId: str(d.userId),
    companyId: str(d.companyId),
    branchId: str(d.branchId),
    branchName: str(d.branchName),
    missingCheckOut: d.missingCheckOut === true || d.isAutoCheckOut === true,
  };
}

/**
 * The session being corrected and its check-out among the delegate's
 * records, or a refusal. The check-out is found by the check-in's
 * checkOutDocId or by a check-out whose relatedCheckInId is the session
 * (old sessions have only the second link).
 */
export function findSession(records: SessionRecord[], sessionId: string, ids: string[], companyId: string,
  day: string, zone: string): {checkIn: SessionRecord; checkOut: SessionRecord | null} | Refusal {
  const checkIn = records.find((r) => r.id === sessionId && r.type === "check_in");
  if (!checkIn || checkIn.atMs == null) {
    return refuse("failed-precondition", "session_gone", "جلسة الحضور هذه لم تعد موجودة.");
  }
  const mine = ids.includes(checkIn.delegateId) || ids.includes(checkIn.userId);
  if (!mine || checkIn.companyId !== companyId) {
    return refuse("permission-denied", "not_own_session", "هذه الجلسة ليست لك.");
  }
  if (zoneDay(checkIn.atMs, zone) !== day) {
    return refuse("invalid-argument", "session_day", "الجلسة ليست في اليوم المختار.");
  }
  const checkOut = records.find((r) => r.type === "check_out" &&
    ((checkIn.checkOutDocId && r.id === checkIn.checkOutDocId) || r.relatedCheckInId === sessionId)) || null;
  return {checkIn, checkOut};
}

/** The records minus the session being corrected and its check-out. */
export function withoutSession(records: SessionRecord[], sessionId: string, checkOutId: string): SessionRecord[] {
  return records.filter((r) => r.id !== sessionId && (!checkOutId || r.id !== checkOutId) &&
    r.relatedCheckInId !== sessionId);
}

/** End of a session as the payroll reads it (checkOutTime, else its check-out doc). */
export function sessionEndMs(checkIn: SessionRecord, checkOut: SessionRecord | null): number | null {
  return checkIn.checkOutTimeMs ?? (checkOut ? checkOut.atMs : null);
}

/** The request document written by submitAttendanceRegularization. */
export function buildRequest(x: RegularizationInput, delegate: {id: string; name: string; phone: string},
  original: {inMs: number | null; outMs: number | null; branchName: string},
  ts: (ms: number) => unknown, now: unknown): Record<string, unknown> {
  return {
    companyUID: x.companyId,
    organizationUID: x.organizationId,
    delegateUID: delegate.id,
    delegateName: delegate.name,
    delegatePhone: delegate.phone,
    status: "pending",
    day: x.day,
    zone: x.zone,
    sessionDate: ts(zoneMidnightMs(x.day, x.zone) as number),
    attendanceSessionId: x.sessionId || null,
    branchName: original.branchName || null,
    originalCheckIn: original.inMs == null ? null : ts(original.inMs),
    originalCheckOut: original.outMs == null ? null : ts(original.outMs),
    requestedCheckIn: ts(x.inMs),
    requestedCheckOut: ts(x.outMs),
    reason: x.reason,
    attachmentPath: x.attachmentPath || null,
    createdAt: now,
    reviewedBy: null,
    reviewedByName: null,
    reviewedAt: null,
    reviewNote: null,
    adjustmentLogId: null,
  };
}

export interface ReviewInput {
  requestId: string;
  decision: "approve" | "reject";
  note: string;
}

export function parseReview(data: unknown): ReviewInput | Refusal {
  const d = (data && typeof data === "object") ? data as Record<string, unknown> : {};
  const requestId = str(d.requestId);
  if (!requestId || requestId.includes("/")) return refuse("invalid-argument", "missing_request", "الطلب غير محدد.");
  const decision = str(d.decision);
  if (decision !== "approve" && decision !== "reject") {
    return refuse("invalid-argument", "bad_decision", "القرار غير صحيح.");
  }
  const note = str(d.note);
  if (decision === "reject" && !note) return refuse("invalid-argument", "no_note", "اكتب سبب الرفض.");
  if (note.length > MAX_NOTE) return refuse("invalid-argument", "note_too_long", "الملاحظة طويلة جدًا.");
  return {requestId, decision, note};
}

/**
 * The writes that apply an approved request to an existing session: the
 * check-in update, the check-out (update when it exists, create when it
 * does not), and the audit record in the shape
 * HRAttendanceAdjustmentsScreen reads (same keys as the HR edit in
 * hr_delegate_attendance_detail_screen), type `regularization`.
 */
export function buildSessionEdit(req: Doc, checkIn: SessionRecord, checkOut: SessionRecord | null,
  ids: {checkOutId: string; auditId: string; requestId: string},
  by: {uid: string; name: string; role: string},
  ts: (ms: number) => unknown, now: unknown, del: unknown,
  inMs: number, outMs: number): {checkIn: Record<string, unknown>;
    checkOut: {create: boolean; data: Record<string, unknown>}; audit: Record<string, unknown>} {
  const r = req || {};
  const reason = str(r.reason);
  const stamp = {
    isManuallyAdjusted: true,
    lastAdjustedBy: by.name,
    lastAdjustedAt: now,
    adjustmentReason: reason,
    regularizationRequestId: ids.requestId,
  };
  const checkInUpdate: Record<string, unknown> = {
    ...stamp,
    timestamp: ts(inMs),
    checkOutTime: ts(outMs),
    checkOutDocId: ids.checkOutId,
    missingCheckOut: del,
    isAutoCheckOut: del,
    autoCheckOutReason: del,
    ...(checkIn.missingCheckOut ? {missingCheckOutResolvedBy: by.name, missingCheckOutResolvedAt: now} : {}),
  };
  const checkOutData: Record<string, unknown> = checkOut ? {
    ...stamp,
    timestamp: ts(outMs),
    isAutoCheckOut: del,
    autoCheckOutReason: del,
  } : {
    ...stamp,
    delegateId: checkIn.delegateId || checkIn.userId,
    userId: checkIn.userId || checkIn.delegateId,
    companyId: checkIn.companyId,
    organizationId: str(r.organizationUID),
    ...(checkIn.branchId ? {branchId: checkIn.branchId} : {}),
    ...(checkIn.branchName ? {branchName: checkIn.branchName} : {}),
    timestamp: ts(outMs),
    type: "check_out",
    relatedCheckInId: checkIn.id,
    deviceInfo: "طلب تعديل حضور معتمد",
    source: "regularization",
  };
  const origOut = sessionEndMs(checkIn, checkOut);
  const origIn = checkIn.atMs as number;
  return {
    checkIn: checkInUpdate,
    checkOut: {create: !checkOut, data: checkOutData},
    audit: {
      type: "regularization",
      regularizationRequestId: ids.requestId,
      companyUID: checkIn.companyId,
      organizationUID: str(r.organizationUID),
      delegateUID: str(r.delegateUID),
      delegateName: str(r.delegateName),
      delegatePhone: str(r.delegatePhone),
      delegateRole: "delegate",
      branchName: checkIn.branchName,
      attendanceSessionId: checkIn.id,
      checkInDocId: checkIn.id,
      checkOutDocId: ids.checkOutId,
      sessionDate: ts(zoneMidnightMs(str(r.day), str(r.zone) || CAIRO_ZONE) as number),
      originalCheckInTime: ts(origIn),
      newCheckInTime: ts(inMs),
      wasCheckInModified: origIn !== inMs,
      originalCheckOutTime: origOut == null ? null : ts(origOut),
      newCheckOutTime: ts(outMs),
      wasCheckOutModified: origOut !== outMs,
      isNewCheckOutCreated: !checkOut,
      originalDurationMinutes: origOut == null ? null : Math.round((origOut - origIn) / 60000),
      newDurationMinutes: Math.round((outMs - inMs) / 60000),
      adjustedByUID: by.uid,
      adjustedByName: by.name,
      adjustedByRole: by.role || "HR",
      reason,
      notes: null,
      adjustedAt: now,
    },
  };
}

function bothIds(companyId: string, organizationId: string): Record<string, string> {
  return {
    ...(companyId ? {companyUID: companyId, companyId} : {}),
    ...(organizationId ? {organizationUID: organizationId, organizationId} : {}),
  };
}

/**
 * New request: one notification for the company's supervisors and admins
 * (broadcast, supervisor_broadcast_push) and one per active HR user, with
 * fixed ids. Both spellings of the company and chain fields: the app reads
 * `*UID`, onNotificationCreated reads `*Id`.
 */
export function submitNotifications(requestId: string, req: Doc, hrUids: string[]):
  Array<{id: string; doc: Record<string, unknown>}> {
  const r = req || {};
  const co = str(r.companyUID);
  if (!co) return [];
  const name = str(r.delegateName) || "مندوب";
  const base = {
    ...bothIds(co, str(r.organizationUID)),
    title: "طلب تعديل حضور جديد",
    body: `${name} طلب تعديل حضور يوم ${str(r.day)}. راجعه من «تعديلات الحضور».`,
    type: "regularization_request",
    regularizationRequestId: requestId,
    targetDelegateId: str(r.delegateUID),
    isRead: false,
    createdBy: "system",
  };
  const out = [{id: `regularization_${requestId}`,
    doc: {...base, delegateUid: `${SUPERVISOR_BROADCAST_PREFIX}${co}`}}];
  for (const uid of Array.from(new Set(hrUids)).sort()) {
    if (uid) out.push({id: `regularization_${requestId}_${uid}`, doc: {...base, delegateUid: uid}});
  }
  return out;
}

/** The delegate's notification of the decision, fixed id per status. */
export function decisionNotification(requestId: string, req: Doc, status: "approved" | "rejected",
  note: string, byName: string): {id: string; doc: Record<string, unknown>} {
  const r = req || {};
  return {
    id: `regularization_${requestId}_${status}`,
    doc: {
      delegateUid: str(r.delegateUID),
      ...bothIds(str(r.companyUID), str(r.organizationUID)),
      title: status === "approved" ? "تمت الموافقة على طلب تعديل الحضور" : "تم رفض طلب تعديل الحضور",
      body: status === "approved" ?
        `تم اعتماد تعديل حضور يوم ${str(r.day)}.` :
        (note ? `تم رفض طلبك: ${note}` : "تم رفض طلبك."),
      type: status === "approved" ? "regularization_approved" : "regularization_rejected",
      requestId,
      isRead: false,
      createdBy: "system",
      senderName: byName,
    },
  };
}
