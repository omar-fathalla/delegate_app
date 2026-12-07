// TAS-608: the ID-review restore keeps a web delegate the period reset
// skipped (it was pending) held until it pays.
const {test} = require("node:test");
const assert = require("node:assert/strict");

const L = require("../lib/supervisor_delegate_doc_reupload_logic");

const PATH = "organizations/o1/companies/c1/delegates/d1";
const idApproved = [{documentKey: "nationalityId", documentStatus: "approved"}];
const pendingId = (extra = {}) => ({
  uid: "d1", status: "pending", statusReason: "supervisor_id_reupload", statusVersion: 2, ...extra,
});
const ctx = (extra = {}) => ({
  path: PATH, periodCode: "2027_H1", resetSource: "app", cycleId: "cy1",
  appAddedRequest: false, paidCoverage: false, mode: "authoritative", actor: "sa", at: "2027-01-05T10:00:00Z",
  ...extra,
});

test("web delegate, app reset, authoritative: suspended with billing_cycle_reset", () => {
  const p = L.planIdReviewRestore(pendingId(), idApproved, ctx());
  assert.equal(p.status, "suspended");
  assert.equal(p.statusReason, "billing_cycle_reset");
  assert.equal(p.holdAdded, true);
  assert.equal(p.holds.billing_cycle_reset.source, "idReviewRestore");
  assert.equal(p.holds.billing_cycle_reset.periodCode, "2027_H1");
  assert.equal(p.holds.billing_cycle_reset.cycleId, "cy1");
  assert.equal(p.statusVersion, 3);
  assert.equal(p.history.from, "pending");
  assert.equal(p.history.to, "suspended");
  assert.equal(p.history.holdAdded, "billing_cycle_reset");
});

test("app reset in shadow: active with the shadow hold (the reset writes no status in shadow)", () => {
  const p = L.planIdReviewRestore(pendingId(), idApproved, ctx({mode: "shadow"}));
  assert.equal(p.status, "active");
  assert.equal(p.statusReason, null);
  assert.equal(p.holdAdded, true);
  assert.equal(p.history.derivedStatus, "suspended");
});

test("web reset (marker) in shadow: suspended with billing_cycle_reset, as the web button writes", () => {
  const p = L.planIdReviewRestore(pendingId(), idApproved, ctx({mode: "shadow", resetSource: "web", cycleId: undefined}));
  assert.equal(p.status, "suspended");
  assert.equal(p.statusReason, "billing_cycle_reset");
});

test("app delegates are never held: source app, app request, paid coverage, paid subscription", () => {
  const cases = [
    [pendingId({source: "app"}), ctx()],
    [pendingId({delegateSource: "app"}), ctx()],
    [pendingId(), ctx({appAddedRequest: true})],
    [pendingId(), ctx({paidCoverage: true})],
    [pendingId({subscription: {periodCode: "2027_H1", paymentStatus: "paid"}}), ctx()],
    [pendingId({subscription: {periodCode: "2027_H1", paymentStatus: "waived"}}), ctx()],
  ];
  for (const [d, c] of cases) {
    const p = L.planIdReviewRestore(d, idApproved, c);
    assert.equal(p.status, "active", JSON.stringify(d));
    assert.equal(p.holdAdded, false);
    assert.equal(p.statusReason, null);
  }
});

test("a subscription paid for another period does not exempt", () => {
  const d = pendingId({subscription: {periodCode: "2026_H2", paymentStatus: "paid"}});
  assert.equal(L.planIdReviewRestore(d, idApproved, ctx()).status, "suspended");
});

test("no reset in the period: active, nothing added", () => {
  const p = L.planIdReviewRestore(pendingId(), idApproved, ctx({resetSource: "", cycleId: undefined}));
  assert.equal(p.status, "active");
  assert.equal(p.holdAdded, false);
  assert.equal(p.statusVersion, 3);
});

test("an existing hold keeps the delegate suspended in authoritative (no hard-coded active)", () => {
  const d = pendingId({holds: {admin_suspend: {at: "x", by: "y", source: "setDelegateHold"}}});
  const p = L.planIdReviewRestore(d, idApproved, ctx({resetSource: ""}));
  assert.equal(p.status, "suspended");
  assert.equal(p.statusReason, "admin_suspend");
  assert.equal(p.holdAdded, false);
});

test("already held for this period's reset: suspended, the hold is not re-added", () => {
  const d = pendingId({holds: {billing_cycle_reset: {at: "x", source: "startBillingCycle", periodCode: "2027_H1"}}});
  const p = L.planIdReviewRestore(d, idApproved, ctx());
  assert.equal(p.status, "suspended");
  assert.equal(p.holdAdded, false);
});

test("no restore: rejected ID, new pending delegate, other reason", () => {
  assert.equal(L.planIdReviewRestore(pendingId(), [{documentKey: "nationalityId", documentStatus: "rejected"}], ctx()), null);
  assert.equal(L.planIdReviewRestore({uid: "d1", status: "pending"}, idApproved, ctx()), null);
  assert.equal(L.planIdReviewRestore(pendingId({status: "active"}), idApproved, ctx()), null);
});

test("a delegate of another org path is not held", () => {
  const p = L.planIdReviewRestore(pendingId(), idApproved, ctx({path: "bad/path"}));
  assert.equal(p.holdAdded, false);
  assert.equal(p.status, "active");
});

// Grok #756 point 1: held for the new period leaves the card print queue.
test("isPrinted false when held for the reset, not in shadow with an app run", () => {
  assert.equal(L.planIdReviewRestore(pendingId(), idApproved, ctx()).unprint, true);
  assert.equal(L.planIdReviewRestore(pendingId(), idApproved, ctx({mode: "shadow", resetSource: "web"})).unprint, true);
  assert.equal(L.planIdReviewRestore(pendingId(), idApproved, ctx({mode: "shadow"})).unprint, false);
  assert.equal(L.planIdReviewRestore(pendingId(), idApproved, ctx({resetSource: ""})).unprint, false);
  // Suspended for another hold only: not unprinted.
  const d = pendingId({holds: {admin_suspend: {at: "x"}}});
  assert.equal(L.planIdReviewRestore(d, idApproved, ctx({resetSource: ""})).unprint, false);
});

// Grok #756 point 2: a reset hold of a past period is stale.
const staleHold = {holds: {billing_cycle_reset: {at: "x", source: "startBillingCycle", periodCode: "2026_H2"}}};

test("a past-period reset hold + web reset in shadow: suspended, no hold written", () => {
  const p = L.planIdReviewRestore(pendingId(staleHold), idApproved, ctx({mode: "shadow", resetSource: "web", cycleId: undefined, hasAppRun: false}));
  assert.equal(p.status, "suspended");
  assert.equal(p.statusReason, "billing_cycle_reset");
  assert.equal(p.holdAdded, false);
  assert.equal(p.holdRemoved, true, "the stale hold goes, no new one is written");
  assert.equal(p.unprint, true);
});

test("a past-period reset hold in authoritative is replaced by this period's", () => {
  const p = L.planIdReviewRestore(pendingId(staleHold), idApproved, ctx());
  assert.equal(p.status, "suspended");
  assert.equal(p.holdAdded, true);
  assert.equal(p.holds.billing_cycle_reset.periodCode, "2027_H1");
});

test("a past-period reset hold with no reset now: removed in authoritative, the delegate is active", () => {
  const p = L.planIdReviewRestore(pendingId(staleHold), idApproved, ctx({resetSource: ""}));
  assert.equal(p.status, "active");
  assert.equal(p.holdRemoved, true);
  assert.equal(p.holds.billing_cycle_reset, undefined);
  const sh = L.planIdReviewRestore(pendingId(staleHold), idApproved, ctx({resetSource: "", mode: "shadow"}));
  assert.equal(sh.status, "active");
  assert.equal(sh.holdRemoved, true, "removed in shadow too: nothing else ever removes it");
});

// Grok #756 point 3: web + app reset in shadow keeps the app run's shadow hold and cycleId.
test("web and app reset in shadow: suspended, the shadow hold carries the app cycleId", () => {
  const p = L.planIdReviewRestore(pendingId(), idApproved, ctx({mode: "shadow", resetSource: "web", hasAppRun: true}));
  assert.equal(p.status, "suspended");
  assert.equal(p.holdAdded, true);
  assert.equal(p.holds.billing_cycle_reset.cycleId, "cy1");
});

// Grok #756 review 10:11: a current-period reset hold never makes an exempt delegate held.
const currentHold = {holds: {billing_cycle_reset: {at: "x", source: "startBillingCycle", periodCode: "2027_H1"}}};
test("a paid or app delegate with this period's reset hold comes back active, the hold removed", () => {
  const cases = [
    [pendingId({...currentHold, source: "app"}), ctx()],
    [pendingId(currentHold), ctx({paidCoverage: true})],
    [pendingId(currentHold), ctx({appAddedRequest: true})],
    [pendingId({...currentHold, subscription: {periodCode: "2027_H1", paymentStatus: "paid"}}), ctx()],
  ];
  for (const mode of ["authoritative", "shadow"]) {
    for (const [d, c] of cases) {
      const p = L.planIdReviewRestore(d, idApproved, {...c, mode});
      assert.equal(p.status, "active", `${mode} ${JSON.stringify(d)}`);
      assert.equal(p.holdRemoved, true);
      assert.equal(p.holds.billing_cycle_reset, undefined);
      assert.equal(p.unprint, false);
    }
  }
});
