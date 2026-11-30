"use strict";
// TAS-447: read lists for a delegate's Storage folder come from server data.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/storage_folder_readers_logic");

test("every copy's chain and company, sorted and unique", () => {
  const r = L.computeFolderReaders([
    {organizationUID: "o2", companyUID: "coB", status: "active"},
    {organizationUID: "o1", companyUID: "coA", status: "active"},
    {organizationUID: "o1", companyUID: "coA2", status: "suspended"},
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
  const copies = Array.from({length: L.MAX_READERS + 10}, (_, i) => ({organizationUID: `o${String(i).padStart(3, "0")}`, companyUID: "c", status: "active"}));
  assert.equal(L.computeFolderReaders(copies, null).readOrganizationUIDs.length, L.MAX_READERS);
});

test("TAS-447: a delegate on all 39 chains keeps every chain (cap is 100)", () => {
  assert.equal(L.MAX_READERS, 100);
  const copies = Array.from({length: 39}, (_, i) => ({organizationUID: `o${String(i).padStart(2, "0")}`, companyUID: "c", status: "active"}));
  const r = L.computeFolderReaders(copies, null);
  assert.equal(r.readOrganizationUIDs.length, 39);
  assert.deepEqual(r.readCompanyUIDs, ["c"]);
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

test("Codex: a pending placeholder copy in another company grants nothing", () => {
  const r = L.computeFolderReaders([
    {organizationUID: "o1", companyUID: "coA", status: "active"},
    {organizationUID: "o9", companyUID: "coX", status: "pending"},
    {organizationUID: "o8", companyUID: "coY"},
  ], {organizationUID: "o1", companyUID: "coA"});
  assert.deepEqual(r.readOrganizationUIDs, ["o1"]);
  assert.deepEqual(r.readCompanyUIDs, ["coA"]);
});

test("a pending copy in the request's own company counts (normal registration)", () => {
  const r = L.computeFolderReaders([{organizationUID: "o1", companyUID: "coA", status: "Pending"}],
    {organizationUID: "o1", companyUID: "coA"});
  assert.deepEqual(r.readCompanyUIDs, ["coA"]);
});

test("approved states count without a request", () => {
  for (const status of ["active", "suspended", "inactive", "rejected"]) {
    assert.deepEqual(L.computeFolderReaders([{organizationUID: "o1", companyUID: "coA", status}], null).readCompanyUIDs, ["coA"], status);
  }
  assert.deepEqual(L.computeFolderReaders([{organizationUID: "o1", companyUID: "coA", status: "pending"}], null).readCompanyUIDs, []);
});

test("Codex: request chain follows delegateRequestReadOk (fallback only when the key is absent)", () => {
  assert.equal(L.requestChain({organizationUID: "", organizationId: "o4"}), "");
  assert.equal(L.requestChain({organizationUID: null, organizationId: "o4"}), "");
  assert.equal(L.requestChain({organizationId: "o4"}), "o4");
  assert.equal(L.requestChain({organizationUID: "o1", organizationId: "o4"}), "o1");
});
