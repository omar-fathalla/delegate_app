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

// TAS-519: the activation fee moves from the web to the counter, same rules as the web.
test("activationFee: only on a web approval write (versionRaised), deducted or back from a reset", () => {
  const fee = (over) => L.activationFee({before: {status: "suspended"}, after: {status: "active"},
    versionRaised: true, companyType: "Product", at: new Date("2026-12-31T21:59:59Z"), ...over});
  const in2027 = {at: new Date("2026-12-31T22:00:00Z"), after: {isDeductedFromCompany: true}};
  assert.equal(fee(in2027), 1000, "TAS-1184: Product from midnight Cairo");
  assert.equal(fee({...in2027, companyType: "Advertising"}), 600);
  assert.equal(fee({...in2027, companyType: "Recruitment"}), 500, "not changed");
  assert.equal(fee({...in2027, after: {isDeductedFromCompany: true, paymentAmount: 200}}), 200);
  assert.equal(fee({after: {isDeductedFromCompany: true}}), 500, "(ج) deducted, default amount");
  assert.equal(fee({after: {isDeductedFromCompany: "Yes", paymentAmount: 200}}), 200, "web parseBool, paymentAmount");
  assert.equal(fee({after: {isDeductedFromCompany: true}, companyType: "Advertising"}), 100, "(ص) Advertising");
  assert.equal(fee({after: {}}), 0, "(ك) not deducted, no reset: no fee");
  assert.equal(fee({before: {statusReason: "billing_cycle_reset"}, after: {}}), 500, "(ب) legacy reset reason");
  assert.equal(fee({before: {holds: {billing_cycle_reset: {at: "x"}}}, after: {}}), 500, "(ب) reset hold");
  assert.equal(fee({after: {isDeductedFromCompany: true}, versionRaised: false}), 0,
    "(س)/(ع) setDelegateAccountStatus or idReviewRestoresActive: no version, no fee");
  assert.equal(fee({after: {isDeductedFromCompany: false}}), 0, "(ف) the request's false wins over the delegate's true");
  assert.equal(fee({after: {isDeductedFromCompany: true, paymentAmount: -5}}), 500, "a bad amount falls back to the default");
});

test("hadResetHold: hold or legacy statusReason, nothing else", () => {
  assert.equal(L.hadResetHold(null), false);
  assert.equal(L.hadResetHold({statusReason: "billing-cycle-reset"}), true);
  assert.equal(L.hadResetHold({statusReason: "suspend"}), false);
  assert.equal(L.hadResetHold({holds: {admin_suspend: {at: "x"}}}), false);
});

test("eventTooOld: older than an hour; no or bad time is fresh", () => {
  const now = new Date("2027-01-01T12:00:00Z");
  assert.equal(L.eventTooOld("2027-01-01T10:59:00Z", now), true);
  assert.equal(L.eventTooOld("2027-01-01T11:30:00Z", now), false);
  assert.equal(L.eventTooOld(undefined, now), false);
  assert.equal(L.eventTooOld("garbage", now), false);
});

// TAS-519: who the seed marks as already counted this period.
test("seedGroupFor: active, pending re-upload, hand suspensions this period; never reset / expired holds", () => {
  const since = Date.parse("2026-12-01T00:00:00Z");
  const g = (data, last = 0) => L.seedGroupFor(data, {sinceMs: since, lastSuspendedAtMs: last});
  assert.deepEqual(g({status: "active"}), {group: "active"});
  assert.deepEqual(g({status: "pending", statusReason: "supervisor_id_reupload"}), {group: "pending_reupload"}, "(ل)");
  assert.deepEqual(g({status: "pending", statusReason: "create"}), {skip: "not_counted_status"});
  assert.deepEqual(g({status: "suspended", holds: {admin_suspend: {at: "2026-12-05T00:00:00Z"}}}), {group: "admin_suspend_hold"});
  assert.deepEqual(g({status: "suspended", holds: {admin_suspend: {at: "2026-11-05T00:00:00Z"}}}),
    {skip: "suspended_before_period"});
  assert.deepEqual(g({status: "suspended", holds: {admin_suspend: {}}}), {group: "admin_suspend_hold"}, "no time: seeded");
  // (ق) legacy suspended by hand, no holds: seeded unless its history says before the period.
  assert.deepEqual(g({status: "suspended", statusReason: "suspend"}), {group: "legacy_suspended"});
  assert.deepEqual(g({status: "suspended", statusReason: "suspend"}, Date.parse("2026-11-20T00:00:00Z")),
    {skip: "suspended_before_period"});
  assert.deepEqual(g({status: "suspended", statusReason: "suspend"}, Date.parse("2026-12-10T00:00:00Z")),
    {group: "legacy_suspended"});
  // (ر) Grok 01:39 point 1: reset / expired, as a hold or a legacy reason: never seeded.
  assert.deepEqual(g({status: "suspended", statusReason: "billing_cycle_reset"}), {skip: "legacy_reset_or_expired"});
  assert.deepEqual(g({status: "suspended", statusReason: "subscription_expired"}), {skip: "legacy_reset_or_expired"});
  assert.deepEqual(g({status: "suspended", holds: {billing_cycle_reset: {at: "2026-12-05T00:00:00Z"}}}),
    {skip: "reset_or_expired_hold"});
  assert.deepEqual(g({status: "suspended", holds: {admin_suspend: {at: "2026-12-05T00:00:00Z"},
    subscription_expired: {at: "x"}}}), {skip: "reset_or_expired_hold"});
  assert.deepEqual(g({status: "rejected"}), {skip: "not_counted_status"});
});

test("lastSuspendedAtMs: latest move into suspended", () => {
  assert.equal(L.lastSuspendedAtMs([]), 0);
  assert.equal(L.lastSuspendedAtMs([{to: "suspended", at: "2026-12-01T00:00:00Z"}, {to: "active", at: "2026-12-09T00:00:00Z"},
    {to: "suspended", at: "2026-12-05T00:00:00Z"}]), Date.parse("2026-12-05T00:00:00Z"));
});
