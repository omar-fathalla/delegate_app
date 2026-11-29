/**
 * TAS-503 / TAS-514: the admins and companies counters on organizations/{o} are
 * server-side only. No staff
 * of the chain (not even its admin) may write it from the client; the chain
 * admin's other writes on the doc still pass. Fake data only.
 *
 * npm run test:rules:tas503
 */
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {doc, setDoc, updateDoc, serverTimestamp, increment, writeBatch} = require("firebase/firestore");

const ORG = "seed-fake-tas503-org";
const ORG2 = "seed-fake-tas503-org2";
let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas503",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const staff = {
      "orgadmin": "organization-admin", "orgadmin-legacy": "org-admin", "marketing": "marketing",
      "supervisor": "supervisor", "hr": "hr", "accountant": "accountant", "coadmin": "company-admin",
      "techsupport": "technical_support",
    };
    for (const [uid, role] of Object.entries(staff)) {
      await setDoc(doc(db, `users/${uid}`), {role, organizationUID: ORG, companyUID: "seed-fake-tas503-co", fake: true});
    }
    await setDoc(doc(db, "users/orgadmin2"), {role: "organization-admin", organizationUID: ORG2, fake: true});
    await setDoc(doc(db, "users/super"), {role: "super-admin", fake: true});
  });
});
beforeEach(async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), `organizations/${ORG}`), {name: "Fake", admins: 1, companies: 2, fake: true});
  });
});
after(async () => env && env.cleanup());

const as = (uid) => env.authenticatedContext(uid).firestore();
const org = (db) => doc(db, `organizations/${ORG}`);

describe("admins += 1 from the client is denied for every staff role of the chain", () => {
  for (const uid of ["marketing", "supervisor", "hr", "accountant", "coadmin", "techsupport"]) {
    test(uid, () => assertDeniedByRule(updateDoc(org(as(uid)), {admins: increment(1), updatedAt: serverTimestamp()})));
  }
});

describe("the chain's admin", () => {
  test("cannot +1 admins", () => assertDeniedByRule(updateDoc(org(as("orgadmin")), {admins: increment(1)})));
  test("cannot set admins to any number", () => assertDeniedByRule(updateDoc(org(as("orgadmin")), {admins: 99})));
  test("legacy org-admin spelling cannot either", () =>
    assertDeniedByRule(updateDoc(org(as("orgadmin-legacy")), {admins: increment(1)})));
  // TAS-514: companies is server-side too (the web counts the documents).
  test("cannot write companies (+1 or any number)", async () => {
    await assertDeniedByRule(updateDoc(org(as("orgadmin")), {companies: increment(1), updatedAt: serverTimestamp()}));
    await assertDeniedByRule(updateDoc(org(as("orgadmin")), {companies: 50}));
  });
  test("still saves the printing settings", () =>
    assertSucceeds(updateDoc(org(as("orgadmin")), {printingColor: "#123456", printingTextColor: "#ffffff",
      printingCardStyle: "classic", updatedAt: serverTimestamp()})));
  test("sending admins unchanged (a cached object) passes, a different value is denied", async () => {
    await assertSucceeds(updateDoc(org(as("orgadmin")), {admins: 1, printingColor: "#111111"}));
    await assertDeniedByRule(updateDoc(org(as("orgadmin")), {admins: 2, printingColor: "#222222"}));
  });
  test("the new web create-company batch (company doc only) passes; the old one with companies +1 is denied", async () => {
    const db = as("orgadmin");
    const batch = writeBatch(db);
    batch.set(doc(db, `organizations/${ORG}/companies/seed-fake-tas503-newco`), {
      name: "Fake new", organizationUID: ORG, status: "Pending", admins: 0, delegates: 0,
      deferredPayment: 0, hasDeferredPayment: false, createdAt: serverTimestamp(), updatedAt: serverTimestamp(), fake: true,
    });
    await assertSucceeds(batch.commit());
    const old = writeBatch(db);
    old.set(doc(db, `organizations/${ORG}/companies/seed-fake-tas503-oldco`), {
      name: "Fake old", organizationUID: ORG, status: "Pending", fake: true,
    });
    old.update(org(db), {companies: increment(1), updatedAt: serverTimestamp()});
    await assertDeniedByRule(old.commit());
  });
  test("another chain's admin is denied", () =>
    assertDeniedByRule(updateDoc(org(as("orgadmin2")), {printingColor: "#000000"})));
});

describe("super admin", () => {
  test("may still write admins", () => assertSucceeds(updateDoc(org(as("super")), {admins: 3})));
  test("may still write companies", () => assertSucceeds(updateDoc(org(as("super")), {companies: 4})));
});
