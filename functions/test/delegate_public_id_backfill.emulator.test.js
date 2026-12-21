/**
 * Emulator test (TAS-501): delegatePublicId backfill script and the trigger
 * finding copies with no `uid` field.
 *   npm --prefix functions run build && bash scripts/emulators_exec.sh --only firestore \
 *     --project demo-tas501 "node --test --test-concurrency=1 functions/test/delegate_public_id_backfill.emulator.test.js"
 *   (or: npm run test:scripts:tas501)
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const P = (org, co, id) => `organizations/${org}/companies/${co}/delegates/${id}`;
const nid = (n) => `290010101${String(n).padStart(5, "0")}`;
const act = (n, extra = {}) => ({companyUID: "CO", fullName: "مندوب وهمي", status: "active", nationalityID: nid(n), ...extra});

test("(هـ) guards: prod needs the allow flag even for the dry run", () => {
  const {parseArgs} = require("../scripts/backfill-delegate-public-id");
  assert.throws(() => parseArgs(["--project", "practice-firebase-72df1"]), /allow-list/);
  assert.equal(parseArgs(["--project", "practice-firebase-72df1",
    "--allow-prod-project=practice-firebase-72df1"]).apply, false);
  assert.throws(() => parseArgs(["--project", "tashil-dev", "--bogus"]), /Unknown option/);
  assert.equal(parseArgs(["--project", "tashil-dev", "--apply", "--include-multi-code"]).includeMultiCode, true);
});

test("backfill script and trigger on the emulator", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas501"});
  const db = getFirestore();
  const logic = require("../lib/delegate_public_id_logic");
  const identity = require("../lib/delegate_identity");
  const fns = require("../lib/delegate_public_id");
  const {dryRun, apply} = require("../scripts/backfill-delegate-public-id");
  const set = (path, data) => db.doc(path).set(data);
  const code = async (path) => (await db.doc(path).get()).get("delegatePublicId");
  const counter = async () => (await db.doc("counters/delegates").get()).get("count");

  // chains A, B, C share CO; CO2 only in B
  for (const o of ["A", "B", "C"]) await set(`organizations/${o}`, {name: o});
  for (const o of ["A", "B", "C"]) await set(`organizations/${o}/companies/CO`, {name: "CO"});
  await set("organizations/B/companies/CO2", {name: "CO2"});
  await set("counters/delegates", {count: 7000});

  await set(P("A", "CO", "n1"), act(1, {uid: "n1"})); // new code
  await set(P("B", "CO", "n1"), {boundDeviceId: "dev"}); // device stub: never touched
  await set(P("A", "CO", "e1"), act(2, {uid: "e1", delegatePublicId: "DEL-0100"}));
  await set(P("B", "CO", "e1"), act(2, {uid: "e1"})); // takes DEL-0100
  await set(P("A", "CO", "p1"), act(3, {uid: "p1", status: "pending"})); // untouched
  await set(P("A", "CO", "a1"), act(4, {uid: "a1", status: "Active "})); // caught
  await set(P("A", "CO", "l1"), act(5)); // (ج/و) no uid
  await set(P("B", "CO", "l1"), act(5, {uid: "l1", delegatePublicId: "DEL-0200"}));
  await set(P("A", "CO", "m1"), act(6, {uid: "m1", delegatePublicId: "DEL-0300"})); // (ط/ل)
  await set(P("B", "CO", "m1"), act(6, {uid: "m1", delegatePublicId: "DEL-0301", isPrinted: true}));
  await set(P("C", "CO", "m1"), act(6, {uid: "m1"}));
  await set(P("A", "CO", "k1"), act(7)); // (ك) same id, two people, no uid
  await set(P("B", "CO2", "k1"), act(8, {companyUID: "CO2"}));
  await set(P("A", "CO", "s1"), act(9, {uid: "s1", phoneNumber: "01011111111", delegatePublicId: "DEL-0400"}));
  await set(P("B", "CO", "s1"), {companyUID: "CO", fullName: "x", status: "active", phoneNumber: "01011111111"}); // (س)
  await set(P("A", "CO", "s2"), act(10, {uid: "s2", delegatePublicId: "DEL-0500"}));
  await set(P("B", "CO", "s2"), {companyUID: "CO", fullName: "x", status: "active"}); // (س) nothing to compare
  await set(P("A", "CO", "f1"), {companyUID: "CO", firstName: "x", status: "active"}); // (ع)
  // a copy whose uid differs from its doc id belongs to its uid's group only
  await set(P("C", "CO", "q1"), act(11, {uid: "e1", delegatePublicId: "DEL-0100"}));

  // (أ) dry run: no write, counter unchanged
  const dry = await dryRun(db, logic, identity);
  assert.equal(await counter(), 7000);
  assert.equal(await code(P("B", "CO", "e1")), undefined);
  // "ok" also counts other test files' delegates on the same emulator
  const {ok: _ok, ...groups} = dry.groups;
  assert.deepEqual(groups, {missing: 5, multi_code: 1, collision_different: 1, collision_no_data: 1});
  assert.deepEqual(dry.missing, {allocate: 2, takeExisting: 3, paths: 5, withoutUid: 2, withoutDelegateSource: 5,
    printed: 0});
  assert.equal(dry.multiCode.printed, 1);
  assert.equal(dry.stats.activeNotRealButIdentity, 1, "(ع)");
  assert.equal(dry.stats.realCopiesWithoutUid, 5);
  assert.ok(dry.rows.some((r) => r.kind === "missing" && r.path === P("A", "CO", "l1") && r.newCode === "DEL-0200"),
      "(ج) shows in the report");
  assert.ok(!JSON.stringify(dry.rows).includes("2900101"), "no national IDs in the report");

  // (ب) apply (no multi-code flag)
  const keysOf = (rows, kinds) => {
    const m = new Map();
    for (const r of rows.filter((x) => kinds.includes(x.kind))) {
      if (!m.has(r.uid)) m.set(r.uid, []);
      m.get(r.uid).push(r.path);
    }
    return [...m.entries()].map(([uid, paths]) => ({uid, paths}));
  };
  const res = await apply(db, logic, fns, keysOf(dry.rows, ["missing"]));
  assert.equal(res.applied, 5);
  assert.equal(res.allocated, 2);
  assert.equal(await counter(), 7002);
  assert.match(await code(P("A", "CO", "n1")), /^DEL-700[12]$/);
  assert.equal(await code(P("B", "CO", "n1")), undefined, "stub untouched");
  assert.equal(await code(P("B", "CO", "e1")), "DEL-0100");
  assert.equal(await code(P("A", "CO", "p1")), undefined, "pending untouched");
  assert.match(await code(P("A", "CO", "a1")), /^DEL-700[12]$/);
  assert.equal(await code(P("A", "CO", "l1")), "DEL-0200", "(و)");
  assert.equal(await code(P("B", "CO", "s1")), "DEL-0400", "(س) same phone");
  assert.equal(await code(P("B", "CO", "s2")), undefined, "(س) nothing to compare");
  assert.equal(await code(P("A", "CO", "k1")), undefined, "(ك)");
  assert.equal(await code(P("B", "CO2", "k1")), undefined, "(ك)");
  assert.equal(await code(P("C", "CO", "m1")), undefined, "(ل) no flag: not touched");
  assert.equal(await code(P("B", "CO", "m1")), "DEL-0301", "(ل) valid code kept");

  // (د) second run writes nothing
  const dry2 = await dryRun(db, logic, identity);
  assert.equal(dry2.groups.missing, 0);
  const res2 = await apply(db, logic, fns, keysOf(dry2.rows, ["missing"]));
  assert.equal(res2.written, 0);
  assert.equal(await counter(), 7002);

  // (ط) with the flag: one code, re-scan clean
  await apply(db, logic, fns, keysOf(dry2.rows, ["multi_code"]), {includeMultiCode: true});
  for (const org of ["A", "B", "C"]) assert.equal(await code(P(org, "CO", "m1")), "DEL-0300");
  const dry3 = await dryRun(db, logic, identity);
  assert.equal(dry3.groups.multi_code + dry3.groups.missing, 0);
  assert.equal(await counter(), 7002);

  // trigger: run the onWrite handler on a fresh write
  const fire = async (path, beforeData) => {
    const after = await db.doc(path).get();
    const before = beforeData ? {exists: true, data: () => beforeData} : {exists: false, data: () => undefined};
    const parts = path.split("/");
    await fns.enforceSingleDelegatePublicId.run({before, after},
        {params: {orgId: parts[1], companyId: parts[3], uid: parts[5]}});
  };
  // (ز) a copy created with no uid gets a code
  await set(P("A", "CO", "z1"), act(20));
  await fire(P("A", "CO", "z1"));
  assert.equal(await code(P("A", "CO", "z1")), "DEL-7003");
  // (ح) old copy with no uid holds X; new copy with uid in chain B takes X
  await set(P("A", "CO", "h1"), act(21, {delegatePublicId: "DEL-0600"}));
  await set(P("B", "CO", "h1"), act(21, {uid: "h1"}));
  await fire(P("B", "CO", "h1"));
  assert.equal(await code(P("B", "CO", "h1")), "DEL-0600");
  assert.equal(await counter(), 7003);
  // (ي) an extra path to a missing doc is not created
  const r = await fns.enforceSinglePublicId(db, "h1", {extraPaths: [P("C", "CO", "ghost")]});
  assert.equal(r.written, 0);
  assert.equal((await db.doc(P("C", "CO", "ghost")).get()).exists, false);
  // (م) users/{uid} with a code finds a copy with no uid through companyUID
  await set(P("B", "CO", "m2"), act(22));
  await set("users/m2", {role: "delegate", companyUID: "CO", nationalityID: nid(22), delegatePublicId: "DEL-0700"});
  const userAfter = await db.doc("users/m2").get();
  await fns.enforceSingleDelegatePublicIdOnUser.run({before: {exists: false, data: () => undefined}, after: userAfter},
      {params: {uid: "m2"}});
  assert.equal(await code(P("B", "CO", "m2")), "DEL-0700");
  // (ك) the trigger only looks in the copy's own company: A's k1 gets its
  // own new code, B's k1 (another person, another company) never gets it
  await db.doc(P("A", "CO", "k1")).update({status: "approved"});
  await fire(P("A", "CO", "k1"), act(7));
  assert.equal(await code(P("A", "CO", "k1")), "DEL-7004");
  assert.equal(await code(P("B", "CO2", "k1")), undefined);
  // (ن) TAS-540 writes uid on an old copy: no code changes
  await db.doc(P("A", "CO", "l1")).update({uid: "l1"});
  await fire(P("A", "CO", "l1"), act(5, {delegatePublicId: "DEL-0200"}));
  assert.equal(await code(P("A", "CO", "l1")), "DEL-0200");
  assert.equal(await code(P("B", "CO", "l1")), "DEL-0200");
  assert.equal(await counter(), 7004);
});
