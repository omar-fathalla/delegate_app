// TAS-502: pure rules of the server billing counter.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/billing_counter_logic");

test("only a real move into active counts (Grok 17:42 point 2)", () => {
  assert.equal(L.isRealActivation(null, {status: "active"}), true);
  assert.equal(L.isRealActivation({status: "pending"}, {status: "active"}), true);
  assert.equal(L.isRealActivation({status: "suspended"}, {status: "Active"}), true);
  assert.equal(L.isRealActivation({status: "suspended"}, {status: "approved"}), true, "legacy approved = active");
  assert.equal(L.isRealActivation({status: "active"}, {status: "active"}), false, "a hold removed from an active one");
  assert.equal(L.isRealActivation({status: "rejected"}, {status: "active"}), false);
  assert.equal(L.isRealActivation({status: "active"}, {status: "suspended"}), false);
  assert.equal(L.isRealActivation({status: "pending"}, null), false);
});

test("the reset hold never decides who is exempt (Grok 09:32 point 3)", () => {
  const d = L.withoutResetHold({status: "pending", holds: {billing_cycle_reset: {at: "x"}, admin_suspend: {at: "y"}}});
  assert.equal(d.status, "active");
  assert.deepEqual(Object.keys(d.holds), ["admin_suspend"]);
});

test("lastResetMs takes the latest of the marker parts and the web audit rows", () => {
  const t = (s) => Date.parse(s);
  assert.equal(L.lastResetMs(null, []), 0);
  assert.equal(L.lastResetMs({app: {at: "2027-01-01T00:00:00Z"}, web: {at: "2027-01-02T00:00:00Z"}}, []),
    t("2027-01-02T00:00:00Z"));
  assert.equal(L.lastResetMs({app: {at: "2027-01-01T00:00:00Z"}}, [{toMillis: () => t("2027-01-03T00:00:00Z")}]),
    t("2027-01-03T00:00:00Z"));
});

test("once per period; again in a new period or after a later reset; never twice for one event", () => {
  const P = "2027_H1";
  const base = {periodCode: P, countedAt: "2027-01-05T00:00:00Z", lastEventId: "e1"};
  assert.deepEqual(L.planBilledCount({ledger: null, periodCode: P, lastResetMs: 0, eventId: "e1"}), {count: true});
  assert.deepEqual(L.planBilledCount({ledger: base, periodCode: P, lastResetMs: 0, eventId: "e2"}),
    {count: false, reason: "already_counted"});
  assert.deepEqual(L.planBilledCount({ledger: base, periodCode: P, lastResetMs: 0, eventId: "e1"}),
    {count: false, reason: "same_event"});
  assert.deepEqual(L.planBilledCount({ledger: base, periodCode: "2027_H2", lastResetMs: 0, eventId: "e2"}), {count: true});
  assert.deepEqual(L.planBilledCount({ledger: base, periodCode: P, lastResetMs: Date.parse("2027-01-06T00:00:00Z"),
    eventId: "e2"}), {count: true});
  assert.deepEqual(L.planBilledCount({ledger: base, periodCode: P, lastResetMs: Date.parse("2027-01-04T00:00:00Z"),
    eventId: "e2"}), {count: false, reason: "already_counted"});
});

test("ledger id is per company and person", () => {
  assert.equal(L.ledgerId("c1", "u1"), "c1_u1");
});
