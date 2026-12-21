/**
 * TAS-1104: attendance correction requests (GitHub #1187).
 *
 * submitAttendanceRegularization: a delegate asks to fix one past day of
 *   its own (a missed check-out, a wrong time, or a whole day with no
 *   record), with a reason and an optional photo. Checked like
 *   hrAddManualAttendance (company zone, same day, no future time) plus
 *   at most MAX_BACK_DAYS back, current membership, the session is its own,
 *   and no clash with its other records. One pending request per company,
 *   delegate and day: a lock doc created in the same transaction.
 * reviewAttendanceRegularization: HR, the company admin or the company
 *   supervisor of that company (or a super admin; mayAddManual) approves or
 *   rejects. Approval applies the times and writes an
 *   attendance_adjustment_logs entry (type regularization) in one
 *   transaction, after checking the records again.
 * cancelAttendanceRegularization: the delegate withdraws its pending request.
 *
 * The request and the lock are server-only (firestore.rules); the request
 * is read by its delegate and by the company's staff.
 *
 * Deploy (named only, tashil-dev first, prod with the release):
 *   functions:tashil-mobile-notifications:submitAttendanceRegularization,
 *   functions:tashil-mobile-notifications:reviewAttendanceRegularization,
 *   functions:tashil-mobile-notifications:cancelAttendanceRegularization
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldValue, getFirestore, Timestamp} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {
  attachmentOk,
  buildRequest,
  buildSessionEdit,
  decisionNotification,
  findSession,
  isRefusal,
  LOCKS,
  lockId,
  parseRegularization,
  parseReview,
  Refusal,
  REQUESTS,
  sessionEndMs,
  SessionRecord,
  submitNotifications,
  toSessionRecord,
  withoutSession,
} from "./attendance_regularization_logic";
import {
  buildManualDocs,
  delegateIds,
  manualConflict,
  mayAddManual,
  membershipActive,
  toExistingRecord,
} from "./hr_manual_attendance_logic";
import {zoneFor} from "./company_zone_logic";
import {callerDelegateId, callerSelfIds} from "./caller_delegate_id";
import {canonicalStaffRole} from "./staff_claims_sync_logic";
import {isActiveHr} from "./leave_reminders_logic";

if (getApps().length === 0) initializeApp();

type Db = FirebaseFirestore.Firestore;
type Data = FirebaseFirestore.DocumentData;

function fail(r: Refusal): never {
  throw new functions.https.HttpsError(r.code, r.message, {reason: r.reason, message: r.message});
}

function refusal(code: Refusal["code"], reason: string, message: string): Refusal {
  return {ok: false, code, reason, message};
}

const toMs = (v: unknown) => v instanceof Timestamp ? v.toMillis() : null;
const pick = (...vals: unknown[]) => String(vals.find((v) => typeof v === "string" && v.trim()) || "").trim();

function conflictRefusal(conflict: string): Refusal {
  return refusal("failed-precondition", conflict,
    conflict === "day_has_session" ?
      "لك حضور مسجّل في هذا اليوم. اختر الجلسة لتعديلها." :
      conflict === "open_session" ?
        "لك جلسة مفتوحة قبل هذا الوقت. اطلب تعديل انصرافها أولًا." :
        "يتداخل هذا الوقت مع جلسة حضور أخرى.");
}

async function companyZone(db: Db, companyId: string): Promise<string> {
  return companyId && !companyId.includes("/") ?
    zoneFor((await db.collection("company_payroll_configs").doc(companyId).get()).data()) : zoneFor(null);
}

/** Every attendance record of the delegate in the company, under any of its ids. */
async function delegateRecords(get: (q: FirebaseFirestore.Query) => Promise<FirebaseFirestore.QuerySnapshot>,
  db: Db, companyId: string, ids: string[]): Promise<Map<string, Data>> {
  const col = db.collection("attendance_logs");
  const [byDelegate, byUser] = await Promise.all([
    get(col.where("companyId", "==", companyId).where("delegateId", "in", ids)),
    get(col.where("companyId", "==", companyId).where("userId", "in", ids)),
  ]);
  const seen = new Map<string, Data>();
  for (const d of [...byDelegate.docs, ...byUser.docs]) seen.set(d.id, d.data());
  return seen;
}

function conflictFor(records: Map<string, Data>, sessionId: string, checkOutId: string,
  inMs: number, outMs: number, zone: string): string | null {
  const list = [...records].map(([id, data]) => toSessionRecord(id, data, toMs));
  const rest = sessionId ? withoutSession(list, sessionId, checkOutId) : list;
  const restIds = new Set(rest.map((r) => r.id));
  const existing = [...records].filter(([id]) => restIds.has(id)).map(([id, data]) => toExistingRecord(id, data, toMs));
  return manualConflict(existing, inMs, outMs, zone, !!sessionId);
}

export const submitAttendanceRegularization = functions
  .region("us-central1")
  .https.onCall(async (data: unknown, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "سجّل الدخول أولًا.");
    const token = context.auth.token as Record<string, unknown>;
    const delegateId = callerDelegateId(context.auth.uid, token);
    const selfIds = callerSelfIds(context.auth.uid, token);
    const db = getFirestore();
    const rawCompany = (data && typeof data === "object") ? (data as {companyId?: unknown}).companyId : null;
    const zone = await companyZone(db, typeof rawCompany === "string" ? rawCompany.trim() : "");
    const input = parseRegularization(data, delegateId, Date.now(), zone);
    if (isRefusal(input)) fail(input);

    const member = await db.collection("organizations").doc(input.organizationId)
      .collection("companies").doc(input.companyId).collection("delegates").doc(delegateId).get();
    if (!member.exists || !membershipActive(member.data())) {
      fail(refusal("permission-denied", "not_member", "أنت لست عضوًا حاليًا في هذه الشركة."));
    }
    if (!attachmentOk(input.attachmentPath, input.organizationId, input.companyId, selfIds)) {
      fail(refusal("invalid-argument", "bad_attachment", "المرفق غير صحيح."));
    }
    const m = member.data() || {};
    const ids = [...new Set([...delegateIds(delegateId, m), ...selfIds])].slice(0, 10);
    const records = await delegateRecords((q) => q.get(), db, input.companyId, ids);
    let original: {inMs: number | null; outMs: number | null; branchName: string} =
      {inMs: null, outMs: null, branchName: ""};
    let checkOutId = "";
    if (input.sessionId) {
      const list = [...records].map(([id, d]) => toSessionRecord(id, d, toMs));
      const found = findSession(list, input.sessionId, ids, input.companyId, input.day, input.zone);
      if (isRefusal(found)) fail(found);
      checkOutId = found.checkOut ? found.checkOut.id : "";
      original = {inMs: found.checkIn.atMs, outMs: sessionEndMs(found.checkIn, found.checkOut),
        branchName: found.checkIn.branchName};
      if (original.inMs === input.inMs && original.outMs === input.outMs) {
        fail(refusal("invalid-argument", "no_change", "الأوقات المطلوبة هي نفس المسجّلة."));
      }
    }
    const conflict = conflictFor(records, input.sessionId, checkOutId, input.inMs, input.outMs, input.zone);
    if (conflict) fail(conflictRefusal(conflict));

    const user = (await db.collection("users").doc(delegateId).get()).data() || {};
    const delegate = {id: delegateId, name: pick(user.fullName, m.fullName, user.name, m.name),
      phone: pick(user.phoneNumber, m.phoneNumber, user.phone, m.phone)};
    const reqRef = db.collection(REQUESTS).doc();
    const lockRef = db.collection(LOCKS).doc(lockId(input.companyId, delegateId, input.day));
    const doc = buildRequest(input, delegate, original, (ms) => Timestamp.fromMillis(ms),
      FieldValue.serverTimestamp());
    try {
      await db.runTransaction(async (tx) => {
        tx.create(lockRef, {requestId: reqRef.id, companyUID: input.companyId, delegateUID: delegateId,
          day: input.day, createdAt: FieldValue.serverTimestamp()});
        tx.create(reqRef, doc);
      });
    } catch (e) {
      // 6 = ALREADY_EXISTS: a pending request for that day already exists.
      if ((e as {code?: unknown}).code === 6) {
        fail(refusal("already-exists", "duplicate_pending",
          "لديك طلب تعديل لهذا اليوم ما زال قيد المراجعة."));
      }
      throw e;
    }

    // Notifications: best effort after the request exists (it is what counts).
    try {
      const users = await db.collection("users").where("companyUID", "==", input.companyId).get();
      const hr = users.docs.filter((u) => isActiveHr(u.data())).map((u) => u.id);
      const batch = db.batch();
      for (const n of submitNotifications(reqRef.id, doc, hr)) {
        batch.set(db.collection("notifications").doc(n.id), {...n.doc, createdAt: FieldValue.serverTimestamp()});
      }
      await batch.commit();
    } catch (e) {
      functions.logger.warn("submitAttendanceRegularization notify failed", {requestId: reqRef.id, error: String(e)});
    }
    functions.logger.info("submitAttendanceRegularization", {requestId: reqRef.id, delegateId,
      companyId: input.companyId, day: input.day});
    return {ok: true, requestId: reqRef.id};
  });

export const cancelAttendanceRegularization = functions
  .region("us-central1")
  .https.onCall(async (data: unknown, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "سجّل الدخول أولًا.");
    const token = context.auth.token as Record<string, unknown>;
    const selfIds = callerSelfIds(context.auth.uid, token);
    const requestId = (data && typeof data === "object") ?
      String((data as {requestId?: unknown}).requestId || "").trim() : "";
    if (!requestId || requestId.includes("/")) fail(refusal("invalid-argument", "missing_request", "الطلب غير محدد."));
    const db = getFirestore();
    const reqRef = db.collection(REQUESTS).doc(requestId);
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(reqRef);
      const r = snap.data();
      if (!r) fail(refusal("not-found", "not_found", "الطلب غير موجود."));
      if (!selfIds.includes(String(r.delegateUID || ""))) {
        fail(refusal("permission-denied", "not_owner", "هذا الطلب ليس لك."));
      }
      if (r.status !== "pending") fail(refusal("failed-precondition", "already_reviewed", "تمت مراجعة الطلب بالفعل."));
      tx.update(reqRef, {status: "cancelled", reviewedAt: FieldValue.serverTimestamp()});
      tx.delete(db.collection(LOCKS).doc(lockId(String(r.companyUID), String(r.delegateUID), String(r.day))));
    });
    return {ok: true};
  });

export const reviewAttendanceRegularization = functions
  .region("us-central1")
  .https.onCall(async (data: unknown, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "سجّل الدخول أولًا.");
    const uid = context.auth.uid;
    const input = parseReview(data);
    if (isRefusal(input)) fail(input);
    const db = getFirestore();
    const reqRef = db.collection(REQUESTS).doc(input.requestId);
    const first = (await reqRef.get()).data();
    if (!first) fail(refusal("not-found", "not_found", "الطلب غير موجود."));
    const companyId = String(first.companyUID || "");
    const orgId = String(first.organizationUID || "");
    const delegateId = String(first.delegateUID || "");

    const caller = (await db.collection("users").doc(uid).get()).data() || {};
    if (!mayAddManual(canonicalStaffRole(caller.role), caller, orgId, companyId)) {
      fail(refusal("permission-denied", "not_allowed", "غير مسموح لك بمراجعة هذا الطلب."));
    }
    const byName = pick(caller.fullName, caller.name, caller.displayName) || "الموارد البشرية";
    const by = {uid, name: byName, role: String(caller.role || "HR")};
    const member = await db.collection("organizations").doc(orgId)
      .collection("companies").doc(companyId).collection("delegates").doc(delegateId).get();
    const ids = delegateIds(delegateId, member.data());
    const zone = String(first.zone || "") || await companyZone(db, companyId);
    const ts = (ms: number) => Timestamp.fromMillis(ms);
    const now = FieldValue.serverTimestamp();
    const status = input.decision === "approve" ? "approved" : "rejected";
    let auditId: string | null = null;

    try {
      await db.runTransaction(async (tx) => {
        const snap = await tx.get(reqRef);
        const r = snap.data() || {};
        if (r.status !== "pending") {
          fail(refusal("failed-precondition", "already_reviewed", "تمت مراجعة الطلب بالفعل."));
        }
        const inMs = toMs(r.requestedCheckIn) as number;
        const outMs = toMs(r.requestedCheckOut) as number;
        const sessionId = String(r.attendanceSessionId || "");
        const writes: Array<() => void> = [];
        if (input.decision === "approve") {
          if (!member.exists || !membershipActive(member.data())) {
            fail(refusal("failed-precondition", "not_member", "المندوب ليس عضوًا حاليًا في هذه الشركة."));
          }
          const records = await delegateRecords((q) => tx.get(q), db, companyId, ids);
          const auditRef = db.collection("attendance_adjustment_logs").doc();
          auditId = auditRef.id;
          if (sessionId) {
            const list: SessionRecord[] = [...records].map(([id, d]) => toSessionRecord(id, d, toMs));
            const found = findSession(list, sessionId, ids, companyId, String(r.day), zone);
            if (isRefusal(found)) fail(found);
            const conflict = conflictFor(records, sessionId, found.checkOut?.id || "", inMs, outMs, zone);
            if (conflict) fail(conflictRefusal(conflict));
            const outRef = found.checkOut ?
              db.collection("attendance_logs").doc(found.checkOut.id) : db.collection("attendance_logs").doc();
            const edit = buildSessionEdit(r, found.checkIn, found.checkOut,
              {checkOutId: outRef.id, auditId: auditRef.id, requestId: reqRef.id}, by, ts, now,
              FieldValue.delete(), inMs, outMs);
            writes.push(() => {
              tx.update(db.collection("attendance_logs").doc(found.checkIn.id), edit.checkIn);
              if (edit.checkOut.create) tx.create(outRef, edit.checkOut.data);
              else tx.update(outRef, edit.checkOut.data);
              tx.create(auditRef, edit.audit);
            });
          } else {
            const conflict = conflictFor(records, "", "", inMs, outMs, zone);
            if (conflict) fail(conflictRefusal(conflict));
            const day = String(r.day);
            const inRef = db.collection("attendance_logs").doc(`manual_${companyId}_${delegateId}_${day}`);
            const outRef = db.collection("attendance_logs").doc(`${inRef.id}_out`);
            const docs = buildManualDocs({delegateId, organizationId: orgId, companyId, branchId: "", branchName: "",
              day, zone, inMs, outMs, reason: String(r.reason || ""), notes: ""},
            {checkInId: inRef.id, checkOutId: outRef.id, auditId: auditRef.id}, by,
            {name: String(r.delegateName || ""), phone: String(r.delegatePhone || ""), photoUrl: "",
              role: "delegate"}, ts, now);
            const tag = {source: "regularization", deviceInfo: "طلب تعديل حضور معتمد",
              regularizationRequestId: reqRef.id};
            writes.push(() => {
              tx.create(inRef, {...docs.checkIn, ...tag});
              tx.create(outRef, {...docs.checkOut, ...tag});
              tx.create(auditRef, {...docs.audit, type: "regularization", regularizationRequestId: reqRef.id});
            });
          }
        }
        // All reads are done: write.
        for (const w of writes) w();
        tx.update(reqRef, {status, reviewedBy: uid, reviewedByName: byName, reviewedAt: now,
          reviewNote: input.note || null, adjustmentLogId: auditId});
        tx.delete(db.collection(LOCKS).doc(lockId(companyId, delegateId, String(r.day))));
        const n = decisionNotification(reqRef.id, r, status, input.note, byName);
        if (n.doc.delegateUid) tx.set(db.collection("notifications").doc(n.id), {...n.doc, createdAt: now});
      });
    } catch (e) {
      // 6 = ALREADY_EXISTS: a manual session of that day was written first.
      if ((e as {code?: unknown}).code === 6) fail(conflictRefusal("day_has_session"));
      throw e;
    }
    functions.logger.info("reviewAttendanceRegularization", {requestId: reqRef.id, status, by: uid,
      adjustmentLogId: auditId});
    return {ok: true, status, adjustmentLogId: auditId};
  });
