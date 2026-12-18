/**
 * TAS-540: onDelegateLinkDeleted search helpers (pure).
 *   cd functions && npm run build && node --test test/delegate_link_lookup_logic.test.js
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/delegate_link_lookup_logic");

test("identityLookups: every phone and national ID field of the deleted doc, on the indexed fields", () => {
  const out = L.identityLookups({
    phone: " 01011112222 ", mobile: "01033334444", nationalID: "29001011111222", idNumber: "29001011111222",
  });
  const has = (field, value) => out.some((l) => l.field === field && l.value === value);
  for (const f of ["phoneNumber", "phone"]) {
    assert.ok(has(f, "01011112222"), f);
    assert.ok(has(f, "01033334444"), f);
  }
  for (const f of ["nationalityID", "nationalityId", "nationalId", "nationalID", "national_id", "idNumber"]) {
    assert.ok(has(f, "29001011111222"), f);
  }
  // Same value in two fields is searched once per field.
  assert.equal(out.filter((l) => l.value === "29001011111222").length, 6);
  // No query on fields that have no collection-group index.
  assert.ok(!out.some((l) => l.field === "mobile" || l.field === "mobileNumber"));
  assert.equal(out.length, 2 * 2 + 6);
});

test("identityLookups: a ghost (no phone, no national ID) gives nothing; blanks are skipped", () => {
  assert.deepEqual(L.identityLookups({boundDeviceId: "x", phone: "  ", nationalId: null}), []);
  assert.deepEqual(L.identityLookups({}), []);
});

test("sameIdCopyPaths: full company path, organizations/ only, the deleted path left out", () => {
  const paths = L.sameIdCopyPaths([
    "organizations/o1/companies/c1",
    "organizations/o1/companies/c2",
    "organizations/o2/companies/c1",
    "companies/c9", // legacy top-level company: not a copy location
    "foo/o1/companies/c3",
    "organizations/o1/companies/c1", // duplicate
  ], "d1", "organizations/o1/companies/c2/delegates/d1");
  assert.deepEqual(paths.sort(), [
    "organizations/o1/companies/c1/delegates/d1",
    "organizations/o2/companies/c1/delegates/d1",
  ]);
  // Not the company id alone (allCompanyUids style): o2/c1 and o1/c1 are two places.
  assert.equal(paths.length, 2);
  assert.deepEqual(L.sameIdCopyPaths(["organizations/o1/companies/c1"], "a/b", ""), []);
  assert.deepEqual(L.sameIdCopyPaths(["organizations/o1/companies/c1"], "", ""), []);
});
