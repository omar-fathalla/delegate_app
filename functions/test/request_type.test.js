// TAS-780: every function reads delegate_requests.requestType like the rules
// (get('requestType', 'new_delegate')): missing -> new_delegate, a string as
// written, anything else ''. The cases below are the ones the old reads
// (trim, '' / null -> new_delegate, toLowerCase) saw differently.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {requestTypeOf, requestTypeValue} = require("../lib/request_type");
const approveLogic = require("../lib/approve_delegate_documents_logic");
const {isAppAddedRegistration, coveredUids} = require("../lib/subscription_logic");
const {autoApproveEligible} = require("../lib/paymob_auto_approve_logic");
const {requestApprovalRequiresOrgCheck} = require("../lib/request_org_company");
const {isPendingOrRejectedAppRequest} = require("../lib/delegate_source_logic");
const {requestHoldsIdentity, planRequestOnDelegateDeleted} = require("../lib/check_delegate_duplicate_logic");

const MISSING = Symbol("missing");
const withType = (base, t) => {
  const d = {...base};
  if (t !== MISSING) d.requestType = t;
  return d;
};
// Values that are not exactly a known type.
const ODD = ["", " ", " new_delegate", "new_delegate ", "New_Delegate", null, 1, true, ["new_delegate"]];

test("requestTypeOf / requestTypeValue: missing -> new_delegate, string as is, else ''", () => {
  assert.equal(requestTypeOf({}), "new_delegate");
  assert.equal(requestTypeValue(undefined), "new_delegate");
  for (const t of ["new_delegate", "renewal", "add_organization", "delete_delegate", " new_delegate", "", "X"]) {
    assert.equal(requestTypeOf({requestType: t}), t);
    assert.equal(requestTypeValue(t), t);
  }
  for (const t of [null, 1, 0, true, {}, ["new_delegate"]]) {
    assert.equal(requestTypeOf({requestType: t}), "");
    assert.equal(requestTypeValue(t), "");
  }
});

test("approve_delegate_documents_logic re-exports the shared requestTypeOf", () => {
  assert.equal(approveLogic.requestTypeOf, requestTypeOf);
});

test("isAppAddedRegistration: only a missing or exact new_delegate", () => {
  const base = {status: "approved", supervisorUid: "sup", existingDelegateUid: ""};
  assert.equal(isAppAddedRegistration("r1", withType(base, MISSING)), true);
  assert.equal(isAppAddedRegistration("r1", withType(base, "new_delegate")), true);
  for (const t of ODD) assert.equal(isAppAddedRegistration("r1", withType(base, t)), false, String(t));
});

test("coveredUids: exact types only", () => {
  assert.deepEqual(coveredUids("r1", {}), ["r1"]);
  assert.deepEqual(coveredUids("r1", {requestType: "new_delegate"}), ["r1"]);
  assert.deepEqual(coveredUids("r1", {requestType: "renewal", coveredDelegateUids: ["a", " a", "b", ""]}), ["a", "b"]);
  assert.deepEqual(coveredUids("r1", {requestType: " renewal", coveredDelegateUids: ["a"]}), []);
  for (const t of ODD) assert.deepEqual(coveredUids("r1", {requestType: t}), [], String(t));
});

test("autoApproveEligible: an odd type is never auto-approved", () => {
  const base = {paymentMethod: "paymob", paymentStatus: "paid", status: "pending"};
  assert.equal(autoApproveEligible(withType(base, MISSING)), true);
  assert.equal(autoApproveEligible(withType(base, "new_delegate")), true);
  for (const t of ODD) assert.equal(autoApproveEligible(withType(base, t)), false, String(t));
});

test("requestApprovalRequiresOrgCheck: missing / new_delegate / add_organization only", () => {
  assert.equal(requestApprovalRequiresOrgCheck(undefined), true);
  assert.equal(requestApprovalRequiresOrgCheck("new_delegate"), true);
  assert.equal(requestApprovalRequiresOrgCheck("add_organization"), true);
  assert.equal(requestApprovalRequiresOrgCheck("renewal"), false);
  assert.equal(requestApprovalRequiresOrgCheck(" add_organization"), false);
  for (const t of ODD) assert.equal(requestApprovalRequiresOrgCheck(t), false, String(t));
});

test("isPendingOrRejectedAppRequest: exact new_delegate only", () => {
  const base = {status: "pending", supervisorUid: "sup", existingDelegateUid: ""};
  assert.equal(isPendingOrRejectedAppRequest(withType(base, MISSING)), true);
  assert.equal(isPendingOrRejectedAppRequest(withType(base, "new_delegate")), true);
  for (const t of ODD) assert.equal(isPendingOrRejectedAppRequest(withType(base, t)), false, String(t));
});

test("delete_delegate is matched exactly (duplicate check, delegate-deleted plan)", () => {
  assert.equal(requestHoldsIdentity({status: "pending", requestType: "delete_delegate"}), false);
  assert.equal(planRequestOnDelegateDeleted({status: "pending", requestType: "delete_delegate"}), "cancel");
  // Not exactly delete_delegate: an ordinary request (holds the ID, like the rules see it).
  for (const t of [" delete_delegate", "Delete_Delegate"]) {
    assert.equal(requestHoldsIdentity({status: "pending", requestType: t}), true, t);
    assert.equal(planRequestOnDelegateDeleted({status: "approved", requestType: t}), "mark", t);
  }
});

// Grok review 2 point 1: the stamp trigger and the backfill script build the evidence with
// the same requestEvidenceFrom, so a request with no requestType is an app request for both.
test("requestEvidenceFrom: a request with no requestType stays an app new_delegate", () => {
  const {requestEvidenceFrom} = require("../lib/delegate_source_logic");
  const approved = requestEvidenceFrom("r1", {status: "approved", supervisorUid: "sup"});
  assert.equal(approved.requestType, "new_delegate");
  assert.equal(isAppAddedRegistration(approved.id, approved), true);
  const rejected = requestEvidenceFrom("r2", {status: "rejected", supervisorUid: "sup"});
  assert.equal(isPendingOrRejectedAppRequest(rejected), true);
  // Odd types are kept as written (no trim), so they are not new_delegate / add_organization.
  assert.equal(requestEvidenceFrom("r3", {requestType: " add_organization"}).requestType, " add_organization");
  assert.equal(requestEvidenceFrom("r4", {requestType: null}).requestType, "");
  const odd = requestEvidenceFrom("r5", {requestType: "", status: "approved", supervisorUid: "sup"});
  assert.equal(isAppAddedRegistration(odd.id, odd), false);
});

test("backfill-delegate-source.js builds its evidence with requestEvidenceFrom", () => {
  const src = require("fs").readFileSync(require("path").join(__dirname, "../scripts/backfill-delegate-source.js"), "utf8");
  assert.match(src, /requestEvidenceFrom\(snap\.id, snap\.data\(\) \|\| \{\}\)/);
  assert.doesNotMatch(src, /requestType: str\(/);
});
