/**
 * TAS-502: countBilledDelegateActivation against the Firestore emulator.
 * npm run test:e2e:billing-counter
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const {deleteApp, getApps} = require("../../functions/node_modules/firebase-admin/lib/app");
const {getFirestore, Timestamp} = require("../../functions/node_modules/firebase-admin/lib/firestore");

let db;
let C;
let periodCode;
// Fixed: the delegate price depends on the year (TAS-1184).
const NOW = new Date("2026-12-15T10:00:00Z");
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
  db = getFirestore();
  await db.doc("config/subscriptions").set({freeChainOrgUids: ["fat"]});
  for (const [org, co] of [["x", "c1"], ["fat", "c2"], ["x", "c2"], ["x", "c3"]]) {
    await db.doc(`organizations/${org}`).set({name: org});
    await db.doc(`organizations/${org}/companies/${co}`).set({name: co, totalApprovedDelegates: 0});
  }
});
test.after(async () => { await Promise.all(getApps().map((a) => deleteApp(a))); });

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
    at: Timestamp.fromMillis(NOW.getTime() + 1000)});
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

test("a company in two non-Fathalla chains: only a reset of the counted chain opens a new count (Grok 14:36 point 1)", async () => {
  for (const org of ["y1", "y2"]) {
    await db.doc(`organizations/${org}`).set({name: org});
    await db.doc(`organizations/${org}/companies/c9`).set({name: "c9", totalApprovedDelegates: 0});
  }
  const T = (ms) => new Date(NOW.getTime() + ms);
  const go = (org, ms, id) => C.countBilledActivation(db, {path: delPath(org, "c9", "u-xy"),
    before: {status: "suspended"}, after: web("u-xy"), eventId: id, now: T(ms)});
  assert.equal((await go("y1", 0, "xy-1")).outcome, "counted");
  // y2 alone resets, the delegate comes back in y2: still counted in y1 this period.
  await db.collection("delegate_status_audit_logs").add({type: "billing_cycle_reset", organizationUID: "y2",
    at: Timestamp.fromMillis(T(1000).getTime())});
  assert.equal((await go("y2", 2000, "xy-2")).outcome, "already_counted");
  // y1 (where it was counted) resets: the next return counts once, wherever it is.
  await db.collection("delegate_status_audit_logs").add({type: "billing_cycle_reset", organizationUID: "y1",
    at: Timestamp.fromMillis(T(3000).getTime())});
  assert.equal((await go("y2", 4000, "xy-3")).outcome, "counted");
  assert.equal((await go("y1", 5000, "xy-4")).outcome, "already_counted");
  assert.equal(await company("y1", "c9") + await company("y2", "c9"), 2);
});

test("two approvals at the same time on two copies count once", async () => {
  // Chains with no reset at all, so a retried transaction sees only the other count.
  for (const org of ["z1", "z2"]) {
    await db.doc(`organizations/${org}`).set({name: org});
    await db.doc(`organizations/${org}/companies/c8`).set({name: "c8", totalApprovedDelegates: 0});
  }
  const rs = await Promise.all(["z1", "z2"].map((org, i) => C.countBilledActivation(db, {
    path: delPath(org, "c8", "u-par"), before: {status: "pending"}, after: web("u-par"), eventId: `par-${i}`, now: NOW})));
  assert.equal(rs.filter((r) => r.outcome === "counted").length, 1);
  assert.equal(await company("z1", "c8") + await company("z2", "c8"), 1);
});

test("a rule-5 web stamp (no evidence, chainOrigin unknown) is not counted; a rule-3 stamp is (Grok 14:36 point 3)", async () => {
  const r5 = await run(delPath("x", "c3", "u-r5"), {status: "pending"},
    web("u-r5", {chainOrigin: "unknown", delegateSourceInferredBy: "backfill"}));
  assert.equal(r5.outcome, "not_web");
  const r3 = await run(delPath("x", "c3", "u-r3"), {status: "pending"}, web("u-r3", {chainOrigin: "web_request"}));
  assert.equal(r3.outcome, "counted");
});

test("the deployed trigger handler counts from real snapshots (pending -> active), the stamp write after it does not", async () => {
  const fn = require("../../functions/lib/index.js").countBilledDelegateActivation;
  const ref = db.doc(delPath("x", "c1", "u-trig"));
  await ref.set({uid: "u-trig", status: "pending", delegateSource: "web", chainOrigin: "web_request"});
  const before = await ref.get();
  await ref.set({status: "active"}, {merge: true});
  const after = await ref.get();
  const start = await company("x", "c1");
  await fn.run({before, after}, {eventId: "trig-1", params: {}});
  assert.equal(await company("x", "c1"), start + 1);
  await ref.set({delegateSourceRunId: "trigger"}, {merge: true});
  await fn.run({before: after, after: await ref.get()}, {eventId: "trig-2", params: {}});
  assert.equal(await company("x", "c1"), start + 1);
});

test("a rule-5 stamp counts only on evidence of this write (Grok 15:09)", async () => {
  const r5 = (uid, extra = {}) => web(uid, {chainOrigin: "unknown", ...extra});
  // The web reactivation raised the version on this doc: counted.
  assert.equal((await C.countBilledActivation(db, {path: delPath("x", "c3", "u-r5v"),
    before: {status: "suspended", version: 2}, after: r5("u-r5v", {version: 3}), eventId: "r5v-1", now: NOW})).outcome,
    "counted");
  // A web create request for the uid: counted.
  await db.doc("organizations/x/companies/c3/requests/r-r5c").set({actionType: "create", targetDelegateId: "u-r5c"});
  assert.equal((await C.countBilledActivation(db, {path: delPath("x", "c3", "u-r5c"),
    before: {status: "pending"}, after: r5("u-r5c"), eventId: "r5c-1", now: NOW})).outcome, "counted");
  // Circular evidence: the reset's own billing_cycle_reset on this doc and on
  // a sibling copy, the version unchanged: not counted.
  await db.doc(delPath("y1", "c9", "u-r5n")).set({uid: "u-r5n", status: "suspended", statusReason: "billing_cycle_reset"});
  assert.equal((await C.countBilledActivation(db, {path: delPath("x", "c3", "u-r5n"),
    before: {status: "suspended", statusReason: "billing_cycle_reset", version: 4},
    after: r5("u-r5n", {statusReason: "billing_cycle_reset", version: 4}), eventId: "r5n-1", now: NOW})).outcome,
    "not_web");
});

test("a rule-5 doc back from a direct web activation (no version written) is not counted (Grok 15:27 point 2)", async () => {
  const r = await C.countBilledActivation(db, {path: delPath("x", "c3", "u-r5d"),
    before: {status: "suspended"}, after: web("u-r5d", {chainOrigin: "unknown", statusReason: "activate"}),
    eventId: "r5d-1", now: NOW});
  assert.equal(r.outcome, "not_web");
});

test("a company that joins Fathalla mid-period stays counted in its old chain until the next period (Grok 14:55 point 3)", async () => {
  await db.doc("organizations/w1").set({name: "w1"});
  await db.doc("organizations/w1/companies/c7").set({name: "c7", totalApprovedDelegates: 0});
  const go = (org, ms, id) => C.countBilledActivation(db, {path: delPath(org, "c7", "u-join"),
    before: {status: "suspended"}, after: web("u-join"), eventId: id, now: new Date(NOW.getTime() + ms)});
  assert.equal((await go("w1", 0, "join-1")).outcome, "counted");
  // The company gets a Fathalla copy, Fathalla alone resets, the delegate comes back.
  await db.doc("organizations/fat/companies/c7").set({name: "c7", totalApprovedDelegates: 0});
  await db.collection("delegate_status_audit_logs").add({type: "billing_cycle_reset", organizationUID: "fat",
    at: Timestamp.fromMillis(NOW.getTime() + 1000)});
  assert.equal((await go("w1", 2000, "join-2")).outcome, "already_counted");
  // Next period: counted on the Fathalla copy.
  const next = new Date(NOW.getTime() + 200 * 24 * 3600 * 1000);
  const r = await C.countBilledActivation(db, {path: delPath("w1", "c7", "u-join"), before: {status: "suspended"},
    after: web("u-join"), eventId: "join-3", now: next});
  assert.equal(r.outcome, "counted");
  assert.equal(r.targetPath, "organizations/fat/companies/c7");
});

test("a failing web create query is no evidence: not_web, no exception (Grok 15:54 point 1)", async () => {
  // Same db, but every collection-group query throws (e.g. the index is missing).
  const broken = new Proxy(db, {get: (t, k) => k === "collectionGroup" ?
    () => ({where: () => ({where: () => ({limit: () => ({get: async () => { throw new Error("FAILED_PRECONDITION"); }})})})}) :
    (typeof t[k] === "function" ? t[k].bind(t) : t[k])});
  const r = await C.countBilledActivation(broken, {path: delPath("x", "c3", "u-r5x"), before: {status: "pending"},
    after: web("u-r5x", {chainOrigin: "unknown"}), eventId: "r5x-1", now: NOW});
  assert.equal(r.outcome, "not_web");
});

// ---- TAS-519: the activation fee, charged with the count on the delegate's own company ----
const deferred = async (org, co) => (await db.doc(`organizations/${org}/companies/${co}`).get()).get("deferredPayment") || 0;
const setCo = (org, co, extra = {}) => db.doc(`organizations/${org}/companies/${co}`)
  .set({name: co, totalApprovedDelegates: 0, deferredPayment: 0, ...extra});
const fee519 = (path, before, after, id, extra = {}) =>
  C.countBilledActivation(db, {path, before, after, eventId: id, now: NOW, ...extra});

test("TAS-519 (ب): back from a reset on a web approval (version raised), not deducted: +1 and the 500 renewal fee", async () => {
  await db.doc("config/billing").set({serverCountsDelegates: true});
  await setCo("x", "c40", {type: "Product"});
  const r = await fee519(delPath("x", "c40", "u-b"), {status: "suspended", statusReason: "billing_cycle_reset", version: 1},
    web("u-b", {version: 2}), "t519-b");
  assert.equal(r.outcome, "counted");
  assert.equal(r.fee, 500);
  assert.equal(await company("x", "c40"), 1);
  assert.equal(await deferred("x", "c40"), 500);
  const l = (await db.doc("billing_ledger/c40_u-b").get()).data();
  assert.equal(l.fee, 500);
  assert.equal(l.feeTargetPath, "organizations/x/companies/c40");
  assert.equal((await db.doc("organizations/x/companies/c40").get()).get("hasDeferredPayment"), true);
});

test("TAS-1184: the event's Cairo day decides the price", async () => {
  await setCo("q2", "c70", {type: "Product"});
  await setCo("q2", "c71", {type: "Advertising"});
  const go = async (co, uid, iso) => (await fee519(delPath("q2", co, uid), {status: "pending", version: 0},
    web(uid, {version: 1, isDeductedFromCompany: true}), `t1184-${uid}`,
    {eventTime: iso, now: new Date("2026-12-31T22:10:00Z")})).fee;
  assert.equal(await go("c70", "u-old", "2026-12-31T21:59:59Z"), 500, "handled after midnight, approved before it");
  assert.equal(await go("c70", "u-new", "2026-12-31T22:00:00Z"), 1000);
  assert.equal(await go("c71", "u-ad", "2026-12-31T22:00:00Z"), 600);
});

test("TAS-519 (أ): suspended by hand and back in the same period: +0 and +0", async () => {
  // A chain with no reset in this file (x has later resets from the tests above).
  await db.doc("organizations/q1").set({name: "q1"});
  await setCo("q1", "c40", {type: "Product"});
  const p = delPath("q1", "c40", "u-a");
  assert.equal((await fee519(p, {status: "pending", version: 0}, web("u-a", {version: 1, isDeductedFromCompany: true}),
    "t519-a1")).fee, 500);
  const r = await fee519(p, {status: "suspended", statusReason: "suspend", version: 1},
    web("u-a", {version: 2, isDeductedFromCompany: true}), "t519-a2");
  assert.equal(r.outcome, "already_counted");
  assert.equal(r.fee, 0);
  assert.equal(await deferred("q1", "c40"), 500, "the first count's fee only");
});

test("TAS-519 (هـ)/(ص): Fathalla copy gets the count, the delegate's own company the fee, priced by its own type", async () => {
  await setCo("fat", "c50", {type: "Product"});
  await setCo("x", "c50", {type: "Advertising"});
  const r = await fee519(delPath("x", "c50", "u-e"), {status: "pending", version: 0},
    web("u-e", {version: 1, isDeductedFromCompany: true}), "t519-e");
  assert.equal(r.outcome, "counted");
  assert.equal(r.targetPath, "organizations/fat/companies/c50");
  assert.equal(r.fee, 100);
  assert.equal(await company("fat", "c50"), 1);
  assert.equal(await company("x", "c50"), 0);
  assert.equal(await deferred("x", "c50"), 100);
  assert.equal(await deferred("fat", "c50"), 0);
});

test("TAS-519 (س)/(ع): an activation with no version written (setDelegateAccountStatus, idReviewRestoresActive): +1, no fee", async () => {
  await setCo("x", "c41", {type: "Product"});
  const r = await fee519(delPath("x", "c41", "u-s"), {status: "suspended", statusReason: "billing_cycle_reset", version: 3},
    web("u-s", {version: 3, isDeductedFromCompany: true, statusReason: "activate"}), "t519-s");
  assert.equal(r.outcome, "counted");
  assert.equal(r.fee, 0);
  assert.equal(await deferred("x", "c41"), 0);
});

test("TAS-519 (ف): the request's isDeductedFromCompany false (on after) wins: +1, no fee", async () => {
  const r = await fee519(delPath("x", "c41", "u-f2"), {status: "pending", version: 0, isDeductedFromCompany: true},
    web("u-f2", {version: 1, isDeductedFromCompany: false}), "t519-f");
  assert.equal(r.outcome, "counted");
  assert.equal(r.fee, 0);
  assert.equal(await deferred("x", "c41"), 0);
});

test("TAS-519 (هـ): the delegate's own company missing: counted on the Fathalla copy, no fee", async () => {
  await setCo("fat", "c60", {type: "Product"});
  const r = await fee519(delPath("x", "c60", "u-m"), {status: "pending", version: 0},
    web("u-m", {version: 1, isDeductedFromCompany: true}), "t519-m");
  assert.equal(r.outcome, "counted");
  assert.equal(r.fee, 0);
  assert.equal(await company("fat", "c60"), 1);
  assert.equal((await db.doc("organizations/x/companies/c60").get()).exists, false);
});

test("TAS-519 (ز): two approvals at once on two copies: one count and one fee", async () => {
  for (const org of ["v1", "v2"]) {
    await db.doc(`organizations/${org}`).set({name: org});
    await setCo(org, "c61", {type: "Product"});
  }
  const rs = await Promise.all(["v1", "v2"].map((org, i) => fee519(delPath(org, "c61", "u-z"),
    {status: "pending", version: 0}, web("u-z", {version: 1, isDeductedFromCompany: true}), `t519-z-${i}`)));
  assert.equal(rs.filter((r) => r.outcome === "counted").length, 1);
  assert.equal(await deferred("v1", "c61") + await deferred("v2", "c61"), 500);
});

test("TAS-519 (ي): an event older than an hour writes nothing (logged with the fee); a fresh retry of it counts once", async () => {
  await setCo("x", "c62", {type: "Product"});
  const p = delPath("x", "c62", "u-old");
  const before = {status: "pending", version: 0};
  const after = web("u-old", {version: 1, isDeductedFromCompany: true});
  const old = new Date(NOW.getTime() - 2 * 3600 * 1000).toISOString();
  const r = await fee519(p, before, after, "t519-old", {eventTime: old});
  assert.equal(r.outcome, "stale");
  assert.equal(r.fee, 500);
  assert.equal(await company("x", "c62"), 0);
  assert.equal((await db.doc("billing_ledger/c62_u-old").get()).exists, false);
  const fresh = new Date(NOW.getTime() - 60 * 1000).toISOString();
  assert.equal((await fee519(p, before, after, "t519-new", {eventTime: fresh})).outcome, "counted");
  assert.equal((await fee519(p, before, after, "t519-new", {eventTime: fresh})).outcome, "same_event");
  assert.equal(await deferred("x", "c62"), 500);
});

test("TAS-519 (ح): off: no write, the would-be fee is returned (and logged)", async () => {
  await db.doc("config/billing").set({serverCountsDelegates: false});
  await setCo("x", "c63", {type: "Product"});
  const r = await fee519(delPath("x", "c63", "u-offfee"), {status: "pending", version: 0},
    web("u-offfee", {version: 1, isDeductedFromCompany: true}), "t519-off");
  assert.equal(r.outcome, "off");
  assert.equal(r.fee, 500);
  assert.equal(await deferred("x", "c63"), 0);
  await db.doc("config/billing").set({serverCountsDelegates: true});
});
