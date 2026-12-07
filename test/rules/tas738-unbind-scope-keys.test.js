/**
 * TAS-738 (user decision 2026-12-07): a device-change request of a delegate
 * in several chains is seen and approved by the admin of every chain and the
 * staff of every company of the delegate, through `scopeKeys`
 * (`org:<id>` / `co:<id>`), which only the server writes. Old requests
 * without the field keep working by organizationUID / companyUID.
 * Fake data only.
 *
 * npm run test:rules:tas738
 */
const {test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails, assertDeniedByRule} = require("./_rules_testing");
const {collection, doc, getDoc, getDocs, query, setDoc, updateDoc, where} = require("firebase/firestore");

const ORG1 = "seed-fake-tas738-org1";
const ORG2 = "seed-fake-tas738-org2";
const ORG3 = "seed-fake-tas738-org3";
const CO1 = "seed-fake-tas738-co1";
const CO2 = "seed-fake-tas738-co2";
const CO3 = "seed-fake-tas738-co3";
const STAFF = {firebase: {sign_in_provider: "password"}};
const COLL = "device_unbind_requests";

const users = {
  oa1: {role: "organization-admin", organizationUID: ORG1},
  oa2: {role: "organization-admin", organizationUID: ORG2},
  oa3: {role: "organization-admin", organizationUID: ORG3},
  oa1co: {role: "organization-admin", organizationUID: ORG1, companyUID: CO1},
  sup2: {role: "company_supervisor", organizationUID: ORG2, companyUID: CO2},
  hr3: {role: "hr", organizationUID: ORG3, companyUID: CO3},
};

// The login wrote the primary (org2 / co2); the delegate is also in org1 / co1.
const multi = {
  delegateUid: "seed-fake-tas738-d1", delegateName: "fake tas738", status: "pending",
  organizationUID: ORG2, companyUID: CO2,
  scopeKeys: [`co:${CO1}`, `co:${CO2}`, `org:${ORG1}`, `org:${ORG2}`],
};
// A request from before TAS-738: no scopeKeys.
const legacy = {
  delegateUid: "seed-fake-tas738-d2", status: "pending", organizationUID: ORG1, companyUID: CO1,
};

let env;
const as = (uid) => env.authenticatedContext(uid, STAFF).firestore();
const listByKey = (db, key) => getDocs(query(collection(db, COLL),
  where("scopeKeys", "array-contains", key), where("status", "==", "pending")));

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas738",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.deploy.rules"), "utf8")},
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
    await setDoc(doc(db, `${COLL}/multi`), multi);
    await setDoc(doc(db, `${COLL}/legacy`), legacy);
  });
});

test("the admin of a second chain lists and reads the request by its chain key", async () => {
  await assertSucceeds(listByKey(as("oa1"), `org:${ORG1}`));
  await assertSucceeds(getDoc(doc(as("oa1"), `${COLL}/multi`)));
  const snap = await listByKey(as("oa1"), `org:${ORG1}`);
  if (snap.size !== 1) throw new Error(`expected 1 request, got ${snap.size}`);
});

test("the primary chain's admin still sees it, by key and by organizationUID", async () => {
  await assertSucceeds(listByKey(as("oa2"), `org:${ORG2}`));
  await assertSucceeds(getDocs(query(collection(as("oa2"), COLL),
    where("organizationUID", "==", ORG2), where("status", "==", "pending"))));
});

test("an org admin with a company lists by its company key", async () => {
  await assertSucceeds(listByKey(as("oa1co"), `co:${CO1}`));
});

test("a company supervisor of the delegate's company lists by its company key", async () => {
  await assertSucceeds(listByKey(as("sup2"), `co:${CO2}`));
});

test("a chain or company the delegate is not in is refused", async () => {
  await assertFails(listByKey(as("oa3"), `org:${ORG1}`));
  const own = await listByKey(as("oa3"), `org:${ORG3}`);
  if (own.size !== 0) throw new Error("org3 must see nothing");
  await assertDeniedByRule(getDoc(doc(as("oa3"), `${COLL}/multi`)));
  await assertDeniedByRule(getDoc(doc(as("hr3"), `${COLL}/multi`)));
  await assertFails(listByKey(as("hr3"), `co:${CO1}`));
});

test("the admin of a second chain approves the request", async () => {
  await assertSucceeds(updateDoc(doc(as("oa1"), `${COLL}/multi`), {status: "approved", approvedBy: "oa1"}));
});

test("nobody widens or narrows scopeKeys on update", async () => {
  await assertDeniedByRule(updateDoc(doc(as("oa1"), `${COLL}/multi`),
    {scopeKeys: [`org:${ORG1}`, `org:${ORG3}`]}));
  await assertDeniedByRule(updateDoc(doc(as("oa2"), `${COLL}/multi`), {scopeKeys: []}));
});

test("a client cannot write scopeKeys on create", async () => {
  const delegate = env.authenticatedContext("seed-fake-tas738-d3", {}).firestore();
  await assertFails(setDoc(doc(delegate, `${COLL}/new1`), {
    delegateUid: "seed-fake-tas738-d3", status: "pending", organizationUID: ORG1, companyUID: CO1,
    scopeKeys: [`org:${ORG3}`],
  }));
  await assertFails(setDoc(doc(as("oa1"), `${COLL}/new2`), {
    delegateUid: "seed-fake-tas738-d3", status: "approved", organizationUID: ORG1, companyUID: CO1,
    scopeKeys: [`org:${ORG3}`],
  }));
  // The same approved request without the field is still allowed.
  await assertSucceeds(setDoc(doc(as("oa1"), `${COLL}/new3`), {
    delegateUid: "seed-fake-tas738-d3", status: "approved", organizationUID: ORG1, companyUID: CO1,
  }));
});

test("an old request without scopeKeys still reads by organizationUID", async () => {
  await assertSucceeds(getDocs(query(collection(as("oa1"), COLL),
    where("organizationUID", "==", ORG1), where("status", "==", "pending"))));
  await assertSucceeds(getDoc(doc(as("oa1"), `${COLL}/legacy`)));
  await assertFails(getDoc(doc(as("oa2"), `${COLL}/legacy`)));
});
