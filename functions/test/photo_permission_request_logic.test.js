/**
 * TAS-905: pure checks of requestPhotoPermission.
 *   npm --prefix functions run build && node --test functions/test/photo_permission_request_logic.test.js
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/photo_permission_request_logic");

const DAY = 24 * 60 * 60 * 1000;
const base = (extra = {}) => ({
  organizationUID: "org1", companyUID: "co1",
  branchIds: ["b1", "b2"], branchNames: ["Alpha", "Beta"],
  startDateMs: Date.UTC(2026, 11, 14), endDateMs: Date.UTC(2026, 11, 20),
  ...extra,
});

test("parse keeps only the allowed fields; status/approvedBy/requestedBy in the payload are ignored", () => {
  const p = L.parsePhotoRequest(base({status: "approved", approvedBy: "x", requestedBy: "attacker",
    department: " sales ", companyName: "Co", companyCode: 7}));
  assert.equal(p.ok, undefined);
  assert.deepEqual(p.branchIds, ["b1", "b2"]);
  assert.deepEqual(p.branchNames, ["Alpha", "Beta"]);
  assert.equal(p.department, "sales");
  assert.equal(p.companyCode, 7);
  assert.ok(!("status" in p) && !("approvedBy" in p) && !("requestedBy" in p));
  const fields = L.buildPermissionFields(p, {requestedBy: "d1", companyName: "Co", companyCode: 7,
    branchNames: p.branchNames});
  assert.equal(fields.status, "pending");
  assert.equal(fields.approvedBy, null);
  assert.equal(fields.requestedBy, "d1");
  assert.equal(fields.isSupervisorEnabled, true);
  assert.equal(fields.department, "sales");
});

test("parse refusals", () => {
  assert.equal(L.parsePhotoRequest(null).reason, "bad_request");
  assert.equal(L.parsePhotoRequest(base({organizationUID: ""})).reason, "bad_request");
  assert.equal(L.parsePhotoRequest(base({companyUID: "a/b"})).reason, "bad_request");
  assert.equal(L.parsePhotoRequest(base({startDateMs: "x"})).reason, "bad_request");
  assert.equal(L.parsePhotoRequest(base({startDateMs: Date.UTC(2026, 11, 21)})).reason, "invalid_dates");
  assert.equal(L.parsePhotoRequest(base({branchIds: []})).reason, "no_branches");
  assert.equal(L.parsePhotoRequest(base({branchIds: "b1"})).reason, "bad_request");
  assert.equal(L.parsePhotoRequest(base({branchIds: ["../x"]})).reason, "bad_request");
  // Same day start and end is fine; duplicate ids keep their first name.
  const same = L.parsePhotoRequest(base({endDateMs: Date.UTC(2026, 11, 14), branchIds: ["b1", "b1"],
    branchNames: ["A", "B"]}));
  assert.deepEqual(same.branchIds, ["b1"]);
  assert.deepEqual(same.branchNames, ["A"]);
  assert.equal(L.parsePhotoRequest(base({department: undefined})).department, "");
});

test("staff scope = staffTargetOk(org, co, true)", () => {
  const ok = (user) => L.decidePhotoRequestCaller({uid: "s1", token: {role: "hr"}, user}, {organizationUID: "org1",
    companyUID: "co1"});
  assert.equal(ok({role: "super-admin"}).ok, true);
  assert.equal(ok({role: "organization-admin", organizationUID: "org1"}).ok, true);
  assert.equal(ok({role: "organization-admin", organizationUID: "org2"}).reason, "out_of_scope");
  assert.equal(ok({role: "hr", companyUID: "co1"}).ok, true);
  assert.equal(ok({role: "hr", companyUID: "co2"}).reason, "out_of_scope");
  assert.equal(ok({role: "delegate", companyUID: "co1"}).reason, "out_of_scope");
  assert.equal(ok(null).reason, "out_of_scope");
  assert.equal(ok({role: "hr", companyUID: "co1"}).requestedBy, "s1");
});

test("delegate scope: claims, then delegate_memberships, then the delegate doc", () => {
  const input = {organizationUID: "org1", companyUID: "co1"};
  const run = (token, extra = {}) => L.decidePhotoRequestCaller({uid: "u1", delegateId: "d1",
    token: {role: "delegate", ...token}, ...extra}, input);
  assert.equal(run({orgId: "org1", companyId: "co1"}).requestedBy, "d1");
  assert.equal(run({orgIds: ["org9", "org1"], companyIds: ["co1"]}).ok, true);
  // TAS-674: claims cut to fit, the chain is only in delegate_memberships.
  assert.equal(run({orgId: "org9", companyId: "co1"}, {membership: {orgIds: ["org1"]}}).ok, true);
  // The delegate doc under the chain and company proves both.
  assert.equal(run({}, {delegateDoc: {status: "active"}}).ok, true);
  assert.equal(run({}, {delegateDoc: {status: "deleted"}}).reason, "out_of_scope");
  // Another company of the same chain: refused.
  assert.equal(run({orgId: "org1", companyId: "co2"}).reason, "out_of_scope");
  // OTP required and not verified: refused like delegateOtpOk().
  assert.equal(run({orgId: "org1", companyId: "co1", otp_required: true}).reason, "out_of_scope");
  assert.equal(run({orgId: "org1", companyId: "co1", otp_required: true, otp_verified: true}).ok, true);
});

test("what blocks a new request", () => {
  const now = Date.UTC(2026, 11, 13, 10);
  const ts = (ms) => ({toMillis: () => ms});
  assert.equal(L.permissionBlocksNewRequest({status: "pending"}, now), true);
  assert.equal(L.permissionBlocksNewRequest({status: "PENDING"}, now), true);
  assert.equal(L.permissionBlocksNewRequest({status: "rejected"}, now), false);
  assert.equal(L.permissionBlocksNewRequest({status: "approved", endDate: ts(now + DAY)}, now), true);
  // Ends today (Cairo): still active.
  assert.equal(L.permissionBlocksNewRequest({status: "approved", endDate: ts(Date.UTC(2026, 11, 13, 1))}, now), true);
  assert.equal(L.permissionBlocksNewRequest({status: "approved", endDate: ts(now - 2 * DAY)}, now), false);
  assert.equal(L.permissionBlocksNewRequest({status: "approved", endDate: "2026-12-01T00:00:00Z"}, now), false);
  assert.equal(L.permissionBlocksNewRequest({status: "approved"}, now), true);
});

test("branch and company helpers", () => {
  assert.equal(L.branchDocName({branchName: "A", name: "B"}), "A");
  assert.equal(L.branchDocName({name: "B"}), "B");
  assert.equal(L.rootBranchInChain({organizationUID: "org1"}, "org1"), true);
  assert.equal(L.rootBranchInChain({organizationUID: "org2"}, "org1"), false);
  assert.equal(L.rootBranchInChain(null, "org1"), false);
  assert.equal(L.companyDocName({name: "X"}), "X");
  assert.equal(L.companyDocCode({companyCodeInOrg: "12"}), 12);
  assert.equal(L.companyDocCode({}), null);
});

test("acting profile: the screen's id only when it is one of the caller's", () => {
  const ids = L.callerProfileIds("u1", {delegateId: "d1", delegateIds: ["d1", "d2"]}, {delegateIds: ["d3"]});
  assert.deepEqual(ids.sort(), ["d1", "d2", "d3", "u1"]);
  assert.equal(L.actingProfileId("d3", ids, "d1"), "d3");
  assert.equal(L.actingProfileId("attacker", ids, "d1"), "d1");
  assert.equal(L.actingProfileId("", ids, "d1"), "d1");
  assert.equal(L.parsePhotoRequest(base({requestedBy: "d2"})).requestedByHint, "d2");
  assert.equal(L.parsePhotoRequest(base({requestedBy: "../x"})).requestedByHint, "");
});

// TAS-1021: the emulator's answer to the losing transaction of two requests at
// the same moment (seen on CI, PR #997), and real Firestore's ABORTED.
const EMULATOR_RACE = Object.assign(new Error("3 INVALID_ARGUMENT: Transaction is invalid or closed."), {code: 3});
const ABORTED = Object.assign(new Error("10 ABORTED: Too much contention on these documents."), {code: 10});

test("TAS-1021: race errors are told apart from real refusals and bad input", () => {
  assert.equal(L.isTransactionContention(EMULATOR_RACE), true);
  assert.equal(L.isTransactionContention(ABORTED), true);
  assert.equal(L.isTransactionContention(Object.assign(new Error("3 INVALID_ARGUMENT: transaction has expired"),
    {code: 3})), true);
  assert.equal(L.isTransactionContention(Object.assign(new Error("3 INVALID_ARGUMENT: bad field path"),
    {code: 3})), false);
  assert.equal(L.isTransactionContention({code: "already-exists", message: "exists"}), false);
  assert.equal(L.isTransactionContention(null), false);
  assert.equal(L.PHOTO_REQUEST_MESSAGES.busy_retry.length > 0, true);
});

test("TAS-1021: the losing request runs again and sees the winner instead of failing with a bare code", async () => {
  const noPause = async () => {};
  let calls = 0;
  const out = await L.retryOnTransactionContention(async () => {
    calls++;
    if (calls === 1) throw EMULATOR_RACE;
    return "second attempt";
  }, 4, noPause);
  assert.equal(out, "second attempt");
  assert.equal(calls, 2);

  // A refusal (HttpsError already-exists) goes out at once, no second run.
  calls = 0;
  const refusal = Object.assign(new Error("exists"), {code: "already-exists"});
  await assert.rejects(L.retryOnTransactionContention(async () => {
    calls++;
    throw refusal;
  }, 4, noPause), (e) => e === refusal);
  assert.equal(calls, 1);

  // Losing every time: stops after the attempts and gives the race error.
  calls = 0;
  await assert.rejects(L.retryOnTransactionContention(async () => {
    calls++;
    throw ABORTED;
  }, 3, noPause), (e) => e === ABORTED);
  assert.equal(calls, 3);
});
