/**
 * TAS-873: after TAS-824 staff could still edit any field that is not status
 * on a request that is no longer pending (for example requestedDeviceId or
 * reason on an approved request the server has not consumed yet, which moves
 * the approval to another device or turns it into an admin reset). Now:
 * - requestedDeviceId, reason and createdAt are locked on every request;
 * - a request that is not pending is read-only for clients (the server closes
 *   it with the Admin SDK).
 * The HR / admin decision maps (lib/core/services/device_binding_service.dart
 * approveUnbindRequest / rejectUnbindRequest) still work on a pending request.
 * Fake data only.
 *
 * npm run test:rules:tas873
 */
const {test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {doc, setDoc, updateDoc, serverTimestamp, Timestamp} = require("firebase/firestore");

const ORG1 = "seed-fake-tas873-org1";
const ORG2 = "seed-fake-tas873-org2";
const CO1 = "seed-fake-tas873-co1";
const CO2 = "seed-fake-tas873-co2";
const STAFF = {firebase: {sign_in_provider: "password"}};
const COLL = "device_unbind_requests";
const ADMIN_RESET_REASON = "فك الربط من الإدارة";

const users = {
  sup1: {role: "company_supervisor", organizationUID: ORG1, companyUID: CO1}, // company staff
  oa1: {role: "organization-admin", organizationUID: ORG1}, // chain staff
  oa2: {role: "organization-admin", organizationUID: ORG2}, // reaches it through scopeKeys only
  sa: {role: "super-admin"}, // global staff
};
const STAFF_UIDS = Object.keys(users);

const base = {
  delegateUid: "seed-fake-tas873-d1", delegateName: "fake tas873",
  organizationUID: ORG1, companyUID: CO1,
  scopeKeys: [`co:${CO1}`, `co:${CO2}`, `org:${ORG1}`, `org:${ORG2}`],
  requestedDeviceId: "seed-fake-tas873-device-a",
  reason: "fake reason",
  createdAt: Timestamp.fromMillis(1765000000000),
};

const seeds = {
  pending: {...base, status: "pending"},
  approved: {...base, status: "approved", resolvedBy: "sa", resolvedByName: "fake"},
  adminReset: {...base, status: "approved", requestedDeviceId: "", reason: "fake reason"},
  completed: {...base, status: "completed", consumedDeviceId: "seed-fake-tas873-device-a"},
  cancelled: {...base, status: "cancelled", cancelledReason: "superseded_by_bind"},
  rejected: {...base, status: "rejected", rejectReason: "fake"},
};
const CLOSED = ["approved", "completed", "cancelled", "rejected"];

let env;
const as = (uid) => env.authenticatedContext(uid, STAFF).firestore();
const ref = (uid, id) => doc(as(uid), `${COLL}/${id}`);

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas873",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
});

after(async () => {
  if (env) await env.cleanup();
});

const reseed = (id) => env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), `${COLL}/${id}`), seeds[id]));

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, data] of Object.entries(users)) {
      await setDoc(doc(db, `users/${uid}`), {...data, fake: true});
    }
    for (const [id, data] of Object.entries(seeds)) {
      await setDoc(doc(db, `${COLL}/${id}`), data);
    }
  });
});

// The exact maps the app writes (device_binding_service.dart).
const approveMap = (uid) => ({
  status: "approved", resolvedAt: serverTimestamp(), resolvedBy: uid, resolvedByName: "fake", notifyByServer: true,
});
const rejectMap = (uid) => ({
  status: "rejected", rejectReason: "fake reject", resolvedAt: serverTimestamp(),
  resolvedBy: uid, resolvedByName: "fake", notifyByServer: true,
});

test("pending: approve and reject with the app's maps work for every staff scope", async () => {
  for (const uid of STAFF_UIDS) {
    await reseed("pending");
    await assertSucceeds(updateDoc(ref(uid, "pending"), approveMap(uid)));
    await reseed("pending");
    await assertSucceeds(updateDoc(ref(uid, "pending"), rejectMap(uid)));
  }
});

test("pending: requestedDeviceId, reason and createdAt are locked, alone or inside a decision", async () => {
  for (const uid of STAFF_UIDS) {
    await assertDeniedByRule(updateDoc(ref(uid, "pending"), {requestedDeviceId: "seed-fake-tas873-device-b"}));
    await assertDeniedByRule(updateDoc(ref(uid, "pending"), {reason: ADMIN_RESET_REASON}));
    await assertDeniedByRule(updateDoc(ref(uid, "pending"), {createdAt: Timestamp.fromMillis(1)}));
    await assertDeniedByRule(updateDoc(ref(uid, "pending"),
      {...approveMap(uid), requestedDeviceId: "", reason: ADMIN_RESET_REASON}));
  }
});

test("a request that is not pending is read-only: device, reason, resolver and server fields", async () => {
  const edits = [
    {requestedDeviceId: "seed-fake-tas873-device-b"},
    {reason: ADMIN_RESET_REASON},
    {resolvedBy: "someone-else"},
    {resolvedByName: "someone else"},
    {resolvedAt: serverTimestamp()},
    {consumedAt: serverTimestamp()},
    {cancelledReason: "fake"},
    {supersededBy: "fake"},
    {adminNote: "fake note"},
  ];
  for (const uid of STAFF_UIDS) {
    for (const id of CLOSED) {
      for (const edit of edits) {
        await assertDeniedByRule(updateDoc(ref(uid, id), edit));
      }
    }
  }
});

test("an approved request with an empty device cannot be turned into an admin reset", async () => {
  for (const uid of STAFF_UIDS) {
    await assertDeniedByRule(updateDoc(ref(uid, "adminReset"), {reason: ADMIN_RESET_REASON}));
  }
});
