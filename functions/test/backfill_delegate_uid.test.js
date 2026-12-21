/**
 * TAS-540: backfill of `uid` on nested delegate copies. Fake data only.
 *   unit:     cd functions && npm run build && node --test test/backfill_delegate_uid.test.js
 *   emulator: npm run test:scripts:tas540   (repo root)
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const S = require("../scripts/backfill-delegate-uid");

const live = !!process.env.FIRESTORE_EMULATOR_HOST;
const L = S.loadLogic();
const P = (org, co, id) => `organizations/${org}/companies/${co}/delegates/${id}`;
const copy = (org, co, id, data) => ({path: P(org, co, id), id, data});

test("parseArgs: dry run by default; --name=value only", () => {
  const a = S.parseArgs(["--project", "tashil-dev"]);
  assert.equal(a.apply, false);
  assert.equal(a.batchSize, 20);
  assert.equal(S.parseArgs(["--project=tashil-dev", "--apply", "--expect=3", "--batch-size=5"]).expect, "3");
  assert.throws(() => S.parseArgs(["--project=tashil-dev", "--expect", "3"]), /Unknown argument/);
  assert.throws(() => S.parseArgs(["--project=tashil-dev", "--batch-size=0"]), /batch-size/);
});

test("classify: writes only identity copies with no uid that are not deleted", () => {
  const {counts, writes} = S.classify(L, [
    copy("o1", "c1", "d1", {uid: "d1", fullName: "A"}),
    copy("o1", "c2", "d1", {fullName: "A", status: "active"}), // write
    copy("o1", "c3", "d1", {uid: "  ", phoneNumber: "010", status: "suspended"}), // write (blank uid)
    copy("o1", "c4", "d1", {uid: "other", fullName: "A"}), // different uid: never changed
    copy("o1", "c5", "d1", {boundDeviceId: "x"}), // ghost
    copy("o1", "c6", "d1", {fullName: "A", status: "deleted"}),
    copy("o1", "c7", "d1", {fullName: "A", status: "Archived"}),
    copy("o1", "c8", "d1", {fullName: "A", status: "removed"}),
    {path: "companies/c9/delegates/d1", id: "d1", data: {fullName: "A"}}, // not under organizations/
  ]);
  assert.deepEqual(writes.map((w) => w.path), [P("o1", "c2", "d1"), P("o1", "c3", "d1")]);
  assert.equal(counts.copies, 9);
  assert.equal(counts.uidSame, 1);
  assert.equal(counts.uidDifferent, 1);
  assert.equal(counts.ghost, 1);
  assert.deepEqual(counts.deletedByStatus, {deleted: 1, archived: 1, removed: 1});
  assert.equal(counts.outsideOrganizations, 1);
  assert.equal(counts.toWrite, 2);
  assert.deepEqual(counts.toWriteByStatus, {active: 1, suspended: 1});
});

test("measureImpact: paid-chain copies, public id change, new collision, folder readers", () => {
  const {byId} = S.classify(L, [
    // d1: old copy in a paid chain with a smaller code; same person.
    copy("free", "c1", "d1", {uid: "d1", fullName: "A", phoneNumber: "01011112222", delegatePublicId: "DEL-0500", status: "active"}),
    copy("paid", "c2", "d1", {fullName: "A", phoneNumber: "01011112222", delegatePublicId: "DEL-0100", status: "active"}),
    // d2: old copy in a free chain, another person (other national ID).
    copy("free", "c1", "d2", {uid: "d2", fullName: "B", nationalityID: "29001010000001", status: "active"}),
    copy("free", "c3", "d2", {fullName: "C", nationalityID: "29001010000002", status: "active"}),
  ]);
  const impact = S.measureImpact(L, byId, {
    freeChains: new Set(["free"]), freeChainOrgUids: ["free"], users: new Map(), requests: new Map(),
  });
  assert.deepEqual(impact, {
    delegates: 2, paidChainCopies: 1, paidChainDelegates: 1,
    publicIdChanges: 1, newCollisions: 1, folderReadersGrow: 2,
  });
});

test("measureImpact: a name-only copy first does not hide a collision; it is never one itself", () => {
  const ctx = {freeChains: new Set(["o"]), freeChainOrgUids: ["o"], users: new Map(), requests: new Map()};
  const hit = S.classify(L, [
    copy("o", "a", "d3", {uid: "d3", fullName: "A"}),
    copy("o", "b", "d3", {uid: "d3", fullName: "B", nationalityID: "29001010000001"}),
    copy("o", "c", "d3", {fullName: "C", nationalityID: "29001010000002", status: "active"}),
  ]);
  assert.equal(S.measureImpact(L, hit.byId, ctx).newCollisions, 1);
  const none = S.classify(L, [
    copy("o", "a", "d4", {uid: "d4", fullName: "A", nationalityID: "29001010000003"}),
    copy("o", "b", "d4", {fullName: "A", status: "active"}),
  ]);
  assert.equal(S.measureImpact(L, none.byId, ctx).newCollisions, 0);
});

test("checkApply: --expect must match; prod needs it; open impact needs --accept-impact", () => {
  const counts = {toWrite: 3};
  const none = {paidChainCopies: 0, publicIdChanges: 0, newCollisions: 0};
  assert.doesNotThrow(() => S.checkApply({apply: false, project: "practice-firebase-72df1"}, counts, none));
  assert.throws(() => S.checkApply({apply: true, project: "practice-firebase-72df1"}, counts, none), /--expect/);
  assert.throws(() => S.checkApply({apply: true, project: "tashil-dev", expect: "2"}, counts, none), /does not match 3/);
  assert.doesNotThrow(() => S.checkApply({apply: true, project: "tashil-dev", expect: "3"}, counts, none));
  const open = {...none, newCollisions: 1};
  assert.throws(() => S.checkApply({apply: true, project: "tashil-dev", expect: "3"}, counts, open), /accept-impact/);
  assert.doesNotThrow(() => S.checkApply({apply: true, project: "tashil-dev", expect: "3", acceptImpact: true}, counts, open));
});

test("emulator: dry run writes nothing, apply writes, second run writes nothing, revert; readers and public id follow", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas540"});
  const db = getFirestore();
  const {syncFolderReaders} = require("../lib/storage_folder_readers");
  const {enforceSinglePublicId} = require("../lib/delegate_public_id");
  const id = "seed-fake-tas540-old";
  await db.doc("config/subscriptions").set({freeChainOrgUids: ["seed-fake-tas540-free"]});
  await db.doc("organizations/seed-fake-tas540-free").set({name: "free", fake: true});
  await db.doc("organizations/seed-fake-tas540-paid").set({name: "paid", fake: true});
  const newer = P("seed-fake-tas540-free", "c1", id);
  const old = P("seed-fake-tas540-paid", "c2", id);
  const ghost = P("seed-fake-tas540-paid", "c3", id);
  const gone = P("seed-fake-tas540-paid", "c4", id);
  await db.doc(newer).set({uid: id, fullName: "Old Fake", phoneNumber: "01012345678", delegatePublicId: "DEL-0900", status: "active"});
  await db.doc(old).set({fullName: "Old Fake", phoneNumber: "01012345678", delegatePublicId: "DEL-0200", status: "active"});
  await db.doc(ghost).set({boundDeviceId: "dev"});
  await db.doc(gone).set({fullName: "Old Fake", status: "deleted"});
  await db.doc(`users/${id}`).set({role: "delegate", delegatePublicId: "DEL-0900"});

  const before = await syncFolderReaders(db, id);
  assert.deepEqual(before.readers.readOrganizationUIDs, ["seed-fake-tas540-free"]);

  const dry = await S.scan(db, L);
  assert.equal(dry.counts.toWrite, 1);
  assert.equal(dry.counts.ghost, 1);
  assert.deepEqual(dry.counts.deletedByStatus, {deleted: 1});
  assert.deepEqual(dry.impact, {
    delegates: 1, paidChainCopies: 1, paidChainDelegates: 1, publicIdChanges: 1, newCollisions: 0, folderReadersGrow: 1,
  });
  assert.equal((await db.doc(old).get()).get("uid"), undefined, "dry run writes nothing");

  // A copy changed after the scan is skipped, not overwritten.
  const changed = P("seed-fake-tas540-paid", "c5", id);
  await db.doc(changed).set({fullName: "Old Fake", status: "active"});
  const scan2 = await S.scan(db, L);
  await db.doc(changed).update({note: "touched"});
  const res = await S.applyWrites(db, scan2.writes, {batchSize: 1, pauseMs: 0});
  assert.deepEqual(res, {written: 1, skippedChanged: 1, batches: 2, writtenEntries: [{path: old, id}]});
  assert.equal((await db.doc(old).get()).get("uid"), id);
  assert.equal((await db.doc(ghost).get()).get("uid"), undefined);
  assert.equal((await db.doc(gone).get()).get("uid"), undefined);
  assert.equal((await db.doc(changed).get()).get("uid"), undefined);
  await db.doc(changed).delete();

  // Idempotent.
  const again = await S.scan(db, L);
  assert.equal(again.counts.toWrite, 0);

  // What the uid queries see now: folder readers gain the paid chain, the
  // oldest code wins everywhere, and the expiry job's uid query finds the copy.
  const after = await syncFolderReaders(db, id);
  assert.deepEqual(after.readers.readOrganizationUIDs, ["seed-fake-tas540-free", "seed-fake-tas540-paid"]);
  assert.deepEqual(after.readers.readCompanyUIDs, ["c1", "c2"]);
  assert.equal((await enforceSinglePublicId(db, id)).code, "DEL-0200");
  assert.equal((await db.doc(`users/${id}`).get()).get("delegatePublicId"), "DEL-0200");
  const holdQuery = await db.collectionGroup("delegates").where("uid", "in", [id]).get();
  assert.ok(holdQuery.docs.some((d) => d.ref.path === old));

  // Revert removes only the uid this run wrote.
  const r = await S.revertWrites(db, [{path: old, id}, {path: newer, id: "someone-else"}], {apply: true});
  assert.deepEqual(r, {planned: 2, reverted: 1, skippedChanged: 1});
  assert.equal((await db.doc(old).get()).get("uid"), undefined);
  assert.equal((await db.doc(newer).get()).get("uid"), id);
});
