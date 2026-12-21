// TAS-1074: a new-delegate request that names an existing delegate in
// existingDelegateUid / delegateUid is not that delegate (TAS-1022 binds it
// to its own id), so a national ID update of the existing delegate must not
// be written on it.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {isSelfRegistrationRequest, requestOwnerUid} = require("../lib/request_type");
const L = require("../lib/delegate_profile_edit_logic");

test("isSelfRegistrationRequest: new-delegate type names and a missing type", () => {
  for (const t of ["new_delegate", "new", "newDelegate"]) {
    assert.equal(isSelfRegistrationRequest({requestType: t}), true, t);
  }
  assert.equal(isSelfRegistrationRequest({}), true, "missing type = new_delegate (TAS-780)");
  for (const t of ["add_organization", "doc_reupload", "delete_delegate", "update_national_id", ""]) {
    assert.equal(isSelfRegistrationRequest({requestType: t}), false, t);
  }
});

test("requestOwnerUid: a new-delegate request is its own id", () => {
  assert.equal(requestOwnerUid({requestType: "new_delegate", existingDelegateUid: "old"}, "req1"), "req1");
  assert.equal(requestOwnerUid({delegateUid: "old"}, "req1"), "req1", "missing type");
  assert.equal(requestOwnerUid({requestType: "new", uid: "x"}, "req1"), "req1");
  assert.equal(requestOwnerUid({requestType: "add_organization", existingDelegateUid: "d1"}, "add1"), "d1");
  assert.equal(requestOwnerUid({requestType: "doc_reupload", delegateUid: "d1"}, "re1"), "d1");
  assert.equal(requestOwnerUid({requestType: "doc_reupload"}, "re1"), "re1");
});

const base = {requestDelegateUid: "d1", requestCompanyUID: "c1", nidRequestId: "nid1", liveExists: true};

test("classifyReviewTarget skips another person's pending new-delegate request", () => {
  for (const extra of [
    {requestType: "new_delegate", existingDelegateUid: "d1"},
    {requestType: "new", delegateUid: "d1"},
    {existingDelegateUid: "d1"}, // missing type
  ]) {
    assert.equal(L.classifyReviewTarget({
      ...base, livePath: "delegate_requests/req-other",
      liveData: {...extra, status: "pending", companyUID: "c1"},
    }), "skip", JSON.stringify(extra));
  }
});

test("classifyReviewTarget still syncs the delegate's own registration and open requests", () => {
  // Its own registration (doc id = the delegate), approved or pending.
  for (const status of ["approved", "pending"]) {
    assert.equal(L.classifyReviewTarget({
      ...base, livePath: "delegate_requests/d1",
      liveData: {requestType: "new_delegate", status, companyUID: "c1"},
    }), "open_request", status);
  }
  assert.equal(L.classifyReviewTarget({
    ...base, livePath: "delegate_requests/add1",
    liveData: {requestType: "add_organization", status: "pending", existingDelegateUid: "d1", companyUID: "c1"},
  }), "open_request");
  assert.equal(L.classifyReviewTarget({
    ...base, livePath: "delegate_requests/re1",
    liveData: {requestType: "doc_reupload", status: "pending", delegateUid: "d1", companyUID: "c1"},
  }), "open_request");
});
