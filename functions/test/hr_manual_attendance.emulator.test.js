/**
 * Emulator test (TAS-395): hrAddManualAttendance against a real Firestore.
 *
 *   npm --prefix functions run build && bash scripts/emulators_exec.sh --only firestore \
 *     --project demo-tas395 "node --test functions/test/hr_manual_attendance.emulator.test.js"
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const ORG = "seed-fake-tas395-org";
const CO = "seed-fake-tas395-co";
const H = 3600 * 1000;

test("HR adds a manual session; others and bad input are refused", {skip: !live}, async () => {
  const admin = require("firebase-admin");
  if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas395"});
  const {hrAddManualAttendance} = require("../lib/hr_manual_attendance");
  const db = admin.firestore();

  await db.doc(`organizations/${ORG}/branches/b1`).set({name: "Fake Alpha", organizationUID: ORG});
  await db.doc(`organizations/${ORG}/companies/${CO}/delegates/d1`).set({status: "active"});
  const users = {
    hr1: {role: "hr", companyUID: CO, organizationUID: ORG, fullName: "HR Fake"},
    adm1: {role: "admin", companyUID: CO, organizationUID: ORG, fullName: "Admin Fake"},
    acc1: {role: "accountant", companyUID: CO, organizationUID: ORG},
    bm1: {role: "branches_marketing", companyUID: CO, organizationUID: ORG},
    hr9: {role: "hr", companyUID: "seed-fake-other-co", organizationUID: ORG},
    sa1: {role: "super_admin"},
    d1: {role: "delegate", companyUID: CO, organizationUID: ORG},
  };
  for (const [id, u] of Object.entries(users)) await db.doc(`users/${id}`).set(u);

  const ctx = (uid) => ({auth: {uid, token: {}}});
  // A Cairo day well in the past: 10 Nov 2026, 09:00-17:00 Cairo.
  const inMs = Date.UTC(2026, 10, 10, 7);
  const req = (extra = {}) => ({delegateId: "d1", organizationId: ORG, companyId: CO, branchId: "b1",
    checkInMs: inMs, checkOutMs: inMs + 8 * H, reason: "جهاز جديد بانتظار الموافقة", ...extra});
  const reasonOf = async (p) => {
    try {
      await p;
    } catch (e) {
      return (e.details && e.details.reason) || e.code;
    }
    return "accepted";
  };

  for (const uid of ["acc1", "bm1", "hr9", "d1"]) {
    assert.equal(await reasonOf(hrAddManualAttendance.run(req(), ctx(uid))), "not_allowed", uid);
  }
  assert.equal(await reasonOf(hrAddManualAttendance.run(req(), {})), "unauthenticated");
  assert.equal(await reasonOf(hrAddManualAttendance.run(req({checkOutMs: Date.now() + H, checkInMs: Date.now() - H}),
    ctx("hr1"))), "future");
  assert.equal(await reasonOf(hrAddManualAttendance.run(req({reason: ""}), ctx("hr1"))), "no_reason");
  assert.equal(await reasonOf(hrAddManualAttendance.run(req({delegateId: "d9"}), ctx("hr1"))), "not_member");
  assert.equal(await reasonOf(hrAddManualAttendance.run(req({branchId: "nope"}), ctx("hr1"))), "branch_not_found");
  assert.equal((await db.collection("attendance_logs").where("delegateId", "==", "d1").get()).size, 0);

  const res = await hrAddManualAttendance.run(req({notes: "اتأكدت"}), ctx("hr1"));
  assert.equal(res.ok, true);
  const ci = (await db.doc(`attendance_logs/${res.attendanceId}`).get()).data();
  const co = (await db.doc(`attendance_logs/${res.checkOutDocId}`).get()).data();
  assert.equal(ci.type, "check_in");
  assert.equal(ci.delegateId, "d1");
  assert.equal(ci.companyId, CO);
  assert.equal(ci.organizationId, ORG);
  assert.equal(ci.isManualEntry, true);
  assert.equal(ci.branchName, "Fake Alpha");
  assert.equal(ci.lastAdjustedBy, "HR Fake");
  assert.equal(ci.createdBy, "hr1");
  assert.equal(ci.checkOutDocId, res.checkOutDocId);
  assert.equal(ci.timestamp.toMillis(), inMs);
  assert.equal(ci.checkOutTime.toMillis(), inMs + 8 * H);
  assert.equal(co.type, "check_out");
  assert.equal(co.relatedCheckInId, res.attendanceId);
  const audit = await db.collection("attendance_adjustment_logs")
    .where("attendanceId", "==", res.attendanceId).get();
  assert.equal(audit.size, 1);
  assert.equal(audit.docs[0].get("type"), "manual_entry");
  assert.equal(audit.docs[0].get("adjustedByUid"), "hr1");

  // Same Cairo day again (even late evening): refused.
  assert.equal(await reasonOf(hrAddManualAttendance.run(req({checkInMs: inMs + 10 * H, checkOutMs: inMs + 11 * H}),
    ctx("adm1"))), "day_has_session");
  // The next day by the company admin, and by a super admin: accepted.
  assert.equal((await hrAddManualAttendance.run(req({checkInMs: inMs + 24 * H, checkOutMs: inMs + 30 * H}),
    ctx("adm1"))).ok, true);
  assert.equal((await hrAddManualAttendance.run(req({checkInMs: inMs + 48 * H, checkOutMs: inMs + 50 * H,
    branchId: ""}), ctx("sa1"))).ok, true);
  assert.equal((await db.collection("attendance_logs").where("delegateId", "==", "d1").get()).size, 6);
});
