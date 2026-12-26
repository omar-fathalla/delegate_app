/**
 * TAS-1104: attendance correction request, pure logic.
 *   npm --prefix functions run build && node --test functions/test/attendance_regularization_logic.test.js
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/attendance_regularization_logic");
const {manualConflict, toExistingRecord} = require("../lib/hr_manual_attendance_logic");

const H = 3600 * 1000;
const NOW = Date.UTC(2026, 11, 21, 10); // 12:00 Cairo, 21 Dec 2026
const req = (extra = {}) => ({organizationId: "o1", companyId: "c1", day: "2026-12-20",
  checkInMinutes: 9 * 60, checkOutMinutes: 17 * 60, reason: "نسيت الانصراف", ...extra});
const reasonOf = (x) => (L.isRefusal(x) ? x.reason : "ok");

test("parse: Cairo and Dubai wall times, delegate id from the caller only", () => {
  const cairo = L.parseRegularization(req({delegateId: "someone-else"}), "d1", NOW);
  assert.equal(reasonOf(cairo), "ok");
  assert.equal(cairo.inMs, Date.UTC(2026, 11, 20, 7)); // 09:00 Cairo = 07:00 UTC
  assert.equal(cairo.outMs, Date.UTC(2026, 11, 20, 15));
  const dubai = L.parseRegularization(req(), "d1", NOW, "Asia/Dubai");
  assert.equal(dubai.inMs, Date.UTC(2026, 11, 20, 5)); // 09:00 Dubai = 05:00 UTC
  assert.equal(cairo.sessionId, "");
});

test("parse: refusals (future, order, reason, 7 days, bad session id)", () => {
  assert.equal(reasonOf(L.parseRegularization(req({day: "2026-12-21", checkOutMinutes: 18 * 60}), "d1", NOW)),
    "future");
  assert.equal(reasonOf(L.parseRegularization(req({checkOutMinutes: 8 * 60}), "d1", NOW)), "out_before_in");
  const noReason = L.parseRegularization(req({reason: "  "}), "d1", NOW);
  assert.equal(reasonOf(noReason), "no_reason");
  assert.match(noReason.message, /سبب طلب التعديل/);
  assert.equal(reasonOf(L.parseRegularization(req({reason: "x".repeat(201)}), "d1", NOW)), "reason_too_long");
  assert.equal(reasonOf(L.parseRegularization(req({day: "2026-12-14"}), "d1", NOW)), "ok", "7 days back");
  assert.equal(reasonOf(L.parseRegularization(req({day: "2026-12-13"}), "d1", NOW)), "too_old");
  assert.equal(reasonOf(L.parseRegularization(req({attendanceSessionId: "a/b"}), "d1", NOW)), "bad_session");
  assert.equal(reasonOf(L.parseRegularization(req({companyId: ""}), "d1", NOW)), "missing_delegate");
});

test("attachment: only the caller's own folder in that company", () => {
  const ok = "organizations/o1/companies/c1/leave_attachments/d1/reg_1.jpg";
  assert.equal(L.attachmentOk("", "o1", "c1", ["d1"]), true);
  assert.equal(L.attachmentOk(ok, "o1", "c1", ["d1"]), true);
  assert.equal(L.attachmentOk(ok, "o1", "c1", ["uid9", "d1"]), true, "claim id");
  assert.equal(L.attachmentOk(ok, "o1", "c2", ["d1"]), false, "other company");
  assert.equal(L.attachmentOk(ok, "o1", "c1", ["d2"]), false, "other delegate");
  for (const bad of [
    "organizations/o1/companies/c1/leave_attachments/d1/../d2/x.jpg",
    "organizations/o1/companies/c1/leave_attachments/d1//x.jpg",
    "/organizations/o1/companies/c1/leave_attachments/d1/x.jpg",
    "organizations/o1/companies/c1/leave_attachments/d1/%2e%2e/x.jpg",
    "organizations/o1/companies/c1/leave_attachments/d1\\x.jpg",
    "organizations/o1/companies/c1/leave_attachments/d1/",
    "organizations/o1/companies/c1/leave_attachments/d1/" + "x".repeat(300),
  ]) assert.equal(L.attachmentOk(bad, "o1", "c1", ["d1"]), false, bad);
});

const ts = (ms) => ({ms});
const toMs = (v) => (v && typeof v.ms === "number" ? v.ms : null);
const rec = (id, data) => L.toSessionRecord(id, data, toMs);
const IN = Date.UTC(2026, 11, 20, 7);

test("findSession: check-out found by checkOutDocId or by relatedCheckInId (old data)", () => {
  const ci = {type: "check_in", timestamp: ts(IN), delegateId: "d1", companyId: "c1"};
  const viaRelated = L.findSession([rec("s1", ci), rec("o1", {type: "check_out", timestamp: ts(IN + 8 * H),
    relatedCheckInId: "s1"})], "s1", ["d1"], "c1", "2026-12-20", "Africa/Cairo");
  assert.equal(viaRelated.checkOut.id, "o1");
  const viaDocId = L.findSession([rec("s1", {...ci, checkOutDocId: "o2"}), rec("o2", {type: "check_out",
    timestamp: ts(IN + 8 * H)})], "s1", ["d1"], "c1", "2026-12-20", "Africa/Cairo");
  assert.equal(viaDocId.checkOut.id, "o2");
  const none = L.findSession([rec("s1", {...ci, missingCheckOut: true})], "s1", ["d1"], "c1", "2026-12-20",
    "Africa/Cairo");
  assert.equal(none.checkOut, null);
  assert.equal(none.checkIn.missingCheckOut, true);
});

test("findSession: refusals (gone, not own, other company, other day)", () => {
  const ci = {type: "check_in", timestamp: ts(IN), delegateId: "d1", companyId: "c1"};
  const r = (records, ids = ["d1"], day = "2026-12-20") =>
    reasonOf(L.findSession(records, "s1", ids, "c1", day, "Africa/Cairo"));
  assert.equal(r([]), "session_gone");
  assert.equal(r([rec("s1", {...ci, type: "check_out"})]), "session_gone");
  assert.equal(r([rec("s1", ci)], ["d2"]), "not_own_session");
  assert.equal(r([rec("s1", {...ci, userId: "d1", delegateId: "legacy"})], ["d1"]), "ok", "legacy userId");
  assert.equal(r([rec("s1", {...ci, companyId: "c2"})]), "not_own_session");
  assert.equal(r([rec("s1", ci)], ["d1"], "2026-12-19"), "session_day");
});

test("withoutSession + manualConflict(sameDayOk): the session never clashes with itself", () => {
  const raw = [
    ["s1", {type: "check_in", timestamp: ts(IN), delegateId: "d1", companyId: "c1"}],
    ["o1", {type: "check_out", timestamp: ts(IN + 2 * H), relatedCheckInId: "s1"}],
    ["s2", {type: "check_in", timestamp: ts(IN + 10 * H), checkOutTime: ts(IN + 12 * H)}], // 19:00-21:00
  ];
  const rest = L.withoutSession(raw.map(([id, d]) => rec(id, d)), "s1", "");
  assert.deepEqual(rest.map((r) => r.id), ["s2"]);
  const existing = raw.filter(([id]) => id === "s2").map(([id, d]) => toExistingRecord(id, d, toMs));
  // 09:00-17:00 next to 19:00-21:00 on the same day: fine for a correction.
  assert.equal(manualConflict(existing, IN, IN + 8 * H, "Africa/Cairo", true), null);
  assert.equal(manualConflict(existing, IN, IN + 8 * H, "Africa/Cairo"), "day_has_session", "default unchanged");
  assert.equal(manualConflict(existing, IN, IN + 11 * H, "Africa/Cairo", true), "overlap");
});

test("buildSessionEdit: missing check-out creates one; existing one is updated", () => {
  const r = {reason: "نسيت", organizationUID: "o1", delegateUID: "d1", delegateName: "مندوب", day: "2026-12-20",
    zone: "Africa/Cairo"};
  const ci = rec("s1", {type: "check_in", timestamp: ts(IN), delegateId: "d1", companyId: "c1", branchId: "b1",
    branchName: "فرع", missingCheckOut: true});
  const by = {uid: "hr1", name: "HR", role: "hr"};
  const DEL = "DEL";
  const created = L.buildSessionEdit(r, ci, null, {checkOutId: "new", auditId: "a1", requestId: "q1"}, by, ts,
    "NOW", DEL, IN, IN + 8 * H);
  assert.equal(created.checkOut.create, true);
  assert.equal(created.checkOut.data.type, "check_out");
  assert.equal(created.checkOut.data.relatedCheckInId, "s1");
  assert.equal(created.checkIn.checkOutDocId, "new");
  assert.equal(created.checkIn.missingCheckOut, DEL);
  assert.equal(created.checkIn.missingCheckOutResolvedBy, "HR");
  assert.equal(created.audit.type, "regularization");
  assert.equal(created.audit.isNewCheckOutCreated, true);
  assert.equal(created.audit.originalCheckOutTime, null);
  assert.equal(created.audit.newDurationMinutes, 480);
  assert.equal(created.audit.wasCheckInModified, false);

  const out = rec("o1", {type: "check_out", timestamp: ts(IN + 2 * H), relatedCheckInId: "s1"});
  const updated = L.buildSessionEdit(r, {...ci, missingCheckOut: false}, out,
    {checkOutId: "o1", auditId: "a1", requestId: "q1"}, by, ts, "NOW", DEL, IN - H, IN + 8 * H);
  assert.equal(updated.checkOut.create, false);
  assert.equal(updated.checkOut.data.type, undefined, "an update keeps the doc's own fields");
  assert.equal(updated.audit.originalDurationMinutes, 120);
  assert.equal(updated.audit.wasCheckInModified, true);
  assert.equal(updated.checkIn.missingCheckOutResolvedBy, undefined);
});

test("parseReview", () => {
  assert.equal(reasonOf(L.parseReview({requestId: "q1", decision: "approve"})), "ok");
  assert.equal(reasonOf(L.parseReview({requestId: "q1", decision: "reject"})), "no_note");
  assert.equal(reasonOf(L.parseReview({requestId: "q1", decision: "reject", note: "لا"})), "ok");
  assert.equal(reasonOf(L.parseReview({requestId: "a/b", decision: "approve"})), "missing_request");
  assert.equal(reasonOf(L.parseReview({requestId: "q1", decision: "maybe"})), "bad_decision");
});

test("notifications: supervisors broadcast + each HR, both id spellings, fixed ids", () => {
  const r = {companyUID: "c1", organizationUID: "o1", delegateUID: "d1", delegateName: "مندوب", day: "2026-12-20"};
  const n = L.submitNotifications("q1", r, ["hr2", "hr1", "hr1", ""]);
  assert.deepEqual(n.map((x) => x.id), ["regularization_q1", "regularization_q1_hr1", "regularization_q1_hr2"]);
  assert.equal(n[0].doc.delegateUid, "supervisor_c1");
  for (const x of n) {
    assert.equal(x.doc.companyUID, "c1");
    assert.equal(x.doc.companyId, "c1");
    assert.equal(x.doc.organizationUID, "o1");
    assert.equal(x.doc.organizationId, "o1");
  }
  assert.deepEqual(L.submitNotifications("q1", {}, ["hr1"]), []);
  const rej = L.decisionNotification("q1", r, "rejected", "وصلت متأخر", "HR");
  assert.equal(rej.id, "regularization_q1_rejected");
  assert.equal(rej.doc.delegateUid, "d1");
  assert.match(rej.doc.body, /وصلت متأخر/);
  assert.equal(rej.doc.companyId, "c1");
  assert.equal(L.decisionNotification("q1", r, "approved", "", "HR").doc.type, "regularization_approved");
});

test("lockId and buildRequest", () => {
  assert.equal(L.lockId("c1", "d1", "2026-12-20"), "c1_d1_2026-12-20");
  const x = L.parseRegularization(req({attendanceSessionId: "s1"}), "d1", NOW);
  const doc = L.buildRequest(x, {id: "d1", name: "م", phone: "0"}, {inMs: IN, outMs: null, branchName: "ف"}, ts,
    "NOW");
  assert.equal(doc.status, "pending");
  assert.equal(doc.delegateUID, "d1");
  assert.equal(doc.attendanceSessionId, "s1");
  assert.equal(doc.originalCheckOut, null);
  assert.equal(doc.requestedCheckOut.ms, IN + 8 * H);
  assert.equal(doc.adjustmentLogId, null);
});
