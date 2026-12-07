"use strict";
// TAS-638: the delegate journey seed's read-only checks follow the app
// (Attendance.isActive, allowedGeofenceRadius). Pure logic, no Firestore.
const test = require("node:test");
const assert = require("node:assert");
const {
  isOpenCheckIn, branchesNearM31, branchInfo, M31_LAT, M31_LNG,
} = require("../scripts/seed-delegate-journey-data.js");

const now = Date.parse("2026-11-30T03:30:00Z");
const ts = (iso) => ({ toMillis: () => Date.parse(iso) });

test("a recent check-in with no check-out is open", () => {
  assert.strictEqual(isOpenCheckIn({ type: "check_in", timestamp: ts("2026-11-29T22:56:37Z") }, now), true);
});

test("no open check-in: checked out, flagged, too old, or not a check-in", () => {
  const base = { type: "check_in", timestamp: ts("2026-11-29T22:56:37Z") };
  assert.strictEqual(isOpenCheckIn({ ...base, checkOutTime: ts("2026-11-29T23:00:00Z") }, now), false);
  assert.strictEqual(isOpenCheckIn({ ...base, missingCheckOut: true }, now), false);
  assert.strictEqual(isOpenCheckIn({ ...base, isAutoCheckOut: true }, now), false);
  assert.strictEqual(isOpenCheckIn({ type: "check_in", timestamp: ts("2026-11-29T15:59:00Z") }, now), false);
  assert.strictEqual(isOpenCheckIn({ type: "check_out", timestamp: ts("2026-11-30T03:00:00Z") }, now), false);
});

test("checkInTime wins over timestamp, like AttendanceModel", () => {
  const d = { type: "check_in", checkInTime: ts("2026-11-29T10:00:00Z"), timestamp: ts("2026-11-30T03:00:00Z") };
  assert.strictEqual(isOpenCheckIn(d, now), false);
});

test("a branch on the M31 is near; one far away or without coordinates is not", () => {
  const near = branchInfo("near", { name: "قريب", latitude: M31_LAT, longitude: M31_LNG, geofenceRadius: 150 });
  const nested = branchInfo("nested", { location: { latitude: M31_LAT + 0.004, longitude: M31_LNG } });
  const far = branchInfo("far", { name: "بعيد", latitude: 28.5, longitude: 30.5, geofenceRadius: 100 });
  const none = branchInfo("none", { name: "من غير إحداثيات" });
  const got = branchesNearM31([near, nested, far, none]);
  assert.deepStrictEqual(got.map((b) => b.id), ["near"]);
  assert.strictEqual(got[0].allowed, 200);
  assert.ok(got[0].dist < 1);
});
