/**
 * TAS-395: hrAddManualAttendance pure logic.
 *   npm --prefix functions run build && node --test functions/test/hr_manual_attendance_logic.test.js
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const {
  buildManualDocs,
  cairoDayStartMs,
  cairoMidnightMs,
  isManualRefusal,
  manualConflict,
  mayAddManual,
  parseManual,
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
    assert.equal(mayAddManual(role, {companyUID: "c1", organizationUID: "o9"}, "o1", "c1"), false, role);
    assert.equal(mayAddManual(role, {}, "o1", "c1"), false, role);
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
  assert.equal(manualConflict([{type: "check_in", atMs: inMs - 12 * H, open: true}], inMs, outMs), "open_session");
  // Closed sessions the day before, or a check-out outside the window: fine.
  assert.equal(manualConflict([{type: "check_in", atMs: inMs - 14 * H, open: false},
    {type: "check_out", atMs: inMs - 6 * H}], inMs, outMs), null);
  assert.equal(manualConflict([{type: "check_in", atMs: null, open: true}], inMs, outMs), null);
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
