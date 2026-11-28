"use strict";
// TAS-447: read lists for a delegate's Storage folder come from server data.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/storage_folder_readers_logic");

test("every copy's chain and company, sorted and unique", () => {
  const r = L.computeFolderReaders([
    {organizationUID: "o2", companyUID: "coB"},
    {organizationUID: "o1", companyUID: "coA"},
    {organizationUID: "o1", companyUID: "coA2"},
  ], null);
  assert.deepEqual(r, {readOrganizationUIDs: ["o1", "o2"], readCompanyUIDs: ["coA", "coA2", "coB"],
    requestOrganizationUIDs: []});
});

test("the request adds its own chain only, in a separate list", () => {
  const r = L.computeFolderReaders([], {organizationUID: "o1", organizationUIDs: ["o3"], companyUID: "coA"});
  assert.deepEqual(r, {readOrganizationUIDs: [], readCompanyUIDs: [], requestOrganizationUIDs: ["o1"]});
});

test("a free chain's request does not grant its admin (delegateRequestReadOk)", () => {
  const r = L.computeFolderReaders([], {organizationUID: "base"}, ["base"]);
  assert.deepEqual(r.requestOrganizationUIDs, []);
});

test("junk values are dropped (non-strings, empty, slashes)", () => {
  const r = L.computeFolderReaders([{organizationUID: "", companyUID: "a/b"}], {organizationUID: 5});
  assert.deepEqual(r, {readOrganizationUIDs: [], readCompanyUIDs: [], requestOrganizationUIDs: []});
});

test("lists are capped", () => {
  const copies = Array.from({length: 30}, (_, i) => ({organizationUID: `o${String(i).padStart(2, "0")}`, companyUID: "c"}));
  assert.equal(L.computeFolderReaders(copies, null).readOrganizationUIDs.length, L.MAX_READERS);
});

test("copyFromPath reads nested delegate paths only", () => {
  assert.deepEqual(L.copyFromPath("organizations/o1/companies/coA/delegates/d1"), {organizationUID: "o1", companyUID: "coA"});
  assert.equal(L.copyFromPath("delegates/d1"), null);
  assert.equal(L.copyFromPath("branches/b1/delegates/d1"), null);
});

test("sameReaders skips an unchanged write", () => {
  const next = {readOrganizationUIDs: ["o1"], readCompanyUIDs: ["coA"], requestOrganizationUIDs: []};
  assert.equal(L.sameReaders({...next, companyUID: "coA"}, next), true);
  assert.equal(L.sameReaders({readOrganizationUIDs: ["o1"], readCompanyUIDs: ["coA"]}, next), false);
  assert.equal(L.sameReaders(undefined, next), false);
});

test("an older request with organizationId only (delegateRequestReadOk fallback)", () => {
  assert.deepEqual(L.computeFolderReaders([], {organizationId: "o4"}).requestOrganizationUIDs, ["o4"]);
  assert.deepEqual(L.computeFolderReaders([], {organizationUID: "o1", organizationId: "o4"}).requestOrganizationUIDs, ["o1"]);
});
