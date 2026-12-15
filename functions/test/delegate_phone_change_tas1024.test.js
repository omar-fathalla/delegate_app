// TAS-1024: after a phone change, a custom-token session keeps the old
// phones claim. The callables look the docs up by the stored claims too,
// and the confirm can hand the app a fresh custom token.
const {describe, test} = require("node:test");
const assert = require("node:assert/strict");
const {lookupPhones, sessionClaims, ownDocs, nextClaims} =
  require("../lib/delegate_phone_change_logic");

const oldToken = {role: "delegate", delegateId: "d1", delegateIds: ["d1", "d2"], phones: ["01000092800", "+201000092800"]};
const stored = nextClaims({...oldToken, deviceId: "dev1"}, "01000092802");

describe("lookupPhones", () => {
  test("old token phones plus the stored new ones", () => {
    const phones = lookupPhones(oldToken, stored);
    assert.ok(phones.includes("01000092800"));
    assert.ok(phones.includes("01000092802"));
    assert.equal(new Set(phones).size, phones.length);
  });
  test("no stored claims keeps the token phones", () => {
    assert.deepEqual(lookupPhones(oldToken, {}), ["01000092800", "+201000092800"]);
  });
  test("ignores non-string and empty values", () => {
    assert.deepEqual(lookupPhones({phones: ["010", 5, ""]}, {phones: "x"}), ["010"]);
  });
});

describe("ownDocs with docs found by the stored phones", () => {
  const found = [
    {path: "organizations/o/companies/c/delegates/d1", id: "d1", phone: "01000092802", nationalId: "1"},
    {path: "organizations/o2/companies/c2/delegates/d2", id: "d2", phone: "01000092802", nationalId: "1"},
    // Someone else who now holds a number the stored claims list.
    {path: "organizations/o/companies/c/delegates/x9", id: "x9", phone: "01000092802", nationalId: "2"},
  ];
  test("keeps only the token's delegate ids", () => {
    assert.deepEqual(ownDocs("dlg_d1", oldToken, found).map((d) => d.id), ["d1", "d2"]);
  });
});

describe("sessionClaims", () => {
  test("carries the new phones and the session claims", () => {
    const c = sessionClaims(stored);
    assert.equal(c.role, "delegate");
    assert.deepEqual(c.delegateIds, ["d1", "d2"]);
    assert.equal(c.deviceId, "dev1");
    assert.ok(c.phones.includes("01000092802"));
    assert.ok(!c.phones.includes("01000092800"));
  });
  test("drops claims Firebase refuses in a custom token", () => {
    const c = sessionClaims({role: "delegate", firebase: {}, iss: "x", auth_time: 1, sub: "u"});
    assert.deepEqual(c, {role: "delegate"});
  });
  test("keeps otp_verified after an OTP-required session", () => {
    const c = sessionClaims(nextClaims({role: "delegate", otp_required: true, otp_verified: false}, "01000092802"));
    assert.equal(c.otp_verified, true);
  });
});
