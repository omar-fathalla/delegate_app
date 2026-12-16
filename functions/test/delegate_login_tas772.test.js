// TAS-772 (part a): a live profile that is pending because a supervisor
// replaced the ID card (statusReason supervisor_id_reupload) blocks sign-in
// on every profile of the person (one card per person), even when another
// profile (an autoLink copy) is still active.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/delegate_login_logic");

function cand(over) {
  return {
    id: "d1",
    status: "active",
    companyId: "c1",
    orgId: "o1",
    createdAtMillis: 1,
    hasIdentity: true,
    nationalIdMatches: true,
    phoneMatchesLogin: true,
    ...over,
  };
}

const REVIEW = {status: "pending", statusReason: "supervisor_id_reupload"};

test("ID under review + active autoLink copy on the same phone: inactive with idReview", () => {
  const decision = L.evaluateCandidates([
    cand({orgId: "o-main", companyId: "c1"}),
    cand({orgId: "o-hr", companyId: "c1", ...REVIEW}),
  ]);
  assert.equal(decision.outcome, "inactive");
  assert.equal(decision.idReview, true);
  assert.equal(decision.inactiveReason, "pending_review");
});

test("ID under review on a profile found by national ID on another phone: refused, no reason", () => {
  const decision = L.evaluateCandidates([
    cand({orgId: "o-main"}),
    cand({orgId: "o-hr", phoneMatchesLogin: false, ...REVIEW}),
  ]);
  assert.equal(decision.outcome, "inactive");
  assert.equal(decision.idReview, undefined);
  assert.equal(decision.inactiveReason, "other");
});

test("after the admin approves the card: ok with both profiles", () => {
  const decision = L.evaluateCandidates([
    cand({id: "d1", orgId: "o-main"}),
    cand({id: "d1", orgId: "o-hr", createdAtMillis: 2}),
  ]);
  assert.equal(decision.outcome, "ok");
  assert.equal(decision.primary.orgId, "o-main");
  // Both copies sign in (ids are not de-duplicated here; out of scope).
  assert.equal(decision.ids.length, 2);
  assert.ok(decision.ids.every((id) => id === "d1"));
});

test("ID under review on another phone, rejected profile on the login phone: the login phone's reason", () => {
  const decision = L.evaluateCandidates([
    cand({id: "a", status: "rejected"}),
    cand({id: "b", companyId: "c2", phoneMatchesLogin: false, ...REVIEW}),
  ]);
  assert.equal(decision.outcome, "inactive");
  assert.equal(decision.idReview, undefined);
  assert.equal(decision.inactiveReason, "rejected");
});

test("no live profile on the login phone: still wrong_phone (TAS-682), the review is not revealed", () => {
  const decision = L.evaluateCandidates([
    cand({id: "a", phoneMatchesLogin: false}),
    cand({id: "b", companyId: "c2", phoneMatchesLogin: false, ...REVIEW}),
  ]);
  assert.deepEqual(decision, {outcome: "wrong_phone"});
  const onlyReview = L.evaluateCandidates([
    cand({id: "b", phoneMatchesLogin: false, ...REVIEW}),
  ]);
  assert.deepEqual(onlyReview, {outcome: "inactive", inactiveReason: "other"});
});

test("pending without the reupload reason (new registration) next to an active profile still signs in", () => {
  for (const statusReason of [undefined, "", "create"]) {
    const decision = L.evaluateCandidates([
      cand({id: "a"}),
      cand({id: "b", status: "pending", statusReason, companyId: "c2"}),
    ]);
    assert.equal(decision.outcome, "ok", String(statusReason));
    assert.deepEqual(decision.ids, ["a"]);
  }
});

test("a deleted profile that still carries the reupload reason has no effect", () => {
  const decision = L.evaluateCandidates([
    cand({id: "a"}),
    cand({id: "b", status: "deleted", statusReason: "supervisor_id_reupload", companyId: "c2"}),
  ]);
  assert.equal(decision.outcome, "ok");
  assert.deepEqual(decision.ids, ["a"]);
});

test("a suspended profile still wins over the ID review (global block first)", () => {
  const decision = L.evaluateCandidates([
    cand({id: "a", status: "suspended", statusReason: "admin_suspend"}),
    cand({id: "b", companyId: "c2", ...REVIEW}),
  ]);
  assert.equal(decision.outcome, "inactive");
  assert.equal(decision.idReview, undefined);
  assert.equal(decision.inactiveReason, "admin_suspend");
});

test("claims backfill: a delegate with an ID under review and an active autoLink copy is skipped", () => {
  const ID = "AbCdEfGhIjKlMnOpQ772";
  const person = {phoneNumber: "01500000772", nationalityID: "29001010100772", uid: ID};
  const index = L.indexDelegateDocs([
    {
      path: `organizations/OrgMain/companies/CoAlpha/delegates/${ID}`,
      id: ID,
      data: {...person, status: "active", createdAt: new Date(2026, 0, 1)},
    },
    {
      path: `organizations/OrgHr/companies/CoAlpha/delegates/${ID}`,
      id: ID,
      data: {...person, status: "pending", statusReason: "supervisor_id_reupload", createdAt: new Date(2026, 0, 2)},
    },
  ]);
  const plan = L.planDelegateClaimsBackfill({uid: ID, claims: {}, isStaff: false, index});
  assert.equal(plan.action, "skip");
  assert.equal(plan.reason, "login_inactive");
});
