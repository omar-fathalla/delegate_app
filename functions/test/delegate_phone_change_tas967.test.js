// TAS-967: a confirm that failed after the new number was proven may finish
// past the 15 min TTL, unless staff changed the number meanwhile.
const {describe, test} = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/delegate_phone_change_logic");

const pending = {newPhone: "01000000002", status: "pending", expiresAtMs: 2000, oldPhone: "01000000001"};
const ok = {pending, authPhoneE164: "+201000000002", nowMs: 1000, otherDelegateWithPhone: false, staffWithPhone: false};

describe("decideConfirm past the TTL (TAS-967)", () => {
  test("Auth already holds the new number: finishes", () =>
    assert.deepEqual(L.decideConfirm({...ok, nowMs: 2000 + 60 * 60 * 1000}), {ok: true, newPhone: "01000000002"}));
  test("Auth still on the old number: expired", () =>
    assert.equal(L.decideConfirm({...ok, nowMs: 3000, authPhoneE164: "+201000000001"}).reason, "expired"));
  test("past the resume window: expired", () =>
    assert.equal(L.decideConfirm({...ok, nowMs: 2001 + L.PHONE_CHANGE_RESUME_MS}).reason, "expired"));
  test("old request without oldPhone keeps the TTL", () =>
    assert.equal(L.decideConfirm({...ok, nowMs: 3000, pending: {...pending, oldPhone: ""}}).reason, "expired"));
  test("inside the TTL nothing changes", () =>
    assert.equal(L.decideConfirm({...ok, authPhoneE164: "+201000000001"}).reason, "phone_not_verified"));
});

describe("withinConfirmWindow (probe path)", () => {
  test("probe_verified past the TTL", () => assert.equal(L.withinConfirmWindow(pending, 5000, true), true));
  test("token not checked yet past the TTL", () => assert.equal(L.withinConfirmWindow(pending, 5000, false), false));
});

describe("profileChangedSince (Grok note 2)", () => {
  test("copies on the old number: unchanged", () =>
    assert.equal(L.profileChangedSince(pending, ["01000000001", "+201000000001"]), false));
  test("a copy already on the new number (retry): unchanged", () =>
    assert.equal(L.profileChangedSince(pending, ["01000000002", "01000000001"]), false));
  test("staff moved it to another number: changed", () =>
    assert.equal(L.profileChangedSince(pending, ["01000000009"]), true));
  test("old request without oldPhone or no request: never", () => {
    assert.equal(L.profileChangedSince({...pending, oldPhone: ""}, ["01000000009"]), false);
    assert.equal(L.profileChangedSince(null, ["01000000009"]), false);
  });
});
