/**
 * hrAddManualAttendance (TAS-395)
 *
 * HR, the company admin or the company supervisor of the delegate's company
 * (or a super admin) adds a full session for a delegate who could not record
 * one (e.g. a new phone waiting for approval, TAS-367), so payroll does not
 * count the day absent. Checks (hr_manual_attendance_logic.ts): the caller's
 * role, company and organization from its users doc, the delegate's current
 * membership in that company (not removed / archived), no future time,
 * check-out after check-in on the same day in the company's zone (TAS-786), a reason, and no clash with
 * the delegate's records in the company under any of its ids (same Cairo day,
 * overlap with a session span, open session). Writes the check-in, the
 * check-out and an attendance_adjustment_logs record (type manual_entry) in
 * one transaction. The check-in id is fixed per delegate and day, so two
 * requests at once cannot both write. `isManualEntry` and `manual_entry` logs
 * are server-only (firestore.rules).
 *
 * Deploy (named only, tashil-dev first, prod with the release):
 *   functions:tashil-mobile-notifications:hrAddManualAttendance
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldValue, getFirestore, Timestamp} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {
  buildManualDocs,
  delegateIds,
  isManualRefusal,
  manualConflict,
  ManualRefusal,
  mayAddManual,
  membershipActive,
  parseManual,
  toExistingRecord,
} from "./hr_manual_attendance_logic";
import {zoneFor} from "./company_zone_logic";
import {canonicalStaffRole} from "./staff_claims_sync_logic";

if (getApps().length === 0) initializeApp();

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

function conflictRefusal(conflict: string): ManualRefusal {
  return {ok: false, code: "failed-precondition", reason: conflict,
    message: conflict === "day_has_session" ?
      "للمندوب حضور في هذا اليوم. عدّل الجلسة الموجودة بدلًا من إضافة جلسة جديدة." :
      conflict === "open_session" ?
        "للمندوب جلسة مفتوحة قبل هذا الوقت. سجّل انصرافها أولًا." :
        "يتداخل هذا الوقت مع جلسة حضور أخرى للمندوب."};
}

export const hrAddManualAttendance = functions
  .region("us-central1")
  .https.onCall(async (data: unknown, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError("unauthenticated", "سجّل الدخول أولًا.");
    }
    const uid = context.auth.uid;
    const nowMs = Date.now();
    const db = getFirestore();
    // TAS-786: the day and the times are the company's wall clock (Dubai for
    // an AED company), same rule as the app's CompanyClock.zoneFor.
    const rawCompany = (data && typeof data === "object") ? (data as {companyId?: unknown}).companyId : null;
    const companyKey = typeof rawCompany === "string" ? rawCompany.trim() : "";
    const zone = companyKey && !companyKey.includes("/") ?
      zoneFor((await db.collection("company_payroll_configs").doc(companyKey).get()).data()) : zoneFor(null);
    const input = parseManual(data, nowMs, zone);
    if (isManualRefusal(input)) fail(input);

    const callerSnap = await db.collection("users").doc(uid).get();
    const caller = callerSnap.data() || {};
    if (!mayAddManual(canonicalStaffRole(caller.role), caller, input.organizationId, input.companyId)) {
      fail({ok: false, code: "permission-denied", reason: "not_allowed",
        message: "غير مسموح لك بإضافة حضور يدوي لهذا المندوب."});
    }
    const member = await db.collection("organizations").doc(input.organizationId)
      .collection("companies").doc(input.companyId).collection("delegates").doc(input.delegateId).get();
    if (!member.exists || !membershipActive(member.data())) {
      fail({ok: false, code: "failed-precondition", reason: "not_member",
        message: "المندوب ليس عضوًا حاليًا في هذه الشركة."});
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
    // One manual session per company, delegate and Cairo day: a fixed id, so
    // a second request at the same time fails on create (ALREADY_EXISTS). The
    // company is in the id because the clash check is per company too.
    const inRef = col.doc(`manual_${input.companyId}_${input.delegateId}_${input.day}`);
    const outRef = col.doc(`${inRef.id}_out`);
    const auditRef = db.collection("attendance_adjustment_logs").doc();
    // Every id the delegate's attendance may carry (the requested uid and the
    // ids on the membership doc), under delegateId or the legacy userId, in
    // this company only: the records payroll and the HR screen count
    // (hr_delegate_attendance_detail_screen fetch by companyId + both keys).
    const ids = delegateIds(input.delegateId, m);
    const toMs = (v: unknown) => v instanceof Timestamp ? v.toMillis() : null;

    try {
      await db.runTransaction(async (tx) => {
        const [byDelegate, byUser] = await Promise.all([
          tx.get(col.where("companyId", "==", input.companyId).where("delegateId", "in", ids)),
          tx.get(col.where("companyId", "==", input.companyId).where("userId", "in", ids)),
        ]);
        const seen = new Map<string, FirebaseFirestore.DocumentData>();
        for (const d of [...byDelegate.docs, ...byUser.docs]) seen.set(d.id, d.data());
        const records = [...seen].map(([id, data]) => toExistingRecord(id, data, toMs));
        const conflict = manualConflict(records, input.inMs, input.outMs, input.zone);
        if (conflict) fail(conflictRefusal(conflict));
        const docs = buildManualDocs(input, {checkInId: inRef.id, checkOutId: outRef.id, auditId: auditRef.id},
          {uid, name: byName, role: String(caller.role || "HR")}, delegateInfo,
          (ms) => Timestamp.fromMillis(ms), FieldValue.serverTimestamp());
        tx.create(inRef, docs.checkIn);
        tx.create(outRef, docs.checkOut);
        tx.create(auditRef, docs.audit);
      });
    } catch (e) {
      // 6 = ALREADY_EXISTS: another manual session of that day was written first.
      if ((e as {code?: unknown}).code === 6) fail(conflictRefusal("day_has_session"));
      throw e;
    }

    functions.logger.info("hrAddManualAttendance", {delegateId: input.delegateId, companyId: input.companyId,
      attendanceId: inRef.id, by: uid});
    return {ok: true, attendanceId: inRef.id, checkOutDocId: outRef.id};
  });
