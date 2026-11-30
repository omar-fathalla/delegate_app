/**
 * TAS-395: hrAddManualAttendance pure logic.
 *   npm --prefix functions run build && node --test functions/test/hr_manual_attendance_logic.test.js
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const {
  buildManualDocs,
  cairoDayStartMs,
  cairoLocalMs,
  cairoMidnightMs,
  cairoNextDayStartMs,
  delegateIds,
  isManualRefusal,
  manualConflict,
  mayAddManual,
  membershipActive,
  parseManual,
  toExistingRecord,
} = require("../lib/hr_manual_attendance_logic");
const {cairoDay} = require("../lib/attendance_callables_logic");

const NOW = Date.UTC(2026, 10, 28, 12); // 14:00 Cairo, 28 Nov
const H = 3600 * 1000;
const ok = (extra = {}) => ({delegateId: "d1", organizationId: "o1", companyId: "c1", branchId: "b1",
  day: "2026-11-27", checkInMinutes: 9 * 60, checkOutMinutes: 17 * 60, reason: "جهاز جديد بانتظار الموافقة",
  ...extra});
const reasonOf = (x) => (isManualRefusal(x) ? x.reason : "ok");

test("parse: Cairo day + minutes become Cairo instants", () => {
  const x = parseManual(ok({notes: "  اتأكدت  "}), NOW);
  assert.equal(reasonOf(x), "ok");
  assert.equal(x.notes, "اتأكدت");
  assert.equal(x.inMs, Date.UTC(2026, 10, 27, 7)); // 09:00 Cairo = 07:00 UTC (winter)
  assert.equal(x.outMs, Date.UTC(2026, 10, 27, 15));
  // Summer time (UTC+3).
  const s = parseManual(ok({day: "2026-07-15"}), NOW);
  assert.equal(s.inMs, Date.UTC(2026, 6, 15, 6));
});

test("parse: refusals", () => {
  assert.equal(reasonOf(parseManual(ok({delegateId: ""}), NOW)), "missing_delegate");
  assert.equal(reasonOf(parseManual(ok({day: "2026-02-30"}), NOW)), "missing_day");
  assert.equal(reasonOf(parseManual(ok({day: "27/11/2026"}), NOW)), "missing_day");
  assert.equal(reasonOf(parseManual(ok({checkOutMinutes: undefined}), NOW)), "missing_time");
  assert.equal(reasonOf(parseManual(ok({checkOutMinutes: 9 * 60}), NOW)), "out_before_in");
  assert.equal(reasonOf(parseManual(ok({checkOutMinutes: 25 * 60}), NOW)), "out_before_in", "no crossing midnight");
  assert.equal(reasonOf(parseManual(ok({day: "2026-11-28", checkOutMinutes: 15 * 60}), NOW)), "future");
  assert.equal(reasonOf(parseManual(ok({reason: "   "}), NOW)), "no_reason");
  assert.equal(reasonOf(parseManual(ok({reason: "x".repeat(201)}), NOW)), "reason_too_long");
});

test("who: HR / company admin / supervisor of the company, or a super admin", () => {
  const mine = {companyUID: "c1", organizationUID: "o1"};
  for (const role of ["hr", "company-admin", "supervisor"]) {
    assert.equal(mayAddManual(role, mine, "o1", "c1"), true, role);
    assert.equal(mayAddManual(role, {companyUID: "c9", organizationUID: "o1"}, "o1", "c1"), false, role);
    // TAS-578: the same company in another chain (a delegate's other copy) is
    // allowed; the membership check in the callable keeps the chain honest.
    assert.equal(mayAddManual(role, {companyUID: "c1", organizationUID: "o9"}, "o1", "c1"), true, role);
    assert.equal(mayAddManual(role, {companyUID: "c1"}, "o1", "c1"), true, role);
    assert.equal(mayAddManual(role, {}, "o1", "c1"), false, role);
    assert.equal(mayAddManual(role, {companyUID: "c1"}, "", "c1"), false, `${role}: no organization sent`);
    assert.equal(mayAddManual(role, {companyId: "c1", organizationId: "o1"}, "o1", "c1"), true, role);
  }
  assert.equal(mayAddManual("super-admin", {}, "o1", "c1"), true);
  for (const role of ["accountant", "branches_marketing", "organization-admin", "technical_support", "", "marketing"]) {
    assert.equal(mayAddManual(role, mine, "o1", "c1"), false, role);
  }
});

test("Cairo midnight, winter and summer", () => {
  assert.equal(cairoMidnightMs("2026-11-28"), Date.UTC(2026, 10, 27, 22));
  assert.equal(cairoMidnightMs("2026-07-15"), Date.UTC(2026, 6, 14, 21));
  assert.equal(cairoDayStartMs(Date.UTC(2026, 10, 28, 10)), Date.UTC(2026, 10, 27, 22));
  assert.equal(cairoDay(cairoMidnightMs("2026-11-28")), "2026-11-28");
  assert.equal(cairoDay(cairoMidnightMs("2026-11-28") - 1), "2026-11-27");
});

test("Cairo summer-time switches: skipped and repeated hours", () => {
  // 24 Apr 2026: 00:00 jumps to 01:00 (UTC+2 -> UTC+3).
  assert.equal(cairoMidnightMs("2026-04-24"), Date.UTC(2026, 3, 23, 22));
  assert.equal(cairoLocalMs("2026-04-24", 30).gap, true);
  assert.equal(cairoLocalMs("2026-04-24", 60).ms, Date.UTC(2026, 3, 23, 22));
  assert.equal(reasonOf(parseManual(ok({day: "2026-04-24", checkInMinutes: 30}), NOW)), "time_not_exist");
  const spring = parseManual(ok({day: "2026-04-24", checkInMinutes: 60, checkOutMinutes: 9 * 60}), NOW);
  assert.equal(spring.outMs - spring.inMs, 8 * H);
  // 29 Oct 2026: 24:00 goes back to 23:00 (UTC+3 -> UTC+2), 23:00-24:00 twice.
  assert.equal(cairoLocalMs("2026-10-29", 23 * 60 + 30).ms, Date.UTC(2026, 9, 29, 20, 30), "first occurrence");
  assert.equal(cairoNextDayStartMs("2026-10-29"), Date.UTC(2026, 9, 29, 22));
  const fall = parseManual(ok({day: "2026-10-29", checkInMinutes: 22 * 60, checkOutMinutes: 1440}), NOW);
  assert.equal(fall.outMs - fall.inMs, 3 * H, "22:00 to midnight is 3 h that night");
  assert.equal(cairoDay(fall.outMs), "2026-10-30");
});

test("membership and ids", () => {
  assert.equal(membershipActive(null), false);
  assert.equal(membershipActive({}), true);
  assert.equal(membershipActive({status: "active"}), true);
  for (const st of ["removed", "Archived", "deleted"]) assert.equal(membershipActive({status: st}), false, st);
  assert.deepEqual(delegateIds("u1", {uid: "u1", userId: "legacy", delegateId: "dlg_1"}), ["u1", "legacy", "dlg_1"]);
  assert.deepEqual(delegateIds("u1", null), ["u1"]);
});

test("conflicts: whole session spans, linked check-outs, auto check-out", () => {
  const inMs = Date.UTC(2026, 10, 27, 23); // 01:00 Cairo 28 Nov
  const outMs = inMs + 2 * H; // 03:00
  const shiftIn = Date.UTC(2026, 10, 27, 20); // 22:00 Cairo 27 Nov
  const shiftOut = Date.UTC(2026, 10, 28, 4); // 06:00 Cairo 28 Nov
  // Night shift with checkOutTime on the check-in.
  assert.equal(manualConflict([{type: "check_in", atMs: shiftIn, endMs: shiftOut, closed: true}], inMs, outMs),
    "overlap");
  // Older record: no checkOutTime, the end comes from the linked check-out doc.
  const legacy = [
    {id: "ci", type: "check_in", atMs: shiftIn, checkOutDocId: "co", closed: true},
    {id: "co", type: "check_out", atMs: shiftOut, relatedCheckInId: "ci"},
  ];
  assert.equal(manualConflict(legacy, inMs, outMs), "overlap");
  assert.equal(manualConflict([legacy[0], {...legacy[1], id: "x"}], inMs, outMs), "overlap", "by relatedCheckInId");
  // Auto check-out with no time: closed, not "open".
  assert.equal(manualConflict([{type: "check_in", atMs: inMs - 12 * H, closed: true}], inMs + 10 * H,
    outMs + 10 * H), null);
  // toExistingRecord reads the stored fields.
  const r = toExistingRecord("ci", {type: "check_in", timestamp: 5, checkOutTime: 9, isAutoCheckOut: false},
    (v) => (typeof v === "number" ? v : null));
  assert.deepEqual([r.atMs, r.endMs, r.closed], [5, 9, true]);
  assert.equal(toExistingRecord("a", {type: "check_in", timestamp: 5, isAutoCheckOut: true}, () => 1).closed, true);
  assert.equal(toExistingRecord("a", {type: "check_in", timestamp: 5}, () => null).closed, false);
});

test("conflicts: same-day check-in, overlap, open session from the day before", () => {
  const inMs = Date.UTC(2026, 10, 27, 7); // 09:00 Cairo 27 Nov
  const outMs = inMs + 8 * H;
  assert.equal(manualConflict([], inMs, outMs), null);
  assert.equal(manualConflict([{type: "check_in", atMs: Date.UTC(2026, 10, 27, 18)}], inMs, outMs), "day_has_session");
  // 23:30 UTC 26 Nov = 01:30 Cairo 27 Nov: same Cairo day.
  assert.equal(manualConflict([{atMs: Date.UTC(2026, 10, 26, 23, 30)}], inMs, outMs), "day_has_session");
  // A check-out of the day before that ends inside the manual session.
  assert.equal(manualConflict([{type: "check_out", atMs: inMs + H}], inMs, outMs), "overlap");
  // An open check-in from yesterday evening.
  assert.equal(manualConflict([{type: "check_in", atMs: inMs - 12 * H}], inMs, outMs), "open_session");
  // Closed sessions the day before, or a check-out outside the window: fine.
  assert.equal(manualConflict([{type: "check_in", atMs: inMs - 14 * H, closed: true},
    {type: "check_out", atMs: inMs - 6 * H}], inMs, outMs), null);
  assert.equal(manualConflict([{type: "check_in", atMs: null}], inMs, outMs), null);
});

test("docs: normal session shape, server marks, audit in the adjustments-screen shape", () => {
  const x = parseManual(ok({notes: "ملاحظة"}), NOW);
  const d = buildManualDocs(x, {checkInId: "a", checkOutId: "a_out", auditId: "z"},
    {uid: "hr1", name: "HR", role: "hr"}, {name: "مندوب", phone: "0100", photoUrl: "", role: "delegate"},
    (ms) => ({ms}), "NOW");
  assert.equal(d.checkIn.type, "check_in");
  assert.equal(d.checkIn.delegateId, "d1");
  assert.equal(d.checkIn.userId, "d1");
  assert.equal(d.checkIn.companyId, "c1");
  assert.equal(d.checkIn.organizationId, "o1");
  assert.equal(d.checkIn.isManualEntry, true);
  assert.equal(d.checkIn.isManuallyAdjusted, undefined);
  assert.equal(d.checkIn.adjustmentReason, "جهاز جديد بانتظار الموافقة");
  assert.equal(d.checkIn.lastAdjustedBy, "HR");
  assert.equal(d.checkIn.createdBy, "hr1");
  assert.deepEqual(d.checkIn.checkOutTime, {ms: x.outMs});
  assert.equal(d.checkIn.checkOutDocId, "a_out");
  assert.equal(d.checkOut.type, "check_out");
  assert.equal(d.checkOut.relatedCheckInId, "a");
  // HRAttendanceAdjustmentsScreen keys.
  const a = d.audit;
  assert.equal(a.type, "manual_entry");
  assert.equal(a.companyUID, "c1");
  assert.equal(a.delegateUID, "d1");
  assert.equal(a.delegateName, "مندوب");
  assert.equal(a.delegatePhone, "0100");
  assert.equal(a.attendanceSessionId, "a");
  assert.deepEqual(a.sessionDate, {ms: cairoMidnightMs("2026-11-27")});
  assert.deepEqual(a.originalCheckInTime, {ms: x.inMs});
  assert.deepEqual(a.newCheckOutTime, {ms: x.outMs});
  assert.equal(a.isNewCheckOutCreated, true);
  assert.equal(a.originalDurationMinutes, 0);
  assert.equal(a.newDurationMinutes, 8 * 60);
  assert.equal(a.adjustedByUID, "hr1");
  assert.equal(a.adjustedByName, "HR");
  assert.equal(a.adjustedByRole, "hr");
  assert.equal(a.notes, "ملاحظة");
});
