// TAS-1189: a «الشركات العامة» delegate (baseChainExcluded) never gets a copy
// in the base chain, from the auto-link or from the approval.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const B = require("../lib/base_chain");
const A = require("../lib/approve_delegate_documents_logic");
const L = require("../lib/company_chain_autolink_logic");
const P = require("../lib/paymob_auto_approve_logic");

const BASE = "base";
// Prod shape: every chain is free, so freeChains alone cannot name the base.
const chains = ["base", "a", "b"].map((id) => ({id, name: `chain ${id}`}));
const cov = (o = {}) => ({
  free: true, periodCode: "2027_H1", covered: new Set(["u1"]), inGrace: false,
  previousPeriodCode: "2026_H2", previousCovered: new Set(),
  freeChains: new Set(["base", "a", "b"]), baseChain: BASE, ...o,
});
const copy = (orgId, data = {}) => ({orgId, data: {uid: "u1", status: "active", organizationName: `chain ${orgId}`, ...data}});

test("base chain: the explicit id wins, else the first free chain", () => {
  assert.equal(B.baseChainIdFromConfig({baseChainOrgUid: " x ", freeChainOrgUids: ["a"]}), "x");
  assert.equal(B.baseChainIdFromConfig({freeChainOrgUids: ["", "a", "b"]}), "a");
  assert.equal(B.baseChainIdFromConfig({freeChainOrgUids: "a"}), "");
  assert.equal(B.baseChainIdFromConfig(null), "");
});

test("auto-link skips the base chain for an excluded delegate and links the rest", () => {
  const p = L.planDelegate("u1", [copy("a", {baseChainExcluded: true})], null, chains, cov());
  assert.deepEqual(p.create, ["b"]);
  assert.deepEqual(p.allNames.sort(), ["chain a", "chain b"]);
});

test("one marked copy is enough, whichever copy carries it", () => {
  const p = L.planDelegate("u1", [copy("a"), copy("b", {baseChainExcluded: true})], null, chains, cov());
  assert.deepEqual(p.create, []);
});

test("without the mark (old delegates) the base chain is linked as before", () => {
  assert.deepEqual(L.planDelegate("u1", [copy("a")], null, chains, cov()).create, ["base", "b"]);
  assert.deepEqual(L.planDelegate("u1", [copy("a", {baseChainExcluded: "true"})], null, chains, cov()).create, ["base", "b"]);
});

test("an excluded delegate accepted later in the base chain keeps that copy", () => {
  const p = L.planDelegate("u1", [copy("base"), copy("a", {baseChainExcluded: true})], null, chains, cov());
  assert.deepEqual(p.create, ["b"]);
  assert.ok(p.allNames.includes("chain base"));
});

test("a new auto-linked copy keeps the mark", () => {
  const source = copy("a", {baseChainExcluded: true});
  assert.equal(L.buildAutoLinkedCopy({source, chain: chains[2], allNames: []}).baseChainExcluded, true);
  assert.equal("baseChainExcluded" in L.buildAutoLinkedCopy({source: copy("a"), chain: chains[2], allNames: []}), false);
});

test("approval: the supervisor's own chain is refused for an excluded request", () => {
  const req = (o = {}) => ({requestType: "new_delegate", organizationUID: "a", organizationUIDs: ["a"], ...o});
  assert.equal(A.orgAllowed(BASE, req({baseChainExcluded: true}), BASE), false);
  assert.equal(A.orgAllowed("a", req({baseChainExcluded: true}), BASE), true);
  // Requests without the mark: as before.
  assert.equal(A.orgAllowed(BASE, req(), BASE), true);
  assert.equal(B.supervisorChainAllowed(req(), ""), false);
});

test("the server approval writes the mark on the delegate doc", () => {
  const opts = {now: new Date("2027-01-01T10:00:00Z"), reviewerName: "x"};
  const full = (o) => P.fullDelegateData({fullName: "f", organizationName: "chain a", ...o}, "r1", "a", "chain a", opts);
  assert.equal(full({baseChainExcluded: true}).baseChainExcluded, true);
  assert.equal(P.callableFollowUpFields(full({baseChainExcluded: true})).baseChainExcluded, true);
  assert.equal("baseChainExcluded" in full({}), false);
});
