// TAS-666: pure checks for delete_delegate requests (approver, scope, state).
const test = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/delete_delegate_request_logic");

test("approver comes from the claims only", () => {
  assert.deepEqual(L.deleteApproverFromClaims({role: "super-admin"}), {kind: "super_admin", org: ""});
  assert.deepEqual(L.deleteApproverFromClaims({role: "technical_support"}), {kind: "tech_support", org: ""});
  assert.deepEqual(L.deleteApproverFromClaims({role: "organization-admin", orgId: "o1"}),
    {kind: "org_admin", org: "o1"});
  assert.deepEqual(L.deleteApproverFromClaims({role: "organizationAdmin", organizationId: "o2"}),
    {kind: "org_admin", org: "o2"});
  // An org admin with no chain claim, and every company role, are not approvers.
  assert.equal(L.deleteApproverFromClaims({role: "organization-admin"}), null);
  for (const role of ["supervisor", "company-admin", "admin", "hr", "delegate", "marketing", ""]) {
    assert.equal(L.deleteApproverFromClaims({role, orgId: "o1", companyId: "c1"}), null, role);
  }
  assert.equal(L.deleteApproverFromClaims(null), null);
});

test("input: request id, a boolean decision, a reason to reject", () => {
  assert.equal(L.parseDecisionInput({requestId: "r1", approve: true}).ok, true);
  assert.deepEqual(L.parseDecisionInput({requestId: "a/b", approve: true}), {ok: false, reason: "invalid_request_id"});
  assert.deepEqual(L.parseDecisionInput({requestId: "r1", approve: "yes"}), {ok: false, reason: "invalid_decision"});
  assert.deepEqual(L.parseDecisionInput({requestId: "r1", approve: false, reason: "  "}),
    {ok: false, reason: "reason_required"});
  assert.equal(L.parseDecisionInput({requestId: "r1", approve: false, reason: "dup"}).value.reason, "dup");
});

test("a copy counts only in the request's company", () => {
  assert.equal(L.copyInCompany("organizations/o1/companies/c1/delegates/d1", {}, "c1"), true);
  assert.equal(L.copyInCompany("organizations/o1/companies/c2/delegates/d1", {companyUID: "c1"}, "c1"), false);
  // An older copy outside the nested path: by its companyUID field.
  assert.equal(L.copyInCompany("delegates/d1", {companyUID: "c1"}, "c1"), true);
  assert.equal(L.copyInCompany("delegates/d1", {companyUID: "c2"}, "c1"), false);
  assert.equal(L.copyInCompany("organizations/o1/companies/c1/delegates/d1", {}, ""), false);
});

test("approver chains: nested copies only, base chain included (TAS-858)", () => {
  assert.deepEqual(L.approverOrgsFromCopies([
    "organizations/o2/companies/c1/delegates/d1",
    "organizations/base/companies/c1/delegates/d1",
    "organizations/o1/companies/c1/delegates/d1",
    "organizations/o1/companies/c1/delegates/d1",
    "delegates/d1",
  ]), ["base", "o1", "o2"]);
});

test("who may decide", () => {
  const req = {supervisorUid: "sup", createdBy: "sup"};
  const sa = {kind: "super_admin", org: ""};
  const ts = {kind: "tech_support", org: ""};
  const oa = (org) => ({kind: "org_admin", org});
  assert.equal(L.deleteCallerDenied(sa, req, "sa1", []), null);
  assert.equal(L.deleteCallerDenied(ts, req, "ts1", []), null);
  assert.equal(L.deleteCallerDenied(oa("o1"), req, "oa1", ["o1", "o2"]), null);
  assert.equal(L.deleteCallerDenied(oa("o3"), req, "oa3", ["o1", "o2"]), "org_not_approver");
  assert.equal(L.deleteCallerDenied(oa("base"), req, "oab", ["o1"]), "org_not_approver");
  assert.equal(L.deleteCallerDenied(oa("base"), req, "oab", ["base", "o1"]), null);
  assert.equal(L.deleteCallerDenied(ts, {supervisorUid: "ts1"}, "ts1", []), "own_request");
  assert.equal(L.deleteCallerDenied(oa("o1"), {createdBy: "oa1"}, "oa1", ["o1"]), "own_request");
});

test("request state", () => {
  assert.equal(L.deleteRequestState({status: "pending"}), "pending");
  assert.equal(L.deleteRequestState({status: "approved", deleteReview: {cleanupDone: false}}), "resume");
  assert.equal(L.deleteRequestState({status: "approved", deleteReview: {cleanupDone: true}}), "done");
  // Approved by an old client (no deleteReview): nothing to resume.
  assert.equal(L.deleteRequestState({status: "approved"}), "done");
  for (const status of ["rejected", "cancelled", "", undefined]) {
    assert.equal(L.deleteRequestState({status}), "closed", String(status));
  }
});

test("type, target, company", () => {
  assert.equal(L.isDeleteRequest({requestType: "delete_delegate"}), true);
  assert.equal(L.isDeleteRequest({}), false);
  assert.equal(L.isDeleteRequest({requestType: " delete_delegate"}), false);
  assert.equal(L.deleteTargetUid({existingDelegateUid: " d1 "}, "r1"), "d1");
  assert.equal(L.deleteTargetUid({existingDelegateUid: "a/b"}, "r1"), "r1");
  assert.equal(L.requestCompanyUid({companyId: "c9"}), "c9");
  assert.equal(L.usersDocDeletable("delegate"), true);
  assert.equal(L.usersDocDeletable(undefined), true);
  assert.equal(L.usersDocDeletable("supervisor"), false);
});

test("notifications have fixed ids", () => {
  const req = {supervisorUid: "sup", supervisorName: "Sup", fullName: "Fake", companyName: "Co", companyUID: "c1"};
  const n = L.chainAdminNotifications("r1", req, [{uid: "oa1", org: "o1"}]);
  assert.equal(n[0].id, "delete_request_r1_oa1");
  assert.equal(n[0].doc.delegateUid, "oa1");
  assert.equal(n[0].doc.type, "delegate_delete_request");
  // TAS-851: the app's org-admin notifications query filters on organizationId.
  assert.equal(n[0].doc.organizationId, "o1");
  assert.equal(n[0].doc.organizationUID, "o1");
  const d = L.supervisorDecisionNotification("r1", req, true, "", "SA");
  assert.equal(d.id, "delete_request_decision_r1");
  assert.equal(d.doc.delegateUid, "sup");
  assert.equal(L.supervisorDecisionNotification("r1", {}, true, "", "SA"), null);
});
