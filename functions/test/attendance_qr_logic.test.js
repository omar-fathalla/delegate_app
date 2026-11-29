// TAS-372: printed branch QR signed by the server, and the integrity mark.
const test = require("node:test");
const assert = require("node:assert/strict");
const Q = require("../lib/attendance_qr_logic");

const KEY = "test-only-key-not-a-secret";
const signed = (over = {}) => {
  const p = Q.buildQrPayload({key: KEY, organizationUID: "o1", branchId: "b1", branchName: "Fake Alpha",
    qrVersion: 2});
  return {...p, ...over};
};
const decide = (qr, over = {}) => Q.decideQr({proof: Q.parseQrProof(qr), branchId: "b1",
  branchOrganizationUID: "o1", branch: {qrVersion: 2}, key: KEY, legacyMode: "accept", ...over});

test("payload keeps the fields old app versions read", () => {
  const p = signed();
  assert.equal(p.type, "attendance");
  assert.equal(p.branch, "Fake Alpha");
  assert.equal(p.branchId, "b1");
  assert.equal(p.organizationUID, "o1");
  assert.equal(p.v, 2);
  assert.equal(p.qrVersion, 2);
  assert.match(p.sig, /^[A-Za-z0-9_-]{43}$/);
});

test("valid signed QR of the current version is accepted", () => {
  assert.deepEqual(decide(signed()), {ok: true, qrCheck: "signed", qrVersion: 2});
});

test("wrong signature, another branch or chain is qr_invalid", () => {
  assert.equal(decide(signed({sig: signed().sig.replace(/^./, (c) => (c === "A" ? "B" : "A"))})).reason,
    "qr_invalid");
  assert.equal(decide(signed(), {branchId: "b2"}).reason, "qr_invalid");
  assert.equal(decide(signed(), {branchOrganizationUID: "o2"}).reason, "qr_invalid");
  assert.equal(decide(signed(), {key: "other-key"}).reason, "qr_invalid");
  assert.equal(decide(signed(), {key: ""}).reason, "qr_invalid");
  assert.equal(decide(signed({qrVersion: 0})).reason, "qr_invalid");
});

test("an older version (after regenerate) is qr_old", () => {
  assert.equal(decide(signed(), {branch: {qrVersion: 3}}).reason, "qr_old");
  assert.match(decide(signed(), {branch: {qrVersion: 3}}).message, /قديم/);
});

test("legacy QR: accepted and marked, unless the branch has a signed QR or mode is reject", () => {
  assert.deepEqual(decide({legacy: true}, {branch: {}}), {ok: true, qrCheck: "legacy"});
  assert.equal(decide({legacy: true}).reason, "qr_old");
  assert.equal(decide({legacy: true}, {branch: {}, legacyMode: "reject"}).reason, "qr_old");
});

test("no QR (geofence mode) is marked none", () => {
  assert.deepEqual(decide(undefined, {branch: {}}), {ok: true, qrCheck: "none"});
  assert.deepEqual(decide({}, {branch: {}}), {ok: true, qrCheck: "none"});
});

// TAS-458: no QR sent.
test("location chain, branch with a signed QR: accepted and marked none_on_qr_branch", () => {
  assert.deepEqual(decide(undefined), {ok: true, qrCheck: "none_on_qr_branch"});
  assert.deepEqual(decide(undefined, {qrChain: false}), {ok: true, qrCheck: "none_on_qr_branch"});
  assert.deepEqual(decide(undefined, {qrChain: false, offline: true}), {ok: true, qrCheck: "none_on_qr_branch"});
});

test("QR chain online without a QR is refused qr_missing (Arabic message)", () => {
  const r = decide(undefined, {qrChain: true});
  assert.equal(r.ok, false);
  assert.equal(r.reason, "qr_missing");
  assert.match(r.message, /بالـ QR/);
  // Even when the branch never had a signed QR.
  assert.equal(decide(undefined, {qrChain: true, branch: {}}).reason, "qr_missing");
  assert.equal(decide({}, {qrChain: true, offline: false}).reason, "qr_missing");
});

test("QR chain offline without a QR: accepted, own mark (not none_on_qr_branch)", () => {
  assert.deepEqual(decide(undefined, {qrChain: true, offline: true}), {ok: true, qrCheck: "none_offline_qr_mode"});
  assert.deepEqual(decide(undefined, {qrChain: true, offline: true, branch: {}}),
    {ok: true, qrCheck: "none_offline_qr_mode"});
});

test("QR chain with a QR: unchanged", () => {
  assert.deepEqual(decide(signed(), {qrChain: true}), {ok: true, qrCheck: "signed", qrVersion: 2});
  assert.deepEqual(decide({legacy: true}, {qrChain: true, branch: {}}), {ok: true, qrCheck: "legacy"});
  assert.equal(decide({legacy: true}, {qrChain: true}).reason, "qr_old");
});

test("isQrAttendanceChain mirrors the app's isGeofenceAttendanceMode", () => {
  const qr = (org, delegateName) => Q.isQrAttendanceChain(org, delegateName === undefined && org ?
    org.name : delegateName);
  // geofence_helpers_test.dart: attendanceMode wins when set (the delegate's name does not matter).
  assert.equal(Q.isQrAttendanceChain({attendanceMode: "geofence", name: "فتح الله"}, "فتح الله"), false);
  assert.equal(Q.isQrAttendanceChain({attendanceMode: "gps", name: "x"}), false);
  assert.equal(Q.isQrAttendanceChain({attendanceMode: "qr", name: "زهران"}), true);
  assert.equal(Q.isQrAttendanceChain({attendanceMode: "qr", name: "زهران"}, ""), true);
  // Without a mode, every chain except فتح الله is location (same name on both docs).
  assert.equal(qr({name: "زهران"}), false);
  assert.equal(qr({name: "شركة فتح الله"}), true);
  assert.equal(qr({name: "Fathalla Market"}), true);
  // Odd values, the same as Dart: case-sensitive, "" is QR, a non-string is dropped.
  assert.equal(Q.isQrAttendanceChain({attendanceMode: "QR", name: "زهران"}), true);
  assert.equal(Q.isQrAttendanceChain({attendanceMode: "GPS", name: "زهران"}), true);
  assert.equal(Q.isQrAttendanceChain({attendanceMode: "", name: "زهران"}), true);
  assert.equal(qr({attendanceMode: 1, name: "زهران"}), false);
  assert.equal(qr({attendanceMode: 1, name: "فتح الله"}), true);
  assert.equal(qr({attendanceMode: null, name: "فتح الله"}), true);
  // No chain doc: no name, so location (never refuses on missing data).
  assert.equal(Q.isQrAttendanceChain(null, "فتح الله"), false);
  assert.equal(Q.isQrAttendanceChain({}, "فتح الله"), false);
  assert.equal(Q.isQrAttendanceChain({name: 5}, "فتح الله"), false);
});

test("name fallback: QR only when the chain doc and the delegate's name both say فتح الله", () => {
  // The app takes its own chain's name from the delegate doc: if that one is
  // empty or different the app is in location mode, so the server must not refuse.
  assert.equal(Q.isQrAttendanceChain({name: "فتح الله"}, ""), false);
  assert.equal(Q.isQrAttendanceChain({name: "فتح الله"}, undefined), false);
  assert.equal(Q.isQrAttendanceChain({name: "فتح الله"}, null), false);
  assert.equal(Q.isQrAttendanceChain({name: "فتح الله"}, "زهران"), false);
  assert.equal(Q.isQrAttendanceChain({name: "زهران"}, "فتح الله"), false);
  assert.equal(Q.isQrAttendanceChain({name: "فتح الله ماركت"}, "Fathalla"), true);
});

test("branchQrVersion ignores bad values", () => {
  assert.equal(Q.branchQrVersion({qrVersion: 4}), 4);
  assert.equal(Q.branchQrVersion({qrVersion: "4"}), 0);
  assert.equal(Q.branchQrVersion({qrVersion: -1}), 0);
  assert.equal(Q.branchQrVersion(null), 0);
});

test("device integrity from the App Check token", () => {
  assert.equal(Q.deviceIntegrityOf(undefined), "missing");
  assert.equal(Q.deviceIntegrityOf({appId: "x"}), "verified");
  assert.equal(Q.deviceIntegrityOf({appId: "x", alreadyConsumed: true}), "replayed");
});

test("who may print or regenerate a branch QR", () => {
  assert.equal(Q.mayManageBranchQr({}, "super-admin", "o1"), true);
  assert.equal(Q.mayManageBranchQr({}, "technical_support", "o1"), true);
  assert.equal(Q.mayManageBranchQr({orgId: "o1"}, "organization-admin", "o1"), true);
  assert.equal(Q.mayManageBranchQr({orgId: "o2"}, "organization-admin", "o1"), false);
  assert.equal(Q.mayManageBranchQr({orgId: "o1"}, "hr", "o1"), false);
  assert.equal(Q.mayManageBranchQr({orgId: "o1"}, "", "o1"), false);
});
