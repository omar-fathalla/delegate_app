// TAS-1081: a new_delegate (self-registration) request is about its own doc id
// only (TAS-1022 / TAS-1074). existingDelegateUid / delegateUid on it must not
// make the duplicate check treat it as the delegate being edited, or another
// person's pending national ID / phone would pass as "the same delegate".
const test = require("node:test");
const assert = require("node:assert");
const L = require("../lib/check_delegate_duplicate_logic");

test("a new_delegate request for someone else is not the same delegate (TAS-1081)", () => {
  for (const requestType of ["new_delegate", "new", "newDelegate", undefined]) {
    const req = requestType === undefined ? {} : {requestType};
    assert.ok(
      !L.isSameDelegateRecord({...req, existingDelegateUid: "d1"}, "req-other", "d1", "request"),
      `existingDelegateUid, type ${requestType}`,
    );
    assert.ok(
      !L.isSameDelegateRecord({...req, delegateUid: "d1"}, "req-other", "d1", "request"),
      `delegateUid, type ${requestType}`,
    );
    assert.ok(
      !L.isSameDelegateRecord({...req, uid: "d1"}, "req-other", "d1", "request"),
      `uid, type ${requestType}`,
    );
    // The delegate's own registration request (its id is the delegate's uid).
    assert.ok(L.isSameDelegateRecord({...req, existingDelegateUid: "x"}, "d1", "d1", "request"));
  }
});

test("other request types still match by their delegate pointers (TAS-1081)", () => {
  for (const requestType of ["add_organization", "doc_reupload", "update_national_id"]) {
    assert.ok(L.isSameDelegateRecord({requestType, existingDelegateUid: "d1"}, "r", "d1", "request"));
    assert.ok(L.isSameDelegateRecord({requestType, delegateUid: "d1"}, "r", "d1", "request"));
    assert.ok(!L.isSameDelegateRecord({requestType, existingDelegateUid: "d2"}, "r", "d1", "request"));
  }
});

test("a delegate document (no requestType) keeps matching id, uid and pointers (TAS-1081)", () => {
  assert.ok(L.isSameDelegateRecord({uid: "d1"}, "x", "d1", "delegate"));
  assert.ok(L.isSameDelegateRecord({}, "d1", "d1", "delegate"));
  assert.ok(L.isSameDelegateRecord({existingDelegateUid: "d1"}, "x", "d1", "delegate"));
  assert.ok(L.isSameDelegateRecord({delegateUid: "d1"}, "x", "d1", "delegate"));
  assert.ok(!L.isSameDelegateRecord({uid: "d2"}, "x", "d1", "delegate"));
});

test("isExcludableDelegateRecord does not hide another person's new_delegate request (TAS-1081)", () => {
  const req = {requestType: "new_delegate", existingDelegateUid: "d1", companyUID: "c1"};
  assert.ok(!L.isExcludableDelegateRecord(req, "req-other", "d1", "c1", "request"));
  assert.ok(L.isExcludableDelegateRecord(req, "d1", "d1", "c1", "request"));
  // Delegate copies in the caller's company are still excluded.
  assert.ok(L.isExcludableDelegateRecord({uid: "d1", companyUID: "c1"}, "x", "d1", "c1", "delegate"));
});
