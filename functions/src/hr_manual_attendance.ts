/**
 * hrAddManualAttendance (TAS-395)
 *
 * HR, the company admin or the company supervisor of the delegate's company
 * (or a super admin) adds a full session for a delegate who could not record
 * one (e.g. a new phone waiting for approval, TAS-367), so payroll does not
 * count the day absent. Checks (hr_manual_attendance_logic.ts): the caller's
 * role and company from its users doc, the delegate's membership in that
 * company, no future time, check-out after check-in, at most 24 h, a reason,
 * and no check-in of the delegate on the same Cairo day. Writes the check-in,
 * the check-out and an attendance_adjustment_logs record (type manual_entry)
 * in one transaction. `isManualEntry` is server-only (firestore.rules).
 *
 * Deploy (named only, tashil-dev first, prod with the release):
 *   functions:tashil-mobile-notifications:hrAddManualAttendance
 */
import * as admin from "firebase-admin";
import * as functions from "firebase-functions";
import {
  buildManualDocs,
  cairoDayStartMs,
  isManualRefusal,
  manualConflict,
  ManualRefusal,
  mayAddManual,
  parseManual,
} from "./hr_manual_attendance_logic";
import {canonicalStaffRole} from "./staff_claims_sync_logic";

if (admin.apps.length === 0) admin.initializeApp();

const DAY_MS = 24 * 60 * 60 * 1000;

function fail(r: ManualRefusal): never {
  throw new functions.https.HttpsError(r.code, r.message, {reason: r.reason, message: r.message});
}

async function branchName(db: FirebaseFirestore.Firestore, org: string, branchId: string): Promise<string | null> {
  const nested = await db.collection("organizations").doc(org).collection("branches").doc(branchId).get();
  const snap = nested.exists ? nested : await db.collection("branches").doc(branchId).get();
  if (!snap.exists) return null;
  const b = snap.data() || {};
  const bOrg = String(b.organizationUID || b.organizationId || org);
  if (!nested.exists && bOrg !== org) return null;
  return String(b.branchName || b.name || "").trim();
}

export const hrAddManualAttendance = functions
  .region("us-central1")
  .https.onCall(async (data: unknown, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError("unauthenticated", "سجّل الدخول أولًا.");
    }
    const uid = context.auth.uid;
    const nowMs = Date.now();
    const input = parseManual(data, nowMs);
    if (isManualRefusal(input)) fail(input);

    const db = admin.firestore();
    const callerSnap = await db.collection("users").doc(uid).get();
    const caller = callerSnap.data() || {};
    if (!mayAddManual(canonicalStaffRole(caller.role), caller, input.organizationId, input.companyId)) {
      fail({ok: false, code: "permission-denied", reason: "not_allowed",
        message: "غير مسموح لك بإضافة حضور يدوي لهذا المندوب."});
    }
    const member = await db.collection("organizations").doc(input.organizationId)
      .collection("companies").doc(input.companyId).collection("delegates").doc(input.delegateId).get();
    if (!member.exists) {
      fail({ok: false, code: "failed-precondition", reason: "not_member", message: "المندوب ليس ضمن هذه الشركة."});
    }
    if (input.branchId) {
      const name = await branchName(db, input.organizationId, input.branchId);
      if (name == null) {
        fail({ok: false, code: "failed-precondition", reason: "branch_not_found", message: "هذا الفرع غير موجود."});
      }
      if (name) input.branchName = name;
    }
    const byName = String(caller.fullName || caller.name || caller.displayName || "").trim() || "الموارد البشرية";
    // Delegate details for the audit record (HRAttendanceAdjustmentsScreen):
    // the users doc when there is one, else the membership doc.
    const delegateUser = (await db.collection("users").doc(input.delegateId).get()).data() || {};
    const m = member.data() || {};
    const pick = (...vals: unknown[]) => String(vals.find((v) => typeof v === "string" && v.trim()) || "").trim();
    const delegateInfo = {
      name: pick(delegateUser.fullName, m.fullName, delegateUser.name, m.name),
      phone: pick(delegateUser.phoneNumber, m.phoneNumber, delegateUser.phone, m.phone),
      photoUrl: pick(delegateUser.personalPhotoURL, m.personalPhotoURL),
      role: pick(delegateUser.role, m.role) || "delegate",
    };

    const col = db.collection("attendance_logs");
    const inRef = col.doc();
    const outRef = col.doc(`${inRef.id}_out`);
    const auditRef = db.collection("attendance_adjustment_logs").doc();
    const dayStart = cairoDayStartMs(input.inMs);
    // TAS-28: attendance is keyed by the delegate's id. HR sends the uid it
    // lists (delegate.uid), the same id payroll groups by; when TAS-28 makes
    // the delegateId claim differ from the uid, query both here.

    await db.runTransaction(async (tx) => {
      // Same index as delegateCheckIn's recent logs (delegateId, timestamp desc).
      const sameDay = await tx.get(col.where("delegateId", "==", input.delegateId)
        .where("timestamp", "<", admin.firestore.Timestamp.fromMillis(dayStart + DAY_MS))
        .orderBy("timestamp", "desc").limit(50));
      const records = sameDay.docs.map((d) => {
        const t = d.get("timestamp");
        return {
          type: d.get("type"),
          atMs: t instanceof admin.firestore.Timestamp ? t.toMillis() : null,
          open: d.get("checkOutTime") == null && !d.get("checkOutDocId") && d.get("missingCheckOut") !== true,
        };
      });
      const conflict = manualConflict(records, input.inMs, input.outMs);
      if (conflict) {
        fail({ok: false, code: "failed-precondition", reason: conflict,
          message: conflict === "day_has_session" ?
            "للمندوب حضور في هذا اليوم. عدّل الجلسة الموجودة بدلًا من إضافة جلسة جديدة." :
            conflict === "open_session" ?
              "للمندوب جلسة مفتوحة قبل هذا الوقت. سجّل انصرافها أولًا." :
              "يتداخل هذا الوقت مع سجل حضور أو انصراف آخر للمندوب."});
      }
      const docs = buildManualDocs(input, {checkInId: inRef.id, checkOutId: outRef.id, auditId: auditRef.id},
        {uid, name: byName, role: String(caller.role || "HR")}, delegateInfo,
        (ms) => admin.firestore.Timestamp.fromMillis(ms), admin.firestore.FieldValue.serverTimestamp());
      tx.create(inRef, docs.checkIn);
      tx.create(outRef, docs.checkOut);
      tx.create(auditRef, docs.audit);
    });

    functions.logger.info("hrAddManualAttendance", {delegateId: input.delegateId, companyId: input.companyId,
      attendanceId: inRef.id, by: uid});
    return {ok: true, attendanceId: inRef.id, checkOutDocId: outRef.id};
  });
