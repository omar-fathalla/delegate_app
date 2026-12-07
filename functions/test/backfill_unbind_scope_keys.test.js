// TAS-738: old device_unbind_requests get scopeKeys from their own chain /
// company plus the delegate's memberships.
const test = require("node:test");
const assert = require("node:assert/strict");
const {keysForRequest} = require("../scripts/backfill-unbind-scope-keys");

test("keysForRequest merges the request with the delegate's memberships", () => {
  const byDelegate = new Map([["d1", {orgIds: ["o1", "o2"], companyIds: ["c1", "c2"]}]]);
  assert.deepEqual(
    keysForRequest({delegateUid: "d1", organizationUID: "o2", companyUID: "c2"}, byDelegate),
    ["co:c1", "co:c2", "org:o1", "org:o2"]);
});

test("keysForRequest without a membership keeps the request's own scope", () => {
  assert.deepEqual(keysForRequest({delegateUid: "x", organizationId: "o9", companyId: "c9"}, new Map()),
    ["co:c9", "org:o9"]);
  assert.deepEqual(keysForRequest({delegateUid: "x"}, new Map()), []);
});
