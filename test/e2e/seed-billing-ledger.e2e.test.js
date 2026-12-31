/**
 * TAS-519: scripts/seed-billing-ledger.js against the Firestore emulator,
 * then the counter on the seeded people. npm run test:e2e:billing-counter
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const os = require("os");
const path = require("path");
const {deleteApp, getApps} = require("../../functions/node_modules/firebase-admin/lib/app");
const {getFirestore} = require("../../functions/node_modules/firebase-admin/lib/firestore");

let db;
let C;
let S;
const PROJECT = process.env.GCLOUD_PROJECT || "demo-billing-counter";
const delPath = (org, co, uid) => `organizations/${org}/companies/${co}/delegates/${uid}`;
const ledger = async (co, uid) => (await db.doc(`billing_ledger/${co}_${uid}`).get());
const rollback = path.join(os.tmpdir(), `seed-tas519-${process.pid}.json`);
const run = (args) => S.main(["--project", PROJECT, ...args], {db, quiet: true});

test.before(async () => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST, "run under the Firestore emulator");
  require("../../functions/lib/index.js");
  C = require("../../functions/lib/billing_counter.js");
  S = require("../../functions/scripts/seed-billing-ledger.js");
  db = getFirestore();
  await db.doc("config/subscriptions").set({freeChainOrgUids: ["sfat"]});
  await db.doc("organizations/s1").set({name: "s1"});
  await db.doc("organizations/s1/companies/sc1").set({name: "sc1", type: "Product", totalApprovedDelegates: 0, deferredPayment: 0});
  const web = (extra) => ({delegateSource: "web", chainOrigin: "web_request", ...extra});
  const docs = {
    "s-active": web({status: "active"}),
    "s-reupload": web({status: "pending", statusReason: "supervisor_id_reupload"}),
    "s-hold": web({status: "suspended", statusReason: "admin_suspend",
      holds: {admin_suspend: {at: new Date().toISOString()}}}),
    "s-legacy": web({status: "suspended", statusReason: "suspend"}),
    "s-reset": web({status: "suspended", statusReason: "billing_cycle_reset"}),
    "s-reset-hold": web({status: "suspended", statusReason: "billing_cycle_reset",
      holds: {billing_cycle_reset: {at: new Date().toISOString()}}}),
    "s-expired": web({status: "suspended", statusReason: "subscription_expired"}),
    "s-app": {status: "active", delegateSource: "app", source: "app"},
    "s-new": web({status: "pending", statusReason: "create"}),
  };
  for (const [uid, d] of Object.entries(docs)) await db.doc(delPath("s1", "sc1", uid)).set({uid, ...d});
  // An existing real count must be left alone.
  await db.doc("billing_ledger/sc1_s-active").delete();
});
test.after(async () => {
  fs.rmSync(rollback, {force: true});
  await Promise.all(getApps().map((a) => deleteApp(a)));
});

test("(م) dry run writes nothing and counts each group and skip", async () => {
  const r = await run([]);
  assert.equal(r.mode, "dry-run");
  for (const uid of ["s-active", "s-reupload", "s-hold", "s-legacy"]) {
    assert.equal((await ledger("sc1", uid)).exists, false, uid);
  }
  const mine = r.ledgers.filter((l) => l.sourcePath.startsWith("organizations/s1/"));
  assert.deepEqual(mine.map((l) => l.group).sort(), ["active", "admin_suspend_hold", "legacy_suspended", "pending_reupload"]);
  assert.ok(r.counts.skip.legacy_reset_or_expired >= 2, "(ر) legacy reset and expired skipped");
  assert.ok(r.counts.skip.reset_or_expired_hold >= 1, "(ر) reset hold skipped");
});

test("(م)/(ق)/(ر) --apply writes the four groups only, with the seed event id and the counter's target", async () => {
  assert.throws(() => S.parseArgs(["--project", PROJECT, "--apply"]), /--rollback/);
  const r = await run(["--apply", "--rollback", rollback]);
  assert.ok(r.written >= 4);
  for (const uid of ["s-active", "s-reupload", "s-hold", "s-legacy"]) {
    const l = await ledger("sc1", uid);
    assert.equal(l.exists, true, uid);
    assert.equal(l.get("lastEventId"), "seed-tas519");
    assert.equal(l.get("targetPath"), "organizations/s1/companies/sc1");
  }
  for (const uid of ["s-reset", "s-reset-hold", "s-expired", "s-app", "s-new"]) {
    assert.equal((await ledger("sc1", uid)).exists, false, uid);
  }
  assert.ok(JSON.parse(fs.readFileSync(rollback, "utf8")).ledgers.includes("billing_ledger/sc1_s-legacy"));
});

test("(ط)/(ق) after the seed: a hand suspension coming back is +0 and +0; (ر) a reset one is +1 and the fee", async () => {
  await db.doc("config/billing").set({serverCountsDelegates: true});
  const web = (uid, extra) => ({uid, status: "active", delegateSource: "web", chainOrigin: "web_request", ...extra});
  const back = await C.countBilledActivation(db, {path: delPath("s1", "sc1", "s-legacy"),
    before: {status: "suspended", statusReason: "suspend", version: 1},
    after: web("s-legacy", {version: 2, isDeductedFromCompany: true}), eventId: "seed-e1"});
  assert.equal(back.outcome, "already_counted");
  const reset = await C.countBilledActivation(db, {path: delPath("s1", "sc1", "s-reset"),
    before: {status: "suspended", statusReason: "billing_cycle_reset", version: 1},
    after: web("s-reset", {version: 2}), eventId: "seed-e2"});
  assert.equal(reset.outcome, "counted");
  // TAS-1184: the Product price of 2027 (this suite runs at the real time).
  assert.equal(reset.fee, 1000);
  const co = (await db.doc("organizations/s1/companies/sc1").get()).data();
  assert.equal(co.totalApprovedDelegates, 1);
  assert.equal(co.deferredPayment, 1000);
});

test("--revert deletes only the seed's own ledgers; a second apply never overwrites", async () => {
  // s-hold gets a real count after the seed (a new period's event, written by the counter).
  await db.doc("billing_ledger/sc1_s-hold").set({lastEventId: "real-ev"}, {merge: true});
  const again = await run(["--apply", "--rollback", rollback + ".2"]);
  assert.equal(again.written, 0, "everything already has a ledger");
  fs.rmSync(rollback + ".2", {force: true});
  const r = await run(["--revert", "--rollback", rollback]);
  assert.ok(r.deleted >= 3);
  assert.equal((await ledger("sc1", "s-active")).exists, false);
  assert.equal((await ledger("sc1", "s-hold")).get("lastEventId"), "real-ev", "a real count is kept");
});
