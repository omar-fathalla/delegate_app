// TAS-938: rebuilding delegate_memberships after a link doc is deleted.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/delegate_membership_refresh_logic");

const p = (org, co, id) => `organizations/${org}/companies/${co}/delegates/${id}`;
const live = {phoneNumber: "01000000000", nationalId: "29001010101010", status: "active"};
const doc = (org, co, id, data = live) => ({path: p(org, co, id), id, data});

test("non-primary id B deleted, primary A live: B and its chain drop out", () => {
  const stored = {delegateIds: ["A", "B"], orgIds: ["o1", "o2"], companyIds: ["c1", "c2"]};
  const next = L.rebuildMembership(stored, [doc("o1", "c1", "A"), doc("o2", "c2", "B")], p("o2", "c2", "B"));
  assert.deepEqual(next, {delegateIds: ["A"], orgIds: ["o1"], companyIds: ["c1"]});
});

test("same id in two chains, one copy deleted: only that chain drops out", () => {
  const stored = {delegateIds: ["A"], orgIds: ["o1", "o2"], companyIds: ["c1", "c2"]};
  const next = L.rebuildMembership(stored, [doc("o1", "c1", "A"), doc("o2", "c2", "A")], p("o2", "c2", "A"));
  assert.deepEqual(next, {delegateIds: ["A"], orgIds: ["o1"], companyIds: ["c1"]});
});

test("another live profile in the same chain keeps the chain (no subtraction)", () => {
  const stored = {delegateIds: ["A", "B"], orgIds: ["o1"], companyIds: ["c1", "c2"]};
  const next = L.rebuildMembership(stored, [doc("o1", "c1", "A"), doc("o1", "c2", "B"), doc("o1", "c1", "B")],
    p("o1", "c1", "B"));
  assert.deepEqual(next, {delegateIds: ["A", "B"], orgIds: ["o1"], companyIds: ["c1", "c2"]});
});

test("primary deleted with nothing left: null (the doc is deleted)", () => {
  const stored = {delegateIds: ["A"], orgIds: ["o1"], companyIds: ["c1"]};
  assert.equal(L.rebuildMembership(stored, [doc("o1", "c1", "A")], p("o1", "c1", "A")), null);
});

test("deleted-status and identity-less docs are not live; ids outside the membership are ignored", () => {
  const stored = {delegateIds: ["A", "B"], orgIds: ["o1"], companyIds: ["c1"]};
  const next = L.rebuildMembership(stored, [
    doc("o1", "c1", "A"),
    doc("o1", "c1", "B", {...live, status: "deleted"}),
    doc("o1", "c1", "Z"),
    {path: p("o9", "c9", "A"), id: "A", data: {status: "active"}},
  ], "x");
  assert.deepEqual(next, {delegateIds: ["A"], orgIds: ["o1"], companyIds: ["c1"]});
});

test("candidate paths: chain x company x id, capped", () => {
  const m = {delegateIds: ["A", "B"], orgIds: ["o1"], companyIds: ["c1", "c2"]};
  assert.deepEqual(L.membershipCandidatePaths(m), [p("o1", "c1", "A"), p("o1", "c1", "B"), p("o1", "c2", "A"), p("o1", "c2", "B")]);
  assert.equal(L.membershipCandidatePaths(m, 3).length, 3);
});

test("readMembershipLists cleans and sorts; sameMembership compares lists", () => {
  const a = L.readMembershipLists({delegateIds: ["B", " A ", "", 3, "A"], orgIds: ["o1"], companyIds: null});
  assert.deepEqual(a, {delegateIds: ["A", "B"], orgIds: ["o1"], companyIds: []});
  assert.equal(L.sameMembership(a, {delegateIds: ["A", "B"], orgIds: ["o1"], companyIds: []}), true);
  assert.equal(L.sameMembership(a, {delegateIds: ["A"], orgIds: ["o1"], companyIds: []}), false);
});

test("scopeOfLinkPath only accepts delegate link paths", () => {
  assert.deepEqual(L.scopeOfLinkPath(p("o1", "c1", "A")), {orgId: "o1", companyId: "c1"});
  assert.equal(L.scopeOfLinkPath("users/A"), null);
  assert.equal(L.scopeOfLinkPath("organizations/o1/companies/c1/requests/A"), null);
});

test("pickNewestMembership takes the newest updatedAt (old primary loses)", () => {
  const out = L.pickNewestMembership([{id: "old", updatedAtMs: 10}, {id: "new", updatedAtMs: 20}, {id: "none", updatedAtMs: 0}]);
  assert.equal(out.id, "new");
  assert.equal(L.pickNewestMembership([]), null);
});

// TAS-938 (Grok 20 Dec): review fixes.
test("(أ) note 1: every live link of the remaining ids is asked to sign in again, not only the primary's", () => {
  // A (primary) in o1, B (another id) in o2, C deleted in o3. The app may be open on B.
  const next = {delegateIds: ["A", "B"], orgIds: ["o1", "o2"], companyIds: ["c1", "c2"]};
  const docs = [doc("o1", "c1", "A"), doc("o2", "c2", "B"), doc("o3", "c3", "C"),
    doc("o2", "c2", "X"), doc("o1", "c2", "B", {status: "deleted", phoneNumber: "1"})];
  assert.deepEqual(L.reloginPaths(next, docs, p("o3", "c3", "C")), [p("o1", "c1", "A"), p("o2", "c2", "B")]);
});

test("note 3: the span of candidate paths shows when the 300 cap cuts", () => {
  const m = {delegateIds: ["A"], orgIds: Array.from({length: 18}, (_, i) => `o${i}`),
    companyIds: Array.from({length: 18}, (_, i) => `c${i}`)};
  assert.equal(L.membershipCandidateCount(m), 324);
  assert.equal(L.membershipCandidatePaths(m).length, 300);
});

test("(ج) note 2-b: the newest sign-in wins even when the request names the old primary", () => {
  const oldPrimary = {data: {delegateIds: ["A", "B"], orgIds: ["o1", "o3"]}, updatedAtMs: 1000};
  const newPrimary = {data: {delegateIds: ["A", "B"], orgIds: ["o1", "o3", "o4"]}, updatedAtMs: 5000};
  assert.equal(L.pickNewestMembership([newPrimary, oldPrimary]), newPrimary);
  assert.equal(L.pickNewestMembership([oldPrimary, newPrimary]), newPrimary);
});
