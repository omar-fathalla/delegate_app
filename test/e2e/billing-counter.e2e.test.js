/**
 * TAS-502: countBilledDelegateActivation against the Firestore emulator.
 * npm run test:e2e:billing-counter
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const admin = require("../../functions/node_modules/firebase-admin");

let db;
let C;
let periodCode;
const NOW = new Date();
const delPath = (org, co, uid) => `organizations/${org}/companies/${co}/delegates/${uid}`;
const company = async (org, co) => (await db.doc(`organizations/${org}/companies/${co}`).get()).get("totalApprovedDelegates") || 0;
let ev = 0;
const run = (path, before, after, extra = {}) =>
  C.countBilledActivation(db, {path, before, after, eventId: `ev-${++ev}`, now: NOW, ...extra});
const web = (uid, extra = {}) => ({uid, status: "active", delegateSource: "web", ...extra});

test.before(async () => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST, "run under the Firestore emulator");
  require("../../functions/lib/index.js");
  C = require("../../functions/lib/billing_counter.js");
  periodCode = require("../../functions/lib/billing_cycle.js").periodCodeAt(NOW);
  db = admin.firestore();
  await db.doc("config/subscriptions").set({freeChainOrgUids: ["fat"]});
  for (const [org, co] of [["x", "c1"], ["fat", "c2"], ["x", "c2"], ["x", "c3"]]) {
    await db.doc(`organizations/${org}`).set({name: org});
    await db.doc(`organizations/${org}/companies/${co}`).set({name: co, totalApprovedDelegates: 0});
  }
});
test.after(async () => { await Promise.all(admin.apps.map((a) => a && a.delete())); });

test("off (no flag): nothing written, only the outcome", async () => {
  const r = await run(delPath("x", "c1", "u-off"), {status: "pending"}, web("u-off"));
  assert.equal(r.outcome, "off");
  assert.equal(await company("x", "c1"), 0);
  assert.equal((await db.doc("billing_ledger/c1_u-off").get()).exists, false, "no ledger while off (Grok 09:32 point 4)");
});

test("on: a web approval counts once; a second activation in the period does not; retry does not", async () => {
  await db.doc("config/billing").set({serverCountsDelegates: true});
  const p = delPath("x", "c1", "u1");
  assert.equal((await run(p, {status: "pending"}, web("u1"))).outcome, "counted");
  assert.equal(await company("x", "c1"), 1);
  assert.equal((await run(p, {status: "suspended"}, web("u1"))).outcome, "already_counted");
  const l = (await db.doc("billing_ledger/c1_u1").get()).data();
  assert.equal(l.periodCode, periodCode);
  assert.equal((await C.countBilledActivation(db, {path: p, before: {status: "suspended"}, after: web("u1"),
    eventId: l.lastEventId, now: NOW})).outcome, "same_event");
  assert.equal((await run(p, {status: "active"}, web("u1"))).outcome, "not_activation", "active to active");
  assert.equal(await company("x", "c1"), 1);
});

test("after a web reset (audit) or an app reset (marker) the same period counts again", async () => {
  const p = delPath("x", "c1", "u2");
  assert.equal((await run(p, {status: "pending"}, web("u2"))).outcome, "counted");
  await db.collection("delegate_status_audit_logs").add({type: "billing_cycle_reset", organizationUID: "x",
    at: admin.firestore.Timestamp.fromMillis(NOW.getTime() + 1000)});
  const later = new Date(NOW.getTime() + 2000);
  assert.equal((await C.countBilledActivation(db, {path: p, before: {status: "suspended"}, after: web("u2"),
    eventId: "ev-web-reset", now: later})).outcome, "counted");
  await db.doc(`billing_cycle_markers/x_${periodCode}`).set({app: {at: new Date(NOW.getTime() + 3000).toISOString()}});
  assert.equal((await C.countBilledActivation(db, {path: p, before: {status: "suspended"}, after: web("u2"),
    eventId: "ev-app-reset", now: new Date(NOW.getTime() + 4000)})).outcome, "counted");
  assert.equal(await company("x", "c1"), 4);
});

test("not counted: app source, app request, paid coverage, paid subscription, unknown source", async () => {
  await db.doc("delegate_requests/u-req").set({requestType: "new_delegate", status: "approved", supervisorUid: "s"});
  await db.doc(`subscription_coverage/${periodCode}_u-cov`).set({status: "paid", uid: "u-cov"});
  const cases = [
    ["u-app", {uid: "u-app", status: "active", source: "app"}, "not_web"],
    ["u-req", web("u-req"), "exempt"],
    ["u-cov", web("u-cov"), "exempt"],
    ["u-sub", web("u-sub", {subscription: {periodCode, paymentStatus: "paid"}}), "exempt"],
    ["u-none", {uid: "u-none", status: "active"}, "not_web"],
  ];
  for (const [uid, after, outcome] of cases) {
    const r = await run(delPath("x", "c3", uid), {status: "pending"}, after,
      {inferNow: async () => ({source: "web", confidence: "review"})});
    assert.equal(r.outcome, outcome, uid);
  }
  assert.equal(await company("x", "c3"), 0);
});

test("an old billing_cycle_reset hold does not block the count (Grok 09:32 point 3)", async () => {
  const r = await run(delPath("x", "c3", "u-held"), {status: "suspended"},
    web("u-held", {holds: {billing_cycle_reset: {at: "x", periodCode: "2020_H1"}}}));
  assert.equal(r.outcome, "counted");
});

test("«دايماً في فتح الله»: a company with a Fathalla copy is counted there, once for both chains", async () => {
  const r = await run(delPath("x", "c2", "u-f"), {status: "pending"}, web("u-f"));
  assert.equal(r.outcome, "counted");
  assert.equal(r.targetPath, "organizations/fat/companies/c2");
  assert.equal(await company("fat", "c2"), 1);
  assert.equal(await company("x", "c2"), 0);
  assert.equal((await run(delPath("fat", "c2", "u-f"), {status: "pending"}, web("u-f"))).outcome, "already_counted");
});

test("a new web delegate not stamped yet: source from the stamp's evidence (Grok 09:32 point 1)", async () => {
  // The web approval: pending -> active with no source, a web create request as evidence.
  await db.doc("organizations/x/companies/c3/requests/r-new").set({actionType: "create", targetDelegateId: "u-new"});
  const p = delPath("x", "c3", "u-new");
  const before = (await company("x", "c3"));
  assert.equal((await run(p, {status: "pending"}, {uid: "u-new", status: "active"})).outcome, "counted");
  // Then stampDelegateSource writes delegateSource on the active doc: not an activation.
  assert.equal((await run(p, {uid: "u-new", status: "active"}, web("u-new"))).outcome, "not_activation");
  // A backfill stamp on an old active delegate: not an activation either.
  assert.equal((await run(delPath("x", "c3", "u-old"), {uid: "u-old", status: "active"}, web("u-old"))).outcome,
    "not_activation");
  assert.equal(await company("x", "c3"), before + 1);
});
