/**
 * TAS-824: staff decide a device-change request (device_unbind_requests) only
 * while it is pending. The server closes requests (completed / cancelled with
 * superseded_by_bind); an old HR / admin build that does a blind update must
 * not reopen a closed request as approved. Status is a whitelist:
 * pending -> approved | rejected, nothing else. Since TAS-873 a request that
 * is not pending is read-only for clients. Fake data only.
 *
 * npm run test:rules:tas824
 */
const {test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {doc, setDoc, updateDoc} = require("firebase/firestore");

const ORG1 = "seed-fake-tas824-org1";
const ORG2 = "seed-fake-tas824-org2";
const CO1 = "seed-fake-tas824-co1";
const CO2 = "seed-fake-tas824-co2";
const STAFF = {firebase: {sign_in_provider: "password"}};
const COLL = "device_unbind_requests";

const users = {
  // company staff of the request's company
  sup1: {role: "company_supervisor", organizationUID: ORG1, companyUID: CO1},
  // org staff of the request's chain
  oa1: {role: "organization-admin", organizationUID: ORG1},
  // admin of a second chain, reaches the request through scopeKeys only
  oa2: {role: "organization-admin", organizationUID: ORG2},
  sa: {role: "super-admin"},
};

const base = {
  delegateUid: "seed-fake-tas824-d1", delegateName: "fake tas824",
  organizationUID: ORG1, companyUID: CO1,
  scopeKeys: [`co:${CO1}`, `co:${CO2}`, `org:${ORG1}`, `org:${ORG2}`],
};

const seeds = {
  pending: {...base, status: "pending"},
  superseded: {...base, status: "cancelled", cancelledReason: "superseded_by_bind"},
  completed: {...base, status: "completed"},
  rejected: {...base, status: "rejected"},
  approved: {...base, status: "approved"},
};

let env;
const as = (uid) => env.authenticatedContext(uid, STAFF).firestore();
const ref = (uid, id) => doc(as(uid), `${COLL}/${id}`);

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas824",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
});

after(async () => {
  if (env) await env.cleanup();
});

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

const decision = (status, by) => ({status, resolvedBy: by, resolvedByName: "fake", notifyByServer: true});

test("pending -> approved / rejected works for company staff, org staff, scopeKeys and global staff", async () => {
  await assertSucceeds(updateDoc(ref("sup1", "pending"), decision("approved", "sup1")));
  for (const uid of ["oa1", "oa2", "sa"]) {
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), `${COLL}/pending`), seeds.pending));
    await assertSucceeds(updateDoc(ref(uid, "pending"), decision("rejected", uid)));
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), `${COLL}/pending`), seeds.pending));
    await assertSucceeds(updateDoc(ref(uid, "pending"), decision("approved", uid)));
  }
});

test("a request the server closed cannot be approved again (the TAS-824 bug)", async () => {
  for (const uid of ["sup1", "oa1", "oa2", "sa"]) {
    await assertDeniedByRule(updateDoc(ref(uid, "superseded"), decision("approved", uid)));
    await assertDeniedByRule(updateDoc(ref(uid, "completed"), decision("approved", uid)));
    await assertDeniedByRule(updateDoc(ref(uid, "rejected"), decision("approved", uid)));
  }
});

test("a decided request cannot be flipped or reopened", async () => {
  await assertDeniedByRule(updateDoc(ref("sup1", "approved"), decision("rejected", "sup1")));
  await assertDeniedByRule(updateDoc(ref("oa1", "superseded"), {status: "pending"}));
  await assertDeniedByRule(updateDoc(ref("oa1", "completed"), {status: "pending"}));
  await assertDeniedByRule(updateDoc(ref("sa", "rejected"), {status: "pending"}));
});

test("staff cannot write a server status (completed / cancelled) or an unknown one", async () => {
  await assertDeniedByRule(updateDoc(ref("sup1", "pending"), {status: "completed"}));
  await assertDeniedByRule(updateDoc(ref("oa1", "pending"), {status: "cancelled"}));
  await assertDeniedByRule(updateDoc(ref("sa", "pending"), {status: "Approved"}));
  await assertDeniedByRule(updateDoc(ref("sa", "approved"), {status: "completed"}));
});

// TAS-873: a decided or closed request is read-only for clients, even for an
// update that does not touch status. A pending request still takes a plain field.
test("an update that does not touch status works only while the request is pending", async () => {
  await assertDeniedByRule(updateDoc(ref("sup1", "superseded"), {adminNote: "fake note"}));
  await assertDeniedByRule(updateDoc(ref("oa1", "approved"), {adminNote: "fake note"}));
  await assertDeniedByRule(updateDoc(ref("oa1", "completed"), {status: "completed", adminNote: "x"}));
  await assertSucceeds(updateDoc(ref("oa1", "pending"), {adminNote: "fake note"}));
});

test("the rest of the update rule is unchanged: scope fields stay locked", async () => {
  await assertDeniedByRule(updateDoc(ref("sup1", "pending"), {...decision("approved", "sup1"), companyUID: CO2}));
  await assertDeniedByRule(updateDoc(ref("oa1", "pending"), {...decision("approved", "oa1"), scopeKeys: []}));
});
