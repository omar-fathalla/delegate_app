const test = require("node:test");
const assert = require("node:assert/strict");
const H = require("../lib/holds");

const at = "2026-11-11T04:00:00.000Z";

test("deriveStatus: pending and rejected stay, approved reads as active", () => {
  assert.equal(H.deriveStatus("pending", {}), "pending");
  assert.equal(H.deriveStatus("rejected", {[H.HOLD_ADMIN_SUSPEND]: {at}}), "rejected");
  assert.equal(H.deriveStatus("approved", {}), "active");
  assert.equal(H.deriveStatus("active", {}), "active");
  assert.equal(H.deriveStatus("active", {[H.HOLD_SUBSCRIPTION_EXPIRED]: {at}}), "suspended");
  assert.equal(H.deriveStatus("Approved", {}), "active");
});

test("statusReason priority: admin_suspend > subscription_expired > billing_cycle_reset", () => {
  const holds = {
    [H.HOLD_BILLING_CYCLE_RESET]: {at},
    [H.HOLD_SUBSCRIPTION_EXPIRED]: {at},
    [H.HOLD_ADMIN_SUSPEND]: {at},
  };
  assert.equal(H.statusReasonFromHolds(holds), H.HOLD_ADMIN_SUSPEND);
  const withoutAdmin = {...holds};
  delete withoutAdmin[H.HOLD_ADMIN_SUSPEND];
  assert.equal(H.statusReasonFromHolds(withoutAdmin), H.HOLD_SUBSCRIPTION_EXPIRED);
  assert.equal(H.statusReasonFromHolds({[H.HOLD_BILLING_CYCLE_RESET]: {at}}), H.HOLD_BILLING_CYCLE_RESET);
  assert.equal(H.statusReasonFromHolds({}), null);
});

test("holdsMode defaults to shadow unless HOLDS_AUTHORITY_MODE=authoritative", () => {
  assert.equal(H.holdsMode({}), "shadow");
  assert.equal(H.holdsMode({HOLDS_AUTHORITY_MODE: "shadow"}), "shadow");
  assert.equal(H.holdsMode({HOLDS_AUTHORITY_MODE: "nope"}), "shadow");
  assert.equal(H.holdsMode({HOLDS_AUTHORITY_MODE: "Authoritative"}), "shadow");
  assert.equal(H.holdsMode({HOLDS_AUTHORITY_MODE: "authoritative"}), "authoritative");
});

test("authorityStatusFields writes status only in authoritative; rollback is one step", () => {
  const derived = "suspended";
  const reason = H.HOLD_ADMIN_SUSPEND;
  assert.equal(H.authorityStatusFields("shadow", derived, reason), null);
  assert.equal(H.authorityStatusFields("nope", derived, reason), null);
  assert.equal(H.authorityStatusFields("", derived, reason), null);
  assert.equal(H.authorityStatusFields(H.holdsMode({}), derived, reason), null);
  assert.deepEqual(
    H.authorityStatusFields("authoritative", derived, reason),
    {status: "suspended", statusReason: reason},
  );
  assert.deepEqual(
    H.authorityStatusFields("authoritative", "active", null),
    {status: "active", statusReason: null},
  );
  // One-step rollback: after a flip, any non-authoritative env is shadow again.
  const flipped = H.holdsMode({HOLDS_AUTHORITY_MODE: "authoritative"});
  assert.equal(flipped, "authoritative");
  assert.ok(H.authorityStatusFields(flipped, derived, reason));
  const rolled = H.holdsMode({HOLDS_AUTHORITY_MODE: "shadow"});
  assert.equal(rolled, "shadow");
  assert.equal(H.authorityStatusFields(rolled, derived, reason), null);
  const unset = H.holdsMode({});
  assert.equal(unset, "shadow");
  assert.equal(H.authorityStatusFields(unset, derived, reason), null);
});

test("planHoldChange in shadow does not change derived vs current status write", () => {
  const plan = H.planHoldChange({
    data: {status: "active", holds: {}, statusVersion: 1},
    op: "add",
    hold: H.HOLD_ADMIN_SUSPEND,
    actor: "sa1",
    mode: "shadow",
    at,
    note: "test",
  });
  assert.equal(plan.ok, true);
  assert.equal(plan.unchanged, undefined);
  assert.equal(plan.mode, "shadow");
  assert.equal(plan.derivedStatus, "suspended");
  assert.equal(plan.statusVersion, 2);
  assert.equal(plan.history.to, "active"); // shadow keeps current status in history.to
  assert.equal(plan.history.derivedStatus, "suspended");
  assert.equal(plan.history.holdAdded, H.HOLD_ADMIN_SUSPEND);
  assert.ok(plan.nextHolds.admin_suspend);
});

test("planHoldChange authoritative records the derived status as to", () => {
  const plan = H.planHoldChange({
    data: {status: "active"},
    op: "add",
    hold: H.HOLD_SUBSCRIPTION_EXPIRED,
    actor: "job",
    mode: "authoritative",
    at,
  });
  assert.equal(plan.history.to, "suspended");
  assert.equal(plan.derivedStatus, "suspended");
});

test("planHoldChange is idempotent when the hold is already present", () => {
  const plan = H.planHoldChange({
    data: {
      status: "suspended",
      statusVersion: 3,
      holds: {[H.HOLD_ADMIN_SUSPEND]: {at, by: "sa1"}},
    },
    op: "add",
    hold: H.HOLD_ADMIN_SUSPEND,
    actor: "sa1",
    mode: "shadow",
    at,
  });
  assert.equal(plan.ok, true);
  assert.equal(plan.unchanged, true);
  assert.equal(plan.statusVersion, 3);
});

test("planHoldChange refuses pending and rejected", () => {
  const pending = H.planHoldChange({
    data: {status: "pending"}, op: "add", hold: H.HOLD_ADMIN_SUSPEND,
    actor: "sa", mode: "shadow", at,
  });
  assert.equal(pending.ok, false);
  assert.equal(pending.reason, "status_not_actionable");
  const rejected = H.planHoldChange({
    data: {status: "rejected"}, op: "remove", hold: H.HOLD_ADMIN_SUSPEND,
    actor: "sa", mode: "shadow", at,
  });
  assert.equal(rejected.ok, false);
});

test("removing the last hold derives active; stacked holds stay suspended", () => {
  const stacked = {
    [H.HOLD_ADMIN_SUSPEND]: {at},
    [H.HOLD_SUBSCRIPTION_EXPIRED]: {at},
  };
  const afterAdmin = H.planHoldChange({
    data: {status: "suspended", holds: stacked, statusVersion: 1},
    op: "remove", hold: H.HOLD_ADMIN_SUSPEND, actor: "sa", mode: "shadow", at,
  });
  assert.equal(afterAdmin.derivedStatus, "suspended");
  assert.ok(afterAdmin.nextHolds.subscription_expired);
  const last = H.planHoldChange({
    data: {status: "suspended", holds: afterAdmin.nextHolds, statusVersion: 2},
    op: "remove", hold: H.HOLD_SUBSCRIPTION_EXPIRED, actor: "pay", mode: "shadow", at,
  });
  assert.equal(last.derivedStatus, "active");
  assert.equal(H.hasAnyHold(last.nextHolds), false);
});

test("decideSetDelegateHold: super / org / company scope and fail-closed company", () => {
  const target = {orgId: "o1", companyId: "c1"};
  const superAdmin = {uid: "s", role: "super-admin"};
  assert.equal(H.decideSetDelegateHold(superAdmin, target, "admin_suspend", "add").ok, true);
  assert.equal(H.decideSetDelegateHold(superAdmin, target, "subscription_expired", "remove").ok, false);
  assert.equal(H.decideSetDelegateHold(superAdmin, target, "subscription_expired", "remove", "override").ok, true);

  const org = {uid: "oa", role: "organization-admin", organizationUID: "o1"};
  assert.equal(H.decideSetDelegateHold(org, target, "admin_suspend", "add").ok, true);
  assert.equal(H.decideSetDelegateHold(org, target, "billing_cycle_reset", "add").ok, true);
  assert.equal(H.decideSetDelegateHold(org, {orgId: "o2", companyId: "c1"}, "admin_suspend", "add").ok, false);
  assert.equal(H.decideSetDelegateHold(org, target, "subscription_expired", "remove", "no").reason, "hold_not_allowed");

  const co = {uid: "ca", role: "admin", organizationUID: "o1", companyUID: "c1"};
  assert.equal(H.decideSetDelegateHold(co, target, "admin_suspend", "add").ok, true);
  assert.equal(H.decideSetDelegateHold(co, target, "billing_cycle_reset", "add").reason, "hold_not_allowed");
  const noCo = {uid: "ca", role: "company-admin", organizationUID: "o1", companyUID: ""};
  assert.equal(H.decideSetDelegateHold(noCo, target, "admin_suspend", "add").reason, "out_of_scope");
  const wrongCo = {uid: "ca", role: "admin", organizationUID: "o1", companyUID: "c2"};
  assert.equal(H.decideSetDelegateHold(wrongCo, target, "admin_suspend", "add").reason, "out_of_scope");

  const hr = {uid: "h", role: "hr", organizationUID: "o1", companyUID: "c1"};
  assert.equal(H.decideSetDelegateHold(hr, target, "admin_suspend", "add").reason, "caller_not_allowed");
  const sup = {uid: "v", role: "supervisor", organizationUID: "o1", companyUID: "c1"};
  assert.equal(H.decideSetDelegateHold(sup, target, "admin_suspend", "add").ok, true);
  assert.equal(H.decideSetDelegateHold(sup, target, "admin_suspend", "remove").reason, "hold_not_allowed");
  assert.equal(H.decideSetDelegateHold(sup, target, "billing_cycle_reset", "add").reason, "hold_not_allowed");
  const supAlias = {uid: "v2", role: "company_supervisor", organizationUID: "o1", companyUID: "c1"};
  assert.equal(H.decideSetDelegateHold(supAlias, target, "admin_suspend", "add").ok, true);
  assert.equal(H.decideSetDelegateHold(supAlias, target, "admin_suspend", "remove").reason, "hold_not_allowed");
  // TAS-721: the chain admin lifts admin_suspend in their own chain.
  assert.equal(H.decideSetDelegateHold(org, target, "admin_suspend", "remove").ok, true);
  assert.equal(H.decideSetDelegateHold(co, target, "admin_suspend", "remove").reason, "hold_not_allowed");
  const tech = {uid: "t", role: "technical-support"};
  assert.equal(H.decideSetDelegateHold(tech, target, "admin_suspend", "add").ok, true);
  assert.equal(H.decideSetDelegateHold(tech, {orgId: "o2", companyId: "c9"}, "admin_suspend", "remove").ok, true);
  assert.equal(H.decideSetDelegateHold(tech, target, "billing_cycle_reset", "add").ok, true);
  assert.equal(H.decideSetDelegateHold(tech, target, "subscription_expired", "remove", "override").reason, "hold_not_allowed");
  assert.equal(H.decideSetDelegateHold(null, target, "admin_suspend", "add").reason, "caller_not_staff");
  assert.equal(H.decideSetDelegateHold({uid: "s", role: "admin", isActive: false, organizationUID: "o1", companyUID: "c1"}, target, "admin_suspend", "add").reason, "caller_inactive");
});

test("TAS-721: chain admin removes admin_suspend only in own chain; company roles still cannot", () => {
  const target = {orgId: "o1", companyId: "c1"};
  for (const role of ["organization-admin", "organization_admin", "org_admin"]) {
    const org = {uid: "oa", role, organizationUID: "o1"};
    assert.equal(H.decideSetDelegateHold(org, target, "admin_suspend", "remove").ok, true, role);
    assert.equal(H.decideSetDelegateHold(org, {orgId: "o2", companyId: "c1"}, "admin_suspend", "remove").reason,
      "out_of_scope", role);
  }
  const noOrg = {uid: "oa", role: "organization-admin", organizationUID: ""};
  assert.equal(H.decideSetDelegateHold(noOrg, target, "admin_suspend", "remove").reason, "out_of_scope");
  for (const role of ["admin", "supervisor", "company_supervisor", "company-admin"]) {
    const co = {uid: "ca", role, organizationUID: "o1", companyUID: "c1"};
    assert.equal(H.decideSetDelegateHold(co, target, "admin_suspend", "remove").reason, "hold_not_allowed", role);
  }
  const org = {uid: "oa", role: "organization-admin", organizationUID: "o1"};
  assert.equal(H.decideSetDelegateHold(org, target, "subscription_expired", "remove", "x", {freeChain: true}).reason,
    "hold_not_allowed");
});

test("TAS-877: billing_cycle_reset remove in a paid chain when the delegate is paid for the period", () => {
  const target = {orgId: "o1", companyId: "c1"};
  const org = {uid: "oa", role: "organization-admin", organizationUID: "o1"};
  const tech = {uid: "t", role: "technical-support"};
  const sup = {uid: "s", role: "super-admin"};
  const co = {uid: "ca", role: "admin", organizationUID: "o1", companyUID: "c1"};
  for (const caller of [org, tech]) {
    assert.equal(H.decideSetDelegateHold(caller, target, "billing_cycle_reset", "remove", "",
      {freeChain: false, paidForPeriod: true}).ok, true, caller.role);
    assert.equal(H.decideSetDelegateHold(caller, target, "billing_cycle_reset", "remove", "",
      {freeChain: false, paidForPeriod: false}).reason, "hold_not_allowed", caller.role);
    assert.equal(H.decideSetDelegateHold(caller, target, "billing_cycle_reset", "remove", "",
      {freeChain: false}).reason, "hold_not_allowed", caller.role);
    assert.equal(H.decideSetDelegateHold(caller, target, "billing_cycle_reset", "add", "",
      {paidForPeriod: true}).ok, true, caller.role);
  }
  // A company admin still never touches billing_cycle_reset.
  assert.equal(H.decideSetDelegateHold(co, target, "billing_cycle_reset", "remove", "",
    {freeChain: false, paidForPeriod: true}).reason, "hold_not_allowed");
  // Out of the chain admin's scope: paid or not, refused.
  assert.equal(H.decideSetDelegateHold(org, {orgId: "o2", companyId: "c1"}, "billing_cycle_reset", "remove", "",
    {paidForPeriod: true}).reason, "out_of_scope");
  assert.equal(H.decideSetDelegateHold(sup, target, "billing_cycle_reset", "remove", "", {}).ok, true);
  assert.equal(H.isSuperAdminRole("super-admin"), true);
  assert.equal(H.isSuperAdminRole("organization-admin"), false);
});

test("TAS-721: billing_cycle_reset remove by chain admin / tech support only in a free chain", () => {
  const target = {orgId: "o1", companyId: "c1"};
  const org = {uid: "oa", role: "organization-admin", organizationUID: "o1"};
  const tech = {uid: "t", role: "technical-support"};
  const sup = {uid: "s", role: "super-admin"};
  const co = {uid: "ca", role: "admin", organizationUID: "o1", companyUID: "c1"};
  for (const caller of [org, tech]) {
    assert.equal(H.decideSetDelegateHold(caller, target, "billing_cycle_reset", "remove", "", {freeChain: true}).ok,
      true, caller.role);
    assert.equal(H.decideSetDelegateHold(caller, target, "billing_cycle_reset", "remove", "", {freeChain: false}).reason,
      "hold_not_allowed", caller.role);
    // No config / no context = paid chain (fail closed).
    assert.equal(H.decideSetDelegateHold(caller, target, "billing_cycle_reset", "remove").reason,
      "hold_not_allowed", caller.role);
    // add is unchanged.
    assert.equal(H.decideSetDelegateHold(caller, target, "billing_cycle_reset", "add").ok, true, caller.role);
  }
  assert.equal(H.decideSetDelegateHold(sup, target, "billing_cycle_reset", "remove", "", {freeChain: true}).ok, true);
  assert.equal(H.decideSetDelegateHold(sup, target, "billing_cycle_reset", "remove", "", {freeChain: false}).ok, true);
  assert.equal(H.decideSetDelegateHold(sup, target, "billing_cycle_reset", "remove").ok, true);
  assert.equal(H.decideSetDelegateHold(co, target, "billing_cycle_reset", "remove", "", {freeChain: true}).reason,
    "hold_not_allowed");
});

test("TAS-721: isUnknownSeedAdminSuspend reads the entry, not statusReason", () => {
  assert.equal(H.isUnknownSeedAdminSuspend(undefined), false);
  assert.equal(H.isUnknownSeedAdminSuspend({source: "backfill", note: "backfill_unknown"}), true);
  assert.equal(H.isUnknownSeedAdminSuspend({source: "backfill", note: "backfill:foo"}), true);
  assert.equal(H.isUnknownSeedAdminSuspend({source: "backfill"}), false);
  assert.equal(H.isUnknownSeedAdminSuspend({source: "setDelegateHold", note: "backfill_unknown"}), false);
  assert.equal(H.isUnknownSeedAdminSuspend({source: "setDelegateHold", by: "u1"}), false);
});

test("TAS-721: planHoldChange refuses a chain admin lifting a seeded unknown-reason suspension", () => {
  for (const statusReason of ["activate", "create", "", "foo", undefined]) {
    const data = {status: "suspended", statusReason, statusVersion: 1};
    const restricted = H.planHoldChange({
      data, op: "remove", hold: H.HOLD_ADMIN_SUSPEND, actor: "oa", mode: "authoritative", at,
      restrictSeededAdminSuspendRemove: true,
    });
    assert.equal(restricted.ok, false, String(statusReason));
    assert.equal(restricted.reason, "seeded_hold_not_allowed", String(statusReason));
    // Super-admin / support (no restriction) still lift it.
    const open = H.planHoldChange({
      data, op: "remove", hold: H.HOLD_ADMIN_SUSPEND, actor: "s", mode: "authoritative", at,
    });
    assert.equal(open.ok, true, String(statusReason));
    assert.equal(open.derivedStatus, "active", String(statusReason));
  }
  // Same answer after the seed was saved (statusReason is now admin_suspend).
  const saved = {
    status: "suspended", statusReason: "admin_suspend", statusVersion: 2,
    holds: {admin_suspend: {at, by: "legacy", source: "backfill", note: "backfill:foo"}},
  };
  const afterSeed = H.planHoldChange({
    data: saved, op: "remove", hold: H.HOLD_ADMIN_SUSPEND, actor: "oa", mode: "authoritative", at,
    restrictSeededAdminSuspendRemove: true,
  });
  assert.equal(afterSeed.reason, "seeded_hold_not_allowed");
});

test("TAS-721: chain admin lifts a real admin_suspend (legacy suspend / manual, or set by staff)", () => {
  for (const statusReason of ["suspend", "admin_suspend", "manual"]) {
    const plan = H.planHoldChange({
      data: {status: "suspended", statusReason, statusVersion: 1},
      op: "remove", hold: H.HOLD_ADMIN_SUSPEND, actor: "oa", mode: "authoritative", at,
      restrictSeededAdminSuspendRemove: true,
    });
    assert.equal(plan.ok, true, statusReason);
    assert.equal(plan.derivedStatus, "active", statusReason);
    assert.equal(plan.nextStatusReason, null, statusReason);
  }
  // Put by super-admin through the callable.
  const bySuper = H.planHoldChange({
    data: {status: "suspended", statusVersion: 3, holds: {admin_suspend: {at, by: "super", source: "setDelegateHold"}}},
    op: "remove", hold: H.HOLD_ADMIN_SUSPEND, actor: "oa", mode: "authoritative", at,
    restrictSeededAdminSuspendRemove: true,
  });
  assert.equal(bySuper.ok, true);
  assert.equal(bySuper.derivedStatus, "active");
  // admin_suspend + billing_cycle_reset: still suspended after the remove.
  const both = H.planHoldChange({
    data: {
      status: "suspended", statusVersion: 3,
      holds: {admin_suspend: {at, by: "super", source: "setDelegateHold"}, billing_cycle_reset: {at, by: "job"}},
    },
    op: "remove", hold: H.HOLD_ADMIN_SUSPEND, actor: "oa", mode: "authoritative", at,
    restrictSeededAdminSuspendRemove: true,
  });
  assert.equal(both.ok, true);
  assert.equal(both.derivedStatus, "suspended");
  assert.equal(both.nextStatusReason, H.HOLD_BILLING_CYCLE_RESET);
  assert.ok(both.nextHolds.billing_cycle_reset);
  assert.equal(both.nextHolds.admin_suspend, undefined);
});

test("TAS-721: isOrgAdminRole matches the chain admin aliases only", () => {
  for (const r of ["organization-admin", "organization_admin", "organizationAdmin", "org_admin"]) {
    assert.equal(H.isOrgAdminRole(r), true, r);
  }
  for (const r of ["super-admin", "technical-support", "admin", "supervisor", "hr", "", null]) {
    assert.equal(H.isOrgAdminRole(r), false, String(r));
  }
});

test("inferHoldsFromStatusReason maps web and mobile reasons", () => {
  const expired = H.inferHoldsFromStatusReason("suspended", "subscription_expired", at, "backfill");
  assert.ok(expired.subscription_expired);
  const billing = H.inferHoldsFromStatusReason("suspended", "billing_cycle_reset", at, "backfill");
  assert.ok(billing.billing_cycle_reset);
  const suspend = H.inferHoldsFromStatusReason("suspended", "suspend", at, "backfill");
  assert.ok(suspend.admin_suspend);
  const unknown = H.inferHoldsFromStatusReason("suspended", "", at, "backfill");
  assert.equal(unknown.admin_suspend.note, "backfill_unknown");
  assert.deepEqual(H.inferHoldsFromStatusReason("active", "suspend", at, "backfill"), {});
  assert.deepEqual(H.inferHoldsFromStatusReason("rejected", "some text", at, "backfill"), {});
});

test("legacy suspended with no holds map: remove admin_suspend does not reactivate subscription_expired", () => {
  const plan = H.planHoldChange({
    data: {status: "suspended", statusReason: "subscription_expired"},
    op: "remove", hold: H.HOLD_ADMIN_SUSPEND, actor: "sup", mode: "authoritative", at,
  });
  assert.equal(plan.ok, true);
  assert.equal(plan.reason, "hold_not_present");
  assert.equal(plan.unchanged, false);
  assert.equal(plan.derivedStatus, "suspended");
  assert.ok(plan.nextHolds.subscription_expired);
  assert.equal(plan.nextHolds.admin_suspend, undefined);
  assert.equal(plan.nextStatusReason, "subscription_expired");
});

test("legacy payment-bypass: add then remove admin_suspend keeps subscription_expired", () => {
  const added = H.planHoldChange({
    data: {status: "suspended", statusReason: "subscription_expired"},
    op: "add", hold: H.HOLD_ADMIN_SUSPEND, actor: "sup", mode: "authoritative", at,
  });
  assert.equal(added.ok, true);
  assert.equal(added.derivedStatus, "suspended");
  assert.ok(added.nextHolds.subscription_expired);
  assert.ok(added.nextHolds.admin_suspend);
  assert.equal(added.nextStatusReason, "admin_suspend");
  const removed = H.planHoldChange({
    data: {status: "suspended", statusReason: "admin_suspend", holds: added.nextHolds, statusVersion: added.statusVersion},
    op: "remove", hold: H.HOLD_ADMIN_SUSPEND, actor: "sup", mode: "authoritative", at,
  });
  assert.equal(removed.ok, true);
  assert.equal(removed.derivedStatus, "suspended");
  assert.ok(removed.nextHolds.subscription_expired);
  assert.equal(removed.nextHolds.admin_suspend, undefined);
  assert.equal(removed.nextStatusReason, "subscription_expired");
});

test("removing a non-present hold on an already-mapped document is a clear no-op", () => {
  const plan = H.planHoldChange({
    data: {
      status: "suspended",
      statusReason: "subscription_expired",
      holds: {[H.HOLD_SUBSCRIPTION_EXPIRED]: {at}},
      statusVersion: 1,
    },
    op: "remove", hold: H.HOLD_ADMIN_SUSPEND, actor: "sup", mode: "authoritative", at,
  });
  assert.equal(plan.ok, true);
  assert.equal(plan.unchanged, true);
  assert.equal(plan.reason, "hold_not_present");
  assert.equal(plan.derivedStatus, "suspended");
  assert.ok(plan.nextHolds.subscription_expired);
});

test("shouldRevokeRefreshTokens only after an authoritative write that leaves the delegate suspended", () => {
  const added = H.planHoldChange({
    data: {status: "active", holds: {}},
    op: "add", hold: H.HOLD_ADMIN_SUSPEND, actor: "sup", mode: "authoritative", at,
  });
  assert.equal(H.shouldRevokeRefreshTokens(added), true);
  const shadow = H.planHoldChange({
    data: {status: "active", holds: {}},
    op: "add", hold: H.HOLD_ADMIN_SUSPEND, actor: "sup", mode: "shadow", at,
  });
  assert.equal(H.shouldRevokeRefreshTokens(shadow), false);
  const removed = H.planHoldChange({
    data: {status: "suspended", holds: {[H.HOLD_ADMIN_SUSPEND]: {at}}, statusVersion: 1},
    op: "remove", hold: H.HOLD_ADMIN_SUSPEND, actor: "sup", mode: "authoritative", at,
  });
  assert.equal(removed.derivedStatus, "active");
  assert.equal(H.shouldRevokeRefreshTokens(removed), false);
  const noop = H.planHoldChange({
    data: {status: "suspended", holds: {[H.HOLD_ADMIN_SUSPEND]: {at}}, statusVersion: 1},
    op: "add", hold: H.HOLD_ADMIN_SUSPEND, actor: "sup", mode: "authoritative", at,
  });
  assert.equal(noop.unchanged, true);
  assert.equal(H.shouldRevokeRefreshTokens(noop), false);
});

test("inferRejectionReason copies free text only on rejected docs", () => {
  assert.equal(H.inferRejectionReason("rejected", "وثائق ناقصة", ""), "وثائق ناقصة");
  assert.equal(H.inferRejectionReason("rejected", "suspend", ""), "");
  assert.equal(H.inferRejectionReason("suspended", "وثائق ناقصة", ""), "");
  assert.equal(H.inferRejectionReason("rejected", "x", "kept"), "kept");
});

test("inferSource copies delegateSource when source is empty", () => {
  assert.equal(H.inferSource("app", ""), "app");
  assert.equal(H.inferSource("web", "app"), "app");
  assert.equal(H.inferSource("unknown", ""), "");
});

test("planBackfill is additive, skips status, and is idempotent", () => {
  const first = H.planBackfill({
    status: "suspended",
    statusReason: "subscription_expired",
    delegateSource: "app",
  }, at, "run-1");
  assert.equal(first.skip, false);
  assert.ok(first.fields.holds.subscription_expired);
  assert.equal(first.fields.source, "app");
  assert.equal(first.fields.statusVersion, 1);
  assert.equal(first.fields.holdsBackfillRunId, "run-1");
  assert.equal("status" in first.fields, false);
  assert.equal("statusReason" in first.fields, false);

  const again = H.planBackfill({
    status: "suspended",
    statusReason: "subscription_expired",
    holds: first.fields.holds,
    source: "app",
    statusVersion: 1,
  }, at, "run-2");
  assert.equal(again.skip, true);

  const rejected = H.planBackfill({
    status: "rejected",
    statusReason: "missing docs",
  }, at, "run-3");
  assert.equal(rejected.fields.rejectionReason, "missing docs");
  assert.equal("holds" in rejected.fields, false);
});

test("evaluateShadowAudit logs bypasses and authority writes, ignores unrelated updates", () => {
  const quiet = H.evaluateShadowAudit(
    {status: "active", fullName: "A"},
    {status: "active", fullName: "B"},
  );
  assert.equal(quiet.audit, false);

  const bypass = H.evaluateShadowAudit(
    {status: "active"},
    {status: "suspended", statusReason: "suspend"},
  );
  assert.equal(bypass.audit, true);
  assert.equal(bypass.viaAuthority, false);
  assert.equal(bypass.payload.mismatch, true);
  assert.equal(bypass.payload.derivedStatus, "active"); // no holds yet

  const authority = H.evaluateShadowAudit(
    {status: "active", holds: {}, holdsAuthorityAt: ""},
    {
      status: "active",
      holds: {[H.HOLD_ADMIN_SUSPEND]: {at}},
      holdsAuthorityAt: at,
      statusVersion: 2,
    },
  );
  assert.equal(authority.audit, true);
  assert.equal(authority.viaAuthority, true);
  assert.equal(authority.payload.mismatch, true); // shadow: status still active, holds say suspended
});
