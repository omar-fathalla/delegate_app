/**
 * Emulator test (TAS-395): hrAddManualAttendance against a real Firestore.
 *
 *   npm --prefix functions run build && bash scripts/emulators_exec.sh --only firestore \
 *     --project demo-tas395 "node --test functions/test/hr_manual_attendance.emulator.test.js"
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore, Timestamp} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const ORG = "seed-fake-tas395-org";
const CO = "seed-fake-tas395-co";
const H = 3600 * 1000;

test("HR adds a manual session; others and bad input are refused", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas395"});
  const {hrAddManualAttendance} = require("../lib/hr_manual_attendance");
  const db = getFirestore();

  await db.doc(`organizations/${ORG}/branches/b1`).set({name: "Fake Alpha", organizationUID: ORG});
  await db.doc(`organizations/${ORG}/companies/${CO}/delegates/d1`).set({status: "active"});
  await db.doc(`organizations/${ORG}/companies/${CO}/delegates/d2`).set({status: "archived"});
  const users = {
    hr1: {role: "hr", companyUID: CO, organizationUID: ORG, fullName: "HR Fake"},
    adm1: {role: "admin", companyUID: CO, organizationUID: ORG, fullName: "Admin Fake"},
    acc1: {role: "accountant", companyUID: CO, organizationUID: ORG},
    bm1: {role: "branches_marketing", companyUID: CO, organizationUID: ORG},
    hr9: {role: "hr", companyUID: "seed-fake-other-co", organizationUID: ORG},
    hr0: {role: "hr", companyUID: CO}, // legacy doc without its organization (TAS-578: company is enough)
    sa1: {role: "super_admin"},
    d1: {role: "delegate", companyUID: CO, organizationUID: ORG, fullName: "مندوب تجريبي", phoneNumber: "01000000009"},
  };
  for (const [id, u] of Object.entries(users)) await db.doc(`users/${id}`).set(u);

  const ctx = (uid) => ({auth: {uid, token: {}}});
  // A Cairo day well in the past: 10 Nov 2026, 09:00-17:00 Cairo (07:00-15:00 UTC).
  const inMs = Date.UTC(2026, 10, 10, 7);
  const req = (extra = {}) => ({delegateId: "d1", organizationId: ORG, companyId: CO, branchId: "b1",
    day: "2026-11-10", checkInMinutes: 9 * 60, checkOutMinutes: 17 * 60, reason: "جهاز جديد بانتظار الموافقة",
    ...extra});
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
  assert.equal(await reasonOf(hrAddManualAttendance.run(req({day: "2099-01-01"}), ctx("hr1"))), "future");
  assert.equal(await reasonOf(hrAddManualAttendance.run(req({reason: ""}), ctx("hr1"))), "no_reason");
  assert.equal(await reasonOf(hrAddManualAttendance.run(req({delegateId: "d9"}), ctx("hr1"))), "not_member");
  assert.equal(await reasonOf(hrAddManualAttendance.run(req({delegateId: "d2"}), ctx("hr1"))), "not_member",
    "archived membership");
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
    .where("attendanceSessionId", "==", res.attendanceId).get();
  assert.equal(audit.size, 1);
  const a = audit.docs[0].data();
  assert.equal(a.type, "manual_entry");
  // The keys HRAttendanceAdjustmentsScreen reads (filter by delegateUID).
  assert.equal(a.delegateUID, "d1");
  assert.equal(a.delegateName, "مندوب تجريبي");
  assert.equal(a.delegatePhone, "01000000009");
  assert.equal(a.companyUID, CO);
  assert.equal(a.attendanceSessionId, res.attendanceId);
  assert.equal(a.sessionDate.toMillis(), Date.UTC(2026, 10, 9, 22));
  assert.equal(a.originalCheckInTime.toMillis(), inMs);
  assert.equal(a.newCheckOutTime.toMillis(), inMs + 8 * H);
  assert.equal(a.newDurationMinutes, 480);
  assert.equal(a.adjustedByUID, "hr1");
  assert.equal(a.adjustedByName, "HR Fake");
  assert.equal(a.reason, "جهاز جديد بانتظار الموافقة");

  // Same Cairo day again (late evening): refused.
  assert.equal(await reasonOf(hrAddManualAttendance.run(req({checkInMinutes: 20 * 60, checkOutMinutes: 21 * 60}),
    ctx("adm1"))), "day_has_session");
  // A real session left open the evening before 12 Nov: refused (open_session).
  await db.doc("attendance_logs/tas395-open").set({delegateId: "d1", type: "check_in", companyId: CO,
    timestamp: Timestamp.fromMillis(Date.UTC(2026, 10, 11, 19))});
  assert.equal(await reasonOf(hrAddManualAttendance.run(req({day: "2026-11-12"}), ctx("adm1"))), "open_session");
  // The next day by the company admin, and a later day by a super admin: accepted.
  assert.equal((await hrAddManualAttendance.run(req({day: "2026-11-13", checkOutMinutes: 15 * 60}),
    ctx("adm1"))).ok, true);
  assert.equal((await hrAddManualAttendance.run(req({day: "2026-11-14", branchId: ""}), ctx("sa1"))).ok, true);
  assert.equal((await db.collection("attendance_logs").where("delegateId", "==", "d1").get()).size, 7);

  const ts = (ms) => Timestamp.fromMillis(ms);
  // A legacy record keyed by userId only, in this company (payroll counts it): refused.
  await db.doc("attendance_logs/tas395-legacy").set({userId: "d1", type: "check_in", companyId: CO,
    timestamp: ts(Date.UTC(2026, 10, 16, 6)), checkOutTime: ts(Date.UTC(2026, 10, 16, 9))});
  assert.equal(await reasonOf(hrAddManualAttendance.run(req({day: "2026-11-16"}), ctx("hr1"))), "day_has_session");
  // The same id in another company does not block this company's day.
  await db.doc("attendance_logs/tas395-other-co").set({delegateId: "d1", type: "check_in",
    companyId: "seed-fake-other-co", timestamp: ts(Date.UTC(2026, 10, 17, 7)),
    checkOutTime: ts(Date.UTC(2026, 10, 17, 15))});
  assert.equal((await hrAddManualAttendance.run(req({day: "2026-11-17"}), ctx("hr1"))).ok, true);
  // A night shift 22:00 (18 Nov) - 06:00 (19 Nov) Cairo, old shape: the end is only on the check-out doc.
  await db.doc("attendance_logs/tas395-night").set({delegateId: "d1", type: "check_in", companyId: CO,
    timestamp: ts(Date.UTC(2026, 10, 18, 20)), checkOutDocId: "tas395-night_out"});
  await db.doc("attendance_logs/tas395-night_out").set({delegateId: "d1", type: "check_out", companyId: CO,
    timestamp: ts(Date.UTC(2026, 10, 19, 4)), relatedCheckInId: "tas395-night"});
  assert.equal(await reasonOf(hrAddManualAttendance.run(req({day: "2026-11-19", checkInMinutes: 60,
    checkOutMinutes: 180}), ctx("hr1"))), "overlap");
  // Two requests for the same day at once: one session only.
  const both = await Promise.all([
    reasonOf(hrAddManualAttendance.run(req({day: "2026-11-20"}), ctx("hr1"))),
    reasonOf(hrAddManualAttendance.run(req({day: "2026-11-20", checkInMinutes: 10 * 60}), ctx("adm1"))),
  ]);
  assert.deepEqual(both.sort(), ["accepted", "day_has_session"]);
  const day20 = await db.collection("attendance_logs").where("delegateId", "==", "d1")
    .where("isManualEntry", "==", true).get();
  assert.equal(day20.docs.filter((d) => d.id === `manual_${CO}_d1_2026-11-20`).length, 1);
  assert.equal((await db.collection("attendance_logs").where("delegateId", "==", "d1").get()).size, 14);
  const logs = await db.collection("attendance_adjustment_logs").where("delegateUID", "==", "d1").get();
  assert.equal(logs.size, 5);

  // TAS-578: a delegate linked to two chains (the HR's chain and the base
  // chain, TAS-254). The HR screen may hold the base-chain copy and send its
  // organization: the company HR is allowed, scoped by the membership check.
  const ORG2 = "seed-fake-tas578-base-chain";
  await db.doc(`organizations/${ORG2}/branches/b2`).set({name: "Fake Base Branch", organizationUID: ORG2});
  await db.doc(`organizations/${ORG}/companies/${CO}/delegates/d3`).set({status: "active"});
  await db.doc(`organizations/${ORG2}/companies/${CO}/delegates/d3`).set({status: "active"});
  await db.doc(`organizations/${ORG}/companies/${CO}/delegates/d4`).set({status: "active"}); // HR chain only
  await db.doc("users/d3").set({role: "delegate", companyUID: CO, organizationUID: ORG, fullName: "مندوب سلسلتين"});
  const req2 = (extra = {}) => req({delegateId: "d3", organizationId: ORG2, branchId: "b2",
    day: "2026-11-03", ...extra});
  // Another company is still refused, whatever chain is sent.
  assert.equal(await reasonOf(hrAddManualAttendance.run(req2(), ctx("hr9"))), "not_allowed");
  // The base chain does not hold d4: refused, nothing widened.
  assert.equal(await reasonOf(hrAddManualAttendance.run(req2({delegateId: "d4"}), ctx("hr1"))), "not_member");
  // A branch of the HR's chain sent with the base chain: refused.
  assert.equal(await reasonOf(hrAddManualAttendance.run(req2({branchId: "b1"}), ctx("hr1"))), "branch_not_found");
  // The base-chain copy, by the company HR: accepted, written under that chain.
  const r3 = await hrAddManualAttendance.run(req2(), ctx("hr1"));
  assert.equal(r3.ok, true);
  const c3 = (await db.doc(`attendance_logs/${r3.attendanceId}`).get()).data();
  assert.equal(c3.organizationId, ORG2);
  assert.equal(c3.companyId, CO);
  assert.equal(c3.branchName, "Fake Base Branch");
  assert.equal(r3.attendanceId, `manual_${CO}_d3_2026-11-03`);
  // The same day sent with the HR's own chain: one session per company and day.
  assert.equal(await reasonOf(hrAddManualAttendance.run(req2({organizationId: ORG, branchId: "b1"}),
    ctx("adm1"))), "day_has_session");
  // A users doc without its organization (company only) is enough too.
  assert.equal((await hrAddManualAttendance.run(req2({day: "2026-11-04"}), ctx("hr0"))).ok, true);
});
