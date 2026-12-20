// TAS-541 (TAS-1006): the phone change audit names the delegate doc id
// (callerDelegateId), not the Auth uid that a dlg_ session carries.
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {callerDelegateId} = require("../lib/caller_delegate_id");

test("audit record uses callerDelegateId and keeps the Auth uid apart", () => {
  const src = fs.readFileSync(path.join(__dirname, "../src/delegate_phone_change.ts"), "utf8");
  const audit = src.slice(src.indexOf('type: "delegate_phone_change_otp"'));
  assert.match(audit.slice(0, 400), /delegateUid: callerDelegateId\(uid, token\)/);
  assert.match(audit.slice(0, 400), /authUid: uid/);
});

test("callerDelegateId gives the doc id for a dlg_ delegate token", () => {
  assert.equal(callerDelegateId("dlg_abc", {role: "delegate", delegateId: "d1"}), "d1");
  assert.equal(callerDelegateId("d1", {role: "delegate"}), "d1");
});
