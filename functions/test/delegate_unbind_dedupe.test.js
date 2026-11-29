// TAS-507: one pending unbind request per (uid, device) from delegateLoginV2.
// TAS-520: an approved request is consumed only by the device it is for, or
// by any device after an admin reset.
const test = require("node:test");
const assert = require("node:assert/strict");
const {
  ADMIN_RESET_REASON,
  decideDeviceBinding,
  isAdminResetRequest,
  loginUnbindRequestId,
  resolveUnbindRequests,
  unbindRequestIsForDevice,
} = require("../lib/delegate_login_logic");

const A = "aid_device_a";
const B = "aid_device_b";

test("loginUnbindRequestId is stable per (uid, device) and safe as a doc id", () => {
  const a = loginUnbindRequestId("uid-1", "aid_abc/def");
  assert.equal(a, loginUnbindRequestId("uid-1", "aid_abc/def"));
  assert.notEqual(a, loginUnbindRequestId("uid-1", "aid_other"));
  assert.notEqual(a, loginUnbindRequestId("uid-2", "aid_abc/def"));
  assert.match(a, /^login_[0-9a-f]{40}$/);
});

const req = (id, status, requestedDeviceId = A, extra = {}) =>
  ({id, status, createdAtMs: 1, requestedDeviceId, reason: "طلب تغيير الجهاز من تسجيل الدخول", ...extra});
const adminReset = (id = "admin-reset", requestedDeviceId = "") =>
  req(id, "approved", requestedDeviceId, {reason: ADMIN_RESET_REASON});
const resolve = (queried, fixed = null, deviceId = A, legacyDeviceId = "") =>
  resolveUnbindRequests({queried, fixed, deviceId, legacyDeviceId});

// --- TAS-507 behaviour, now per device -----------------------------------

test("no requests at all: create the fixed-id doc", () => {
  const r = resolve([]);
  assert.equal(r.approved, null);
  assert.equal(r.pending, null);
  assert.equal(r.otherApprovedDeviceId, "");
  assert.equal(r.write, "create_fixed");
});

test("an old random-id pending request for this device is found and updated", () => {
  const r = resolve([req("legacy-random", "pending", A)]);
  assert.equal(r.pending.id, "legacy-random");
  assert.equal(r.write, "update");
});

test("the fixed doc is pending (the query failed or missed it): update it", () => {
  const r = resolve([], req("login_x", "pending", A));
  assert.equal(r.pending.id, "login_x");
  assert.equal(r.write, "update");
});

test("the fixed doc is approved for this device: used even when the query returned nothing", () => {
  const r = resolve([], req("login_x", "approved", A));
  assert.equal(r.approved.id, "login_x");
});

test("a closed fixed doc keeps its history: the next request gets a new random doc", () => {
  for (const status of ["completed", "rejected", "cancelled"]) {
    const r = resolve([], req("login_x", status, A));
    assert.equal(r.pending, null);
    assert.equal(r.write, "create_random");
  }
});

test("closed requests the query might still return are ignored", () => {
  const r = resolve([req("old", "completed"), req("old2", "rejected")]);
  assert.equal(r.approved, null);
  assert.equal(r.pending, null);
  assert.equal(r.write, "create_fixed");
});

test("the fixed doc read in the transaction wins over a stale copy from the query", () => {
  // Approved between the query and the transaction: not pending any more.
  const approvedNow = resolve([req("login_x", "pending", A)], req("login_x", "approved", A));
  assert.equal(approvedNow.approved.id, "login_x");
  assert.equal(approvedNow.pending, null);
  // Rejected between the query and the transaction: no update of a closed doc.
  const rejectedNow = resolve([req("login_x", "pending", A)], req("login_x", "rejected", A));
  assert.equal(rejectedNow.pending, null);
  assert.equal(rejectedNow.write, "create_random");
});

// --- TAS-520: which approved request this device may consume -------------

test("an approved request for this device wins over an admin reset", () => {
  const r = resolve([adminReset(), req("for-a", "approved", A)]);
  assert.equal(r.approved.id, "for-a");
});

test("an approved request for another device is not consumed and stays open", () => {
  const r = resolve([req("for-a", "approved", A)], null, B);
  assert.equal(r.approved, null);
  assert.equal(r.otherApprovedDeviceId, A);
  assert.equal(r.write, "create_fixed");
});

test("an admin reset lets any device bind, with an empty or missing device", () => {
  assert.equal(resolve([adminReset("r1", "")], null, B).approved.id, "r1");
  assert.equal(resolve([adminReset("r2", "   ")], null, B).approved.id, "r2");
  const noField = {...adminReset("r3"), requestedDeviceId: ""};
  assert.equal(resolve([noField], null, B).approved.id, "r3");
});

test("approved for A plus an admin reset: B uses the reset, A uses its own request", () => {
  const both = [req("for-a", "approved", A), adminReset()];
  assert.equal(resolve(both, null, B).approved.id, "admin-reset");
  assert.equal(resolve(both, null, A).approved.id, "for-a");
});

test("an approved request with no device that is not an admin reset opens nothing", () => {
  const r = resolve([req("empty", "approved", "")], null, B);
  assert.equal(r.approved, null);
  assert.equal(r.otherApprovedDeviceId, "");
  assert.equal(isAdminResetRequest(req("empty", "approved", "")), false);
  assert.equal(isAdminResetRequest(req("x", "approved", A, {reason: ADMIN_RESET_REASON})), false);
});

test("another device's pending request is never this device's pending request", () => {
  const r = resolve([req("a-pending", "pending", A)], null, B);
  assert.equal(r.pending, null);
  assert.equal(r.write, "create_fixed");
});

test("a request from an old build of the same phone counts as this device", () => {
  // TAS-261: Build.ID -> aid_
  assert.equal(unbindRequestIsForDevice("TP1A.220624.014", "aid_new", "TP1A.220624.014"), true);
  assert.equal(unbindRequestIsForDevice("TP1A.220624.014", "aid_new", ""), false);
  assert.equal(unbindRequestIsForDevice("aid_old", "aid_new", "aid_old"), false);
  // TAS-409: IDFV -> ikc_
  const idfv = "0F2C8A4E-1B3D-4C5E-8F9A-0B1C2D3E4F50";
  assert.equal(unbindRequestIsForDevice(idfv, "ikc_whatever", idfv), true);
  assert.equal(unbindRequestIsForDevice(idfv, "ikc_" + idfv, ""), true);
  assert.equal(unbindRequestIsForDevice(idfv, "ikc_other", ""), false);
  assert.equal(unbindRequestIsForDevice("", A, ""), false);
  const r = resolve([req("old-build", "approved", "TP1A.220624.014")], null, "aid_new", "TP1A.220624.014");
  assert.equal(r.approved.id, "old-build");
});

// --- TAS-520: decideDeviceBinding with nothing stored --------------------

const decide = (requests, deviceId, storedDeviceId = "", legacyDeviceId = "") => {
  const r = resolve(requests, null, deviceId, legacyDeviceId);
  return decideDeviceBinding({
    storedDeviceId,
    requestedDeviceId: deviceId,
    approvedRequestId: r.approved ? r.approved.id : null,
    pendingRequestId: r.pending ? r.pending.id : null,
    legacyDeviceId,
    otherApprovedDeviceId: r.otherApprovedDeviceId,
  });
};

test("nothing stored, approved for A: B gets a mismatch against A, A binds and consumes", () => {
  assert.deepEqual(decide([req("for-a", "approved", A)], B),
    {action: "mismatch", boundDeviceId: A, pendingRequestId: null});
  assert.deepEqual(decide([req("for-a", "approved", A)], A),
    {action: "bind", deviceId: A, consumeRequestId: "for-a"});
});

test("something stored, approved for A: B gets a mismatch, A binds and consumes", () => {
  assert.deepEqual(decide([req("for-a", "approved", A)], B, "aid_old"),
    {action: "mismatch", boundDeviceId: "aid_old", pendingRequestId: null});
  assert.deepEqual(decide([req("for-a", "approved", A)], A, "aid_old"),
    {action: "bind", deviceId: A, consumeRequestId: "for-a"});
});

test("nothing stored and no approved request: the first login binds as before", () => {
  assert.deepEqual(decide([], B), {action: "bind", deviceId: B, consumeRequestId: null});
  assert.deepEqual(decide([req("a-pending", "pending", A)], B), {action: "bind", deviceId: B, consumeRequestId: null});
});

test("an admin reset binds any device, stored or not", () => {
  assert.deepEqual(decide([adminReset()], B), {action: "bind", deviceId: B, consumeRequestId: "admin-reset"});
  assert.deepEqual(decide([adminReset()], B, "aid_old"), {action: "bind", deviceId: B, consumeRequestId: "admin-reset"});
});
