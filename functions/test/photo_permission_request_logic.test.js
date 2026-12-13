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
