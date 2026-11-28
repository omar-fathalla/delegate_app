/**
 * TAS-395: hrAddManualAttendance pure logic.
 *   npm --prefix functions run build && node --test functions/test/hr_manual_attendance_logic.test.js
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const {
  buildManualDocs,
  cairoDayStartMs,
  hasCheckInSameDay,
  isManualRefusal,
  mayAddManual,
  parseManual,
} = require("../lib/hr_manual_attendance_logic");
const {cairoDay} = require("../lib/attendance_callables_logic");

const NOW = Date.UTC(2026, 10, 28, 12); // 14:00 Cairo
const H = 3600 * 1000;
const ok = (extra = {}) => ({delegateId: "d1", organizationId: "o1", companyId: "c1", branchId: "b1",
  checkInMs: NOW - 26 * H, checkOutMs: NOW - 18 * H, reason: "جهاز جديد بانتظار الموافقة", ...extra});
const reasonOf = (x) => (isManualRefusal(x) ? x.reason : "ok");

test("parse: a past full session with a reason passes", () => {
  const x = parseManual(ok({notes: "  اتأكدت من المشرف  "}), NOW);
  assert.equal(reasonOf(x), "ok");
  assert.equal(x.notes, "اتأكدت من المشرف");
});

test("parse: refusals", () => {
  assert.equal(reasonOf(parseManual(ok({delegateId: ""}), NOW)), "missing_delegate");
  assert.equal(reasonOf(parseManual(ok({checkOutMs: undefined}), NOW)), "missing_time");
  assert.equal(reasonOf(parseManual(ok({checkOutMs: NOW - 26 * H}), NOW)), "out_before_in");
  assert.equal(reasonOf(parseManual(ok({checkInMs: NOW - 30 * H, checkOutMs: NOW - 5 * H}), NOW)), "too_long");
  assert.equal(reasonOf(parseManual(ok({checkInMs: NOW - H, checkOutMs: NOW + H}), NOW)), "future");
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

test("Cairo day start, winter and summer", () => {
  const winter = Date.UTC(2026, 10, 28, 10);
  assert.equal(cairoDayStartMs(winter), Date.UTC(2026, 10, 27, 22));
  const summer = Date.UTC(2026, 6, 15, 10);
  assert.equal(cairoDayStartMs(summer), Date.UTC(2026, 6, 14, 21));
  assert.equal(cairoDay(cairoDayStartMs(winter)), "2026-11-28");
  assert.equal(cairoDay(cairoDayStartMs(winter) - 1), "2026-11-27");
});

test("same-day check-in blocks; a check-out or another day does not", () => {
  const inMs = Date.UTC(2026, 10, 27, 7); // 09:00 Cairo 27 Nov
  assert.equal(hasCheckInSameDay([{type: "check_in", atMs: Date.UTC(2026, 10, 27, 20)}], inMs), true);
  assert.equal(hasCheckInSameDay([{type: "check_out", atMs: Date.UTC(2026, 10, 27, 8)}], inMs), false);
  // 23:30 UTC 26 Nov = 01:30 Cairo 27 Nov: same Cairo day.
  assert.equal(hasCheckInSameDay([{atMs: Date.UTC(2026, 10, 26, 23, 30)}], inMs), true);
  assert.equal(hasCheckInSameDay([{type: "check_in", atMs: Date.UTC(2026, 10, 26, 20)}], inMs), false);
  assert.equal(hasCheckInSameDay([{type: "check_in", atMs: null}], inMs), false);
});

test("docs: same shape as a normal session, server marks, audit", () => {
  const x = parseManual(ok(), NOW);
  const d = buildManualDocs(x, {checkInId: "a", checkOutId: "a_out", auditId: "z"}, {uid: "hr1", name: "HR"},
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
  assert.deepEqual(d.checkOut.timestamp, {ms: x.outMs});
  assert.equal(d.audit.type, "manual_entry");
  assert.equal(d.audit.companyUID, "c1");
  assert.equal(d.audit.adjustedByUid, "hr1");
  assert.equal(d.audit.newDurationMinutes, 8 * 60);
});
