/**
 * Emulator test (TAS-1187): who may get a branch map, that each picture is
 * asked for once, and which branch document is used. Storage and the map
 * provider are fakes; Firestore is real.
 *
 *   npm --prefix functions run build && bash scripts/emulators_exec.sh --only firestore \
 *     --project demo-tas1187 "node --test functions/test/branch_stamp_map.emulator.test.js"
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const {getStorage} = require("firebase-admin/storage");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const ORG = "seed-fake-tas1187-org";
const OTHER = "seed-fake-tas1187-other";

function png() {
  const b = Buffer.alloc(300);
  Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]).copy(b);
  b.writeUInt32BE(480, 16);
  b.writeUInt32BE(500, 20);
  return b;
}

test("getBranchStampMap", {skip: !live}, async (t) => {
  process.env.GEOAPIFY_KEY = "emulator-only-key";
  if (!getApps().length) {
    initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas1187", storageBucket: "demo-tas1187.appspot.com"});
  }
  const stored = new Map();
  t.mock.method(getStorage(), "bucket", () => ({file: (path) => ({
    exists: async () => [stored.has(path)],
    download: async () => [stored.get(path)],
    save: async (bytes) => void stored.set(path, bytes),
  })}));
  let asked = 0;
  let answer = () => new Response(png(), {status: 200});
  const realFetch = globalThis.fetch;
  t.mock.method(globalThis, "fetch", async (url, init) => {
    if (!String(url).startsWith("https://maps.geoapify.com/")) return realFetch(url, init);
    asked++;
    return answer();
  });

  const {getBranchStampMap} = require("../lib/branch_stamp_map");
  const db = getFirestore();
  await db.doc(`organizations/${ORG}/branches/b1`).set({location: {latitude: 30.0444, longitude: 31.2357}});
  await db.doc(`organizations/${ORG}/branches/stub`).set({branchName: "Fake stub"});
  await db.doc("branches/stub").set({organizationUID: ORG, location: {latitude: 30.1, longitude: 31.3}});
  await db.doc(`organizations/${ORG}/branches/foreign`).set({branchName: "Fake foreign"});
  await db.doc("branches/foreign").set({organizationUID: OTHER, location: {latitude: 30.2, longitude: 31.4}});
  await db.doc("delegate_memberships/d-many").set({orgIds: [ORG]});

  const as = (uid, token) => ({auth: {uid, token}});
  const member = as("d1", {role: "delegate", delegateId: "d1", orgId: ORG});
  const get = (branchId, ctx) => getBranchStampMap.run({organizationId: ORG, branchId}, ctx);
  const errOf = async (p) => p.then(() => "ok", (e) => e.code);

  assert.equal(await errOf(get("b1", {})), "unauthenticated");
  assert.equal(await errOf(get("b1", as("a", {firebase: {sign_in_provider: "anonymous"}}))), "unauthenticated");
  assert.equal(await errOf(get("b1", as("d2", {role: "delegate", delegateId: "d2", orgId: OTHER}))), "permission-denied");
  assert.equal(await errOf(get("b1", as("h2", {role: "hr", orgId: OTHER}))), "permission-denied");
  assert.equal(await errOf(get("", member)), "invalid-argument");
  assert.equal(asked, 0);

  // A failing provider is not kept.
  answer = () => new Response("busy", {status: 429});
  assert.equal(await errOf(get("b1", member)), "unavailable");
  assert.equal(stored.size, 0);
  answer = () => new Response(png(), {status: 200});

  const first = await get("b1", member);
  assert.equal(first.map.latitude, 30.0445);
  assert.equal(first.map.data, png().toString("base64"));
  assert.equal(asked, 2);
  // Kept: chain members by claim, by membership record, and global staff.
  assert.deepEqual(await get("b1", member), first);
  assert.deepEqual(await get("b1", as("d-many", {role: "delegate", delegateId: "d-many", orgId: OTHER})), first);
  assert.deepEqual(await get("b1", as("s", {role: "superAdmin"})), first);
  assert.deepEqual(await get("b1", as("ts", {role: "technical_support"})), first);
  assert.equal(asked, 2);

  assert.equal((await get("stub", member)).map.latitude, 30.1);
  assert.deepEqual(await get("foreign", member), {map: null});
  assert.deepEqual(await get("missing", member), {map: null});
  assert.equal(asked, 3);
});
