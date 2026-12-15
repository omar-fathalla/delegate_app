// TAS-1024: after a phone change, a custom-token session keeps the old
// phones claim. The callables look the docs up by the stored claims too,
// and the confirm can hand the app a fresh custom token.
const {describe, test} = require("node:test");
const assert = require("node:assert/strict");
const {lookupPhones, ownDocs, nextClaims, siblingAuthUids, siblingClaims} =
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

describe("sibling uid (TAS-1030)", () => {
  const {delegateAuthUids} = require("../lib/delegate_login_logic");
  test("the other uid of the same delegate doc", () => {
    const [legacy, dlg] = delegateAuthUids("d1");
    assert.deepEqual(siblingAuthUids(legacy, ["d1"]), [dlg]);
    assert.deepEqual(siblingAuthUids(dlg, ["d1", "d1"]), [legacy]);
    assert.deepEqual(siblingAuthUids("x", []), []);
  });
  test("every chain copy's uids, never the caller (Grok note 1)", () => {
    const [l1, g1] = delegateAuthUids("d1");
    const [l2, g2] = delegateAuthUids("d2");
    assert.deepEqual(siblingAuthUids(g1, ["d1", "d2"]).sort(), [l1, l2, g2].sort());
  });
  test("a delegate sibling gets the new phones, nothing else changes", () => {
    const next = siblingClaims({role: "delegate", delegateId: "d1", deviceId: "dev2", phones: ["01000092800"]}, "01000092802");
    assert.equal(next.deviceId, "dev2");
    assert.ok(next.phones.includes("01000092802"));
    assert.ok(!next.phones.includes("01000092800"));
  });
  test("a non-delegate account is left alone", () => {
    assert.equal(siblingClaims({role: "admin"}, "01000092802"), null);
    assert.equal(siblingClaims({}, "01000092802"), null);
  });
});
