// TAS-507: one pending unbind request per (uid, device) from delegateLoginV2.
// TAS-520: an approved request is consumed only by the device it is for, or
// by any device after an admin reset.
// TAS-546: an approved ikc_X request opens the login of the same install
// sending only its IDFV X. TAS-547: a pending request from an old build of
// the same phone is found and updated, read again in the transaction first.
const test = require("node:test");
const assert = require("node:assert/strict");
const {
  ADMIN_RESET_REASON,
  decideDeviceBinding,
  isAdminResetRequest,
  loginUnbindRequestId,
  resolveUnbindRequests,
  resolveUnbindRequestsInTransaction,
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

// --- TAS-546: approved for ikc_X, the same install sends only its IDFV X ---

const IDFV = "0F2C8A4E-1B3D-4C5E-8F9A-0B1C2D3E4F50";
const IDFV_2 = "11111111-2222-4333-8444-555555555555";
const IKC = "ikc_" + IDFV;

test("a request for ikc_X counts as the device sending only its IDFV X", () => {
  assert.equal(unbindRequestIsForDevice(IKC, IDFV, ""), true);
  assert.equal(unbindRequestIsForDevice(IKC, IDFV_2, ""), false); // another IDFV
  assert.equal(unbindRequestIsForDevice("ikc_abc", "abc", ""), false); // not an IDFV
  assert.equal(unbindRequestIsForDevice(IKC, "aid_" + IDFV, ""), false);
});

test("approved for ikc_X, login with X: consumed by this device, nothing else open", () => {
  const r = resolve([req("for-ikc", "approved", IKC)], null, IDFV, "");
  assert.equal(r.approved.id, "for-ikc");
  assert.equal(r.otherApprovedDeviceId, "");
});

test("approved for ikc_X: X binds X, then ikc_X with legacy X moves the binding to ikc_X", () => {
  assert.deepEqual(decide([req("for-ikc", "approved", IKC)], IDFV),
    {action: "bind", deviceId: IDFV, consumeRequestId: "for-ikc"});
  // The request is completed now; the Keychain works again on the next login.
  assert.deepEqual(decide([], IKC, IDFV, IDFV),
    {action: "bind", deviceId: IKC, consumeRequestId: null});
  // Another IDFV still gets a mismatch against the approved device.
  assert.deepEqual(decide([req("for-ikc", "approved", IKC)], IDFV_2),
    {action: "mismatch", boundDeviceId: IKC, pendingRequestId: null});
});

test("pending for ikc_X, login with X: the same request is updated (no second request)", () => {
  const r = resolve([req("p-ikc", "pending", IKC)], null, IDFV, "");
  assert.equal(r.pending.id, "p-ikc");
  assert.equal(r.write, "update");
});

// --- TAS-547: a pending request from an old build of the same phone -------

const BUILD_ID = "TP1A.220624.014";

test("pending with Build.ID, login with aid_ and legacy Build.ID: update the old request", () => {
  const r = resolve([req("old-build", "pending", BUILD_ID)], null, A, BUILD_ID);
  assert.equal(r.pending.id, "old-build");
  assert.equal(r.write, "update");
});

test("iOS: pending with the IDFV, login with ikc_ (legacy IDFV, or ikc_ of it alone): update it", () => {
  const withLegacy = resolve([req("old-idfv", "pending", IDFV)], null, "ikc_whatever", IDFV);
  assert.equal(withLegacy.pending.id, "old-idfv");
  assert.equal(withLegacy.write, "update");
  const noLegacy = resolve([req("old-idfv", "pending", IDFV)], null, IKC, "");
  assert.equal(noLegacy.pending.id, "old-idfv");
  assert.equal(noLegacy.write, "update");
});

test("an exact-id pending request wins over an old build's, whatever the query order", () => {
  const legacy = req("old-build", "pending", BUILD_ID);
  const random = req("random-aid", "pending", A);
  for (const queried of [[legacy, random], [random, legacy]]) {
    assert.equal(resolve(queried, null, A, BUILD_ID).pending.id, "random-aid");
  }
  // The fixed doc pending with aid_ wins too.
  const fixed = req("login_x", "pending", A);
  assert.equal(resolve([legacy], fixed, A, BUILD_ID).pending.id, "login_x");
  assert.equal(resolve([legacy, fixed], fixed, A, BUILD_ID).pending.id, "login_x");
});

test("no match: legacy does not match, or an old aid_ in place of Build.ID", () => {
  const otherLegacy = resolve([req("old-build", "pending", BUILD_ID)], null, A, "OTHER.BUILD");
  assert.equal(otherLegacy.pending, null);
  assert.equal(otherLegacy.write, "create_fixed");
  const noLegacy = resolve([req("old-build", "pending", BUILD_ID)], null, A, "");
  assert.equal(noLegacy.pending, null);
  const oldAid = resolve([req("old-aid", "pending", "aid_old")], null, A, "aid_old");
  assert.equal(oldAid.pending, null);
  assert.equal(oldAid.write, "create_fixed");
});

test("approved requests are matched as before next to the new pending rule", () => {
  const r = resolve([req("old-build", "pending", BUILD_ID), req("for-b", "approved", B)], null, A, BUILD_ID);
  assert.equal(r.approved, null);
  assert.equal(r.otherApprovedDeviceId, B);
  assert.equal(r.pending.id, "old-build");
  const own = resolve([req("old-build", "approved", BUILD_ID)], null, A, BUILD_ID);
  assert.equal(own.approved.id, "old-build");
  assert.equal(own.pending, null);
});

// --- TAS-547: the chosen pending request is read again in the transaction ---

const inTx = (queried, fresh, {fixed = null, deviceId = A, legacyDeviceId = BUILD_ID} = {}) => {
  const reads = [];
  return resolveUnbindRequestsInTransaction({
    queried,
    fixed,
    fixedId: "login_x",
    deviceId,
    legacyDeviceId,
    readRequests: async (ids) => {
      reads.push(...ids);
      return ids.map((id) => (Object.prototype.hasOwnProperty.call(fresh, id) ? fresh[id] : null));
    },
  }).then((r) => ({...r, reads}));
};

test("still pending in the transaction: updated, after one read", async () => {
  const old = req("old-build", "pending", BUILD_ID);
  const r = await inTx([old], {"old-build": old});
  assert.equal(r.pending.id, "old-build");
  assert.equal(r.write, "update");
  assert.deepEqual(r.reads, ["old-build"]);
});

test("approved between the query and the transaction: not turned back to pending, consumed instead", async () => {
  const r = await inTx([req("old-build", "pending", BUILD_ID)], {"old-build": req("old-build", "approved", BUILD_ID)});
  assert.equal(r.pending, null);
  assert.equal(r.approved.id, "old-build");
  assert.equal(r.write, "create_fixed");
});

test("rejected or deleted between the query and the transaction: a new request, the old one untouched", async () => {
  const rejected = await inTx([req("old-build", "pending", BUILD_ID)], {"old-build": req("old-build", "rejected", BUILD_ID)});
  assert.equal(rejected.pending, null);
  assert.equal(rejected.approved, null);
  assert.equal(rejected.write, "create_fixed");
  const gone = await inTx([req("old-build", "pending", BUILD_ID)], {});
  assert.equal(gone.pending, null);
  assert.equal(gone.write, "create_fixed");
});

test("the device on the request changed in the transaction: not this device's any more", async () => {
  const r = await inTx([req("old-build", "pending", BUILD_ID)], {"old-build": req("old-build", "pending", B)});
  assert.equal(r.pending, null);
  assert.equal(r.write, "create_fixed");
});

test("the first choice closed in the transaction: the next candidate is read too", async () => {
  const queried = [req("random-aid", "pending", A), req("old-build", "pending", BUILD_ID)];
  const r = await inTx(queried, {
    "random-aid": req("random-aid", "rejected", A),
    "old-build": req("old-build", "pending", BUILD_ID),
  });
  assert.equal(r.pending.id, "old-build");
  assert.deepEqual(r.reads, ["random-aid", "old-build"]);
});

test("the fixed doc is already read in the transaction: no second read", async () => {
  const fixed = req("login_x", "pending", A);
  const r = await inTx([], {}, {fixed});
  assert.equal(r.pending.id, "login_x");
  assert.deepEqual(r.reads, []);
});

// --- TAS-545: a bind that consumes a request closes the other open ones ----

test("approved for A plus an admin reset, A logs in: A's request is consumed, the reset is superseded", () => {
  const r = resolve([req("a-approved", "approved", A), adminReset()], null, A);
  assert.equal(r.approved.id, "a-approved");
  assert.deepEqual(r.supersededApprovedIds, ["admin-reset"]);
});

test("two admin resets: one is consumed, the other is superseded", () => {
  const r = resolve([adminReset("reset-old"), adminReset("reset-new")], null, B);
  assert.ok(["reset-old", "reset-new"].includes(r.approved.id));
  assert.deepEqual(r.supersededApprovedIds, [r.approved.id === "reset-old" ? "reset-new" : "reset-old"]);
});

test("approved for A, B consumes an admin reset: A's approval is superseded", () => {
  const r = resolve([req("a-approved", "approved", A), adminReset()], null, B);
  assert.equal(r.approved.id, "admin-reset");
  assert.deepEqual(r.supersededApprovedIds, ["a-approved"]);
});

test("a plain approved request with no device is superseded too (not only device ones)", () => {
  const r = resolve([adminReset(), req("no-device", "approved", "", {reason: "سبب تاني"})], null, B);
  assert.equal(r.approved.id, "admin-reset");
  assert.deepEqual(r.supersededApprovedIds, ["no-device"]);
});

test("B binds with a reset: B's pending requests are superseded, C's pending request stays", () => {
  const C = "aid_device_c";
  const r = resolve([adminReset(), req("b-pending", "pending", B), req("c-pending", "pending", C)], null, B);
  assert.equal(r.approved.id, "admin-reset");
  assert.deepEqual(r.supersededPendingIds, ["b-pending"]);
});

test("the same phone with a Build.ID pending and an aid_ fixed pending: both are superseded", () => {
  const fixed = req("login_x", "pending", A);
  const r = resolve([adminReset(), req("old-build", "pending", BUILD_ID), req("c-pending", "pending", B)],
    fixed, A, BUILD_ID);
  assert.equal(r.approved.id, "admin-reset");
  assert.deepEqual(r.supersededPendingIds.sort(), ["login_x", "old-build"]);
});

test("nothing to consume: nothing is superseded", () => {
  const r = resolve([req("a-approved", "approved", A), req("b-pending", "pending", B)], null, B);
  assert.equal(r.approved, null);
  assert.deepEqual(r.supersededApprovedIds, []);
  assert.deepEqual(r.supersededPendingIds, []);
});

test("the approved request and the superseded ones are read in the transaction, in one round", async () => {
  const reset = adminReset();
  const a = req("a-approved", "approved", A);
  const p = req("b-pending", "pending", B);
  const r = await inTx([a, reset, p], {"admin-reset": reset, "a-approved": a, "b-pending": p}, {deviceId: B, legacyDeviceId: ""});
  assert.equal(r.approved.id, "admin-reset");
  assert.deepEqual(r.supersededApprovedIds, ["a-approved"]);
  assert.deepEqual(r.supersededPendingIds, ["b-pending"]);
  assert.deepEqual(r.reads.sort(), ["a-approved", "admin-reset", "b-pending"]);
});

test("a reset cancelled between the query and the transaction is not consumed (Grok #880 note 1)", async () => {
  const r = await inTx([adminReset()], {"admin-reset": {...adminReset(), status: "cancelled"}},
    {deviceId: B, legacyDeviceId: ""});
  assert.equal(r.approved, null);
  assert.deepEqual(r.supersededApprovedIds, []);
});

test("a superseded request decided between the query and the transaction is not cancelled", async () => {
  const a = req("a-approved", "approved", A);
  const r = await inTx([adminReset(), a], {"admin-reset": adminReset(), "a-approved": {...a, status: "completed"}},
    {deviceId: B, legacyDeviceId: ""});
  assert.equal(r.approved.id, "admin-reset");
  assert.deepEqual(r.supersededApprovedIds, []);
});

test("the fixed doc is gone in the transaction: the query's copy of it is not used", async () => {
  const r = await inTx([req("login_x", "pending", A)], {});
  assert.equal(r.pending, null);
  assert.equal(r.write, "create_fixed");
  assert.deepEqual(r.reads, []);
});

test("an approval for another device closed after the query does not refuse this login", async () => {
  const forC = req("c-approved", "approved", "aid_device_c");
  const stale = await inTx([forC], {"c-approved": {...forC, status: "cancelled"}}, {deviceId: B, legacyDeviceId: ""});
  assert.equal(stale.otherApprovedDeviceId, "");
  assert.deepEqual(stale.reads, ["c-approved"]);
  const open = await inTx([forC], {"c-approved": forC}, {deviceId: B, legacyDeviceId: ""});
  assert.equal(open.otherApprovedDeviceId, "aid_device_c");
  assert.equal(open.otherApprovedRequestId, "c-approved");
});
