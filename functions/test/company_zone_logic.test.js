/**
 * TAS-786: company time zone for hrAddManualAttendance.
 *   npm --prefix functions run build && node --test functions/test/company_zone_logic.test.js
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const {zoneFor, zoneDay, zoneLocalMs, zoneMidnightMs} = require("../lib/company_zone_logic");
const {cairoLocalMs, isManualRefusal, manualConflict, parseManual, buildManualDocs} =
  require("../lib/hr_manual_attendance_logic");

const H = 3600 * 1000;

test("zoneFor: explicit supported zone, AED -> Dubai, else Cairo (same as CompanyClock.zoneFor)", () => {
  assert.equal(zoneFor({timeZone: "Asia/Dubai"}), "Asia/Dubai");
  assert.equal(zoneFor({timeZone: "Africa/Cairo", currency: "AED"}), "Africa/Cairo");
  assert.equal(zoneFor({currency: "aed"}), "Asia/Dubai");
  assert.equal(zoneFor({timeZone: "Europe/London", currency: "EGP"}), "Africa/Cairo");
  assert.equal(zoneFor(undefined), "Africa/Cairo");
  assert.equal(zoneFor({}), "Africa/Cairo");
});

test("zoneLocalMs: Dubai is UTC+4 all year; Cairo matches cairoLocalMs incl. DST switches", () => {
  assert.deepEqual(zoneLocalMs("2026-12-09", 9 * 60, "Asia/Dubai"), {ms: Date.UTC(2026, 11, 9, 5), gap: false});
  assert.equal(zoneMidnightMs("2026-12-09", "Asia/Dubai"), Date.UTC(2026, 11, 8, 20));
  for (const [day, min] of [["2026-11-27", 540], ["2026-04-24", 30], ["2026-04-24", 60],
    ["2026-10-29", 23 * 60 + 30], ["2026-07-01", 0], ["2026-07-01", 1440]]) {
    assert.deepEqual(zoneLocalMs(day, min, "Africa/Cairo"), cairoLocalMs(day, min), `${day} ${min}`);
  }
  assert.equal(zoneLocalMs("2026-02-30", 0, "Asia/Dubai"), null);
});

test("zoneDay: 01:00 Dubai is the next day there but still the day before in Cairo", () => {
  const t = Date.UTC(2026, 11, 8, 21); // 01:00 Dubai 9 Dec, 23:00 Cairo 8 Dec
  assert.equal(zoneDay(t, "Asia/Dubai"), "2026-12-09");
  assert.equal(zoneDay(t, "Africa/Cairo"), "2026-12-08");
});

test("parseManual in Dubai: 09:00-17:00 is 05:00-13:00 UTC, and the audit day is Dubai midnight", () => {
  const now = Date.UTC(2026, 11, 9, 14); // 18:00 Dubai
  const x = parseManual({delegateId: "d1", organizationId: "o1", companyId: "c1", day: "2026-12-09",
    checkInMinutes: 540, checkOutMinutes: 1020, reason: "r"}, now, "Asia/Dubai");
  assert.equal(isManualRefusal(x), false);
  assert.equal(x.inMs, Date.UTC(2026, 11, 9, 5));
  assert.equal(x.outMs, Date.UTC(2026, 11, 9, 13));
  assert.equal(x.zone, "Asia/Dubai");
  const docs = buildManualDocs(x, {checkInId: "i", checkOutId: "o", auditId: "a"},
    {uid: "u", name: "n", role: "HR"}, {name: "", phone: "", photoUrl: "", role: ""}, (ms) => ms, "NOW");
  assert.equal(docs.audit.sessionDate, Date.UTC(2026, 11, 8, 20));
  // Same request without a zone keeps the old Cairo behaviour.
  const cairo = parseManual({delegateId: "d1", organizationId: "o1", companyId: "c1", day: "2026-12-08",
    checkInMinutes: 540, checkOutMinutes: 1020, reason: "r"}, now);
  assert.equal(cairo.inMs, Date.UTC(2026, 11, 8, 7));
});

test("parseManual in Dubai: 17:00 Dubai is in the future at 16:30 Dubai", () => {
  const now = Date.UTC(2026, 11, 9, 12, 30); // 16:30 Dubai, 14:30 Cairo
  const x = parseManual({delegateId: "d1", organizationId: "o1", companyId: "c1", day: "2026-12-09",
    checkInMinutes: 540, checkOutMinutes: 1020, reason: "r"}, now, "Asia/Dubai");
  assert.equal(x.reason, "future");
});

test("manualConflict: same-day check is per company zone", () => {
  const inMs = Date.UTC(2026, 11, 9, 5); const outMs = inMs + 8 * H; // 09-17 Dubai, 9 Dec
  const lateCheckIn = {id: "x", type: "check_in", atMs: Date.UTC(2026, 11, 8, 20, 30), closed: true,
    endMs: Date.UTC(2026, 11, 8, 21)}; // 00:30-01:00 Dubai 9 Dec = 22:30-23:00 Cairo 8 Dec
  assert.equal(manualConflict([lateCheckIn], inMs, outMs, "Asia/Dubai"), "day_has_session");
  assert.equal(manualConflict([lateCheckIn], inMs, outMs, "Africa/Cairo"), null);
});
