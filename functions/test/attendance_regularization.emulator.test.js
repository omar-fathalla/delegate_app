/**
 * Emulator test (TAS-1104): attendance correction requests against a real Firestore.
 *
 *   npm --prefix functions run build && bash scripts/emulators_exec.sh --only firestore \
 *     --project demo-tas1104 "node --test functions/test/attendance_regularization.emulator.test.js"
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore, Timestamp} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const ORG = "seed-fake-tas1104-org";
const CO = "seed-fake-tas1104-co";
const H = 3600 * 1000;

// Cairo days relative to now, so the 7-day window always holds.
function cairoDay(offsetDays) {
  const ms = Date.now() - offsetDays * 24 * H;
  return new Intl.DateTimeFormat("en-CA", {timeZone: "Africa/Cairo"}).format(new Date(ms));
}
function cairoAt(day, minutes) {
  const [y, m, d] = day.split("-").map(Number);
  return Date.UTC(y, m - 1, d) + minutes * 60000 - 2 * H; // Cairo is UTC+2 in December
}

test("submit, duplicate, cancel, approve (missing check-out and full day), reject", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas1104"});
  const {submitAttendanceRegularization: submit, reviewAttendanceRegularization: review,
    cancelAttendanceRegularization: cancel} = require("../lib/attendance_regularization");
  const db = getFirestore();

  await db.doc(`organizations/${ORG}/companies/${CO}/delegates/d1`).set({status: "active", fullName: "مندوب تجريبي"});
  await db.doc(`organizations/${ORG}/companies/${CO}/delegates/d2`).set({status: "archived"});
  const users = {
    hr1: {role: "hr", companyUID: CO, organizationUID: ORG, fullName: "HR Fake"},
    sup1: {role: "supervisor", companyUID: CO, organizationUID: ORG},
    acc1: {role: "accountant", companyUID: CO, organizationUID: ORG},
    hr9: {role: "hr", companyUID: "seed-fake-other-co", organizationUID: ORG},
    d1: {role: "delegate", companyUID: CO, organizationUID: ORG, fullName: "مندوب تجريبي"},
  };
  for (const [id, u] of Object.entries(users)) await db.doc(`users/${id}`).set(u);

  const delegate = (id) => ({auth: {uid: id, token: {role: "delegate", delegateId: id}}});
  const staff = (uid) => ({auth: {uid, token: {}}});
  const reasonOf = async (p) => {
    try {
      await p;
    } catch (e) {
      return (e.details && e.details.reason) || e.code;
    }
    return "accepted";
  };

  // Day A: a session with a forgotten check-out (no check-out doc).
  const dayA = cairoDay(2);
  await db.doc("attendance_logs/sA").set({type: "check_in", delegateId: "d1", userId: "d1", companyId: CO,
    organizationId: ORG, timestamp: Timestamp.fromMillis(cairoAt(dayA, 9 * 60)), missingCheckOut: true,
    branchName: "فرع وهمي"});
  // Day C: a closed session whose check-out is linked only by relatedCheckInId (old data).
  const dayC = cairoDay(4);
  await db.doc("attendance_logs/sC").set({type: "check_in", delegateId: "d1", userId: "d1", companyId: CO,
    organizationId: ORG, timestamp: Timestamp.fromMillis(cairoAt(dayC, 11 * 60))});
  await db.doc("attendance_logs/oC").set({type: "check_out", delegateId: "d1", userId: "d1", companyId: CO,
    organizationId: ORG, timestamp: Timestamp.fromMillis(cairoAt(dayC, 16 * 60)), relatedCheckInId: "sC"});

  const body = (extra = {}) => ({organizationId: ORG, companyId: CO, day: dayA, attendanceSessionId: "sA",
    checkInMinutes: 9 * 60, checkOutMinutes: 17 * 60, reason: "نسيت الانصراف", ...extra});

  assert.equal(await reasonOf(submit.run(body(), {})), "unauthenticated");
  assert.equal(await reasonOf(submit.run(body(), delegate("d2"))), "not_member");
  assert.equal(await reasonOf(submit.run(body({attendanceSessionId: "sC"}), delegate("d1"))), "session_day");
  assert.equal(await reasonOf(submit.run(body({attachmentPath: `organizations/${ORG}/companies/${CO}/leave_attachments/d9/x.jpg`}),
    delegate("d1"))), "bad_attachment");
  assert.equal(await reasonOf(submit.run(body({day: cairoDay(9)}), delegate("d1"))), "too_old");
  assert.equal(await reasonOf(submit.run(body({attendanceSessionId: ""}), delegate("d1"))), "day_has_session");

  // 1. Missing check-out: submit, duplicate refused, cancel, submit again, approve.
  const first = await submit.run(body({attachmentPath:
    `organizations/${ORG}/companies/${CO}/leave_attachments/d1/reg_1.jpg`}), delegate("d1"));
  assert.equal((await db.doc(`attendance_regularization_requests/${first.requestId}`).get()).data().status, "pending");
  assert.equal(await reasonOf(submit.run(body(), delegate("d1"))), "duplicate_pending");
  const n = await db.collection("notifications").where("regularizationRequestId", "==", first.requestId).get();
  assert.deepEqual(n.docs.map((d) => d.data().delegateUid).sort(), ["hr1", `supervisor_${CO}`]);
  assert.equal(await reasonOf(cancel.run({requestId: first.requestId}, delegate("d2"))), "not_owner");
  await cancel.run({requestId: first.requestId}, delegate("d1"));
  assert.equal((await db.doc(`attendance_regularization_requests/${first.requestId}`).get()).data().status, "cancelled");
  assert.equal(await reasonOf(cancel.run({requestId: first.requestId}, delegate("d1"))), "already_reviewed");

  const a = await submit.run(body(), delegate("d1"));
  for (const uid of ["acc1", "hr9", "d1"]) {
    assert.equal(await reasonOf(review.run({requestId: a.requestId, decision: "approve"}, staff(uid))), "not_allowed", uid);
  }
  const ok = await review.run({requestId: a.requestId, decision: "approve"}, staff("hr1"));
  assert.equal(ok.status, "approved");
  assert.equal(await reasonOf(review.run({requestId: a.requestId, decision: "approve"}, staff("hr1"))),
    "already_reviewed", "idempotent");
  const sA = (await db.doc("attendance_logs/sA").get()).data();
  assert.equal(sA.missingCheckOut, undefined);
  assert.equal(sA.checkOutTime.toMillis(), cairoAt(dayA, 17 * 60));
  const outA = (await db.doc(`attendance_logs/${sA.checkOutDocId}`).get()).data();
  assert.equal(outA.type, "check_out");
  assert.equal(outA.relatedCheckInId, "sA");
  const logA = (await db.doc(`attendance_adjustment_logs/${ok.adjustmentLogId}`).get()).data();
  assert.equal(logA.type, "regularization");
  assert.equal(logA.isNewCheckOutCreated, true);
  assert.equal((await db.doc(`notifications/regularization_${a.requestId}_approved`).get()).data().delegateUid, "d1");

  // 2. Old session with relatedCheckInId only: the check-out is updated, not duplicated.
  const c = await submit.run(body({day: dayC, attendanceSessionId: "sC", checkInMinutes: 9 * 60,
    checkOutMinutes: 16 * 60}), delegate("d1"));
  await review.run({requestId: c.requestId, decision: "approve"}, staff("sup1"));
  const outs = await db.collection("attendance_logs").where("relatedCheckInId", "==", "sC").get();
  assert.equal(outs.size, 1, "no second check-out");
  assert.equal((await db.doc("attendance_logs/sC").get()).data().timestamp.toMillis(), cairoAt(dayC, 9 * 60));
  assert.equal((await db.doc("attendance_logs/sC").get()).data().checkOutDocId, "oC");

  // 3. Full day with no record: approval writes a manual session once.
  const dayB = cairoDay(3);
  const b = await submit.run(body({day: dayB, attendanceSessionId: ""}), delegate("d1"));
  await review.run({requestId: b.requestId, decision: "approve"}, staff("hr1"));
  const sB = (await db.doc(`attendance_logs/manual_${CO}_d1_${dayB}`).get()).data();
  assert.equal(sB.source, "regularization");
  assert.equal(sB.timestamp.toMillis(), cairoAt(dayB, 9 * 60));

  // 4. Reject: a note is required, attendance stays the same, the delegate hears why.
  const dayD = cairoDay(5);
  const d = await submit.run(body({day: dayD, attendanceSessionId: ""}), delegate("d1"));
  assert.equal(await reasonOf(review.run({requestId: d.requestId, decision: "reject"}, staff("hr1"))), "no_note");
  await review.run({requestId: d.requestId, decision: "reject", note: "الفرع ما أكّدش"}, staff("hr1"));
  assert.equal((await db.doc(`attendance_logs/manual_${CO}_d1_${dayD}`).get()).exists, false);
  const rej = (await db.doc(`notifications/regularization_${d.requestId}_rejected`).get()).data();
  assert.match(rej.body, /الفرع ما أكّدش/);
  const reqD = (await db.doc(`attendance_regularization_requests/${d.requestId}`).get()).data();
  assert.equal(reqD.status, "rejected");
  assert.equal(reqD.reviewNote, "الفرع ما أكّدش");
  // The lock is gone after a decision: a new request for that day is accepted.
  const again = await submit.run(body({day: dayD, attendanceSessionId: ""}), delegate("d1"));
  assert.ok(again.requestId);
});
