/**
 * TAS-612: marketing finds the delegate's supervisor phone in
 * organizations/{org}/companies/{co}/admins/{supervisorUid}. Marketing of the
 * same chain (company-bound or chain-wide) reads it; another chain's
 * marketing or delegate does not (denied by the rule, not the budget).
 * Fake data only.
 *
 * npm run test:rules:tas612
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {doc, getDoc, setDoc} = require("firebase/firestore");

const ORG = "seed-fake-tas612-org";
const OTHER = "seed-fake-tas612-other";
const CO = "seed-fake-tas612-co";
const SUP = "seed-fake-tas612-sup";
const STAFF = {firebase: {sign_in_provider: "password"}};

const users = {
  mkCo: {role: "marketing", organizationUID: ORG, companyUID: CO},
  mkChain: {role: "marketing", organizationUID: ORG},
  mkOther: {role: "marketing", organizationUID: OTHER},
  delOther: {role: "delegate", organizationUID: OTHER},
};

let env;
const as = (uid) => env.authenticatedContext(uid, STAFF).firestore();
const adminPath = `organizations/${ORG}/companies/${CO}/admins/${SUP}`;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas612",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(users)) {
      await setDoc(doc(db, `users/${uid}`), {...u, fake: true, email: `${uid}@example.com`});
    }
    await setDoc(doc(db, `organizations/${ORG}/companies/${CO}`), {name: "co", fake: true});
    await setDoc(doc(db, adminPath), {
      uid: SUP, phone: "01500061200", role: "company-admin", companyUID: CO, organizationUID: ORG, fake: true,
    });
  });
});

after(async () => env && env.cleanup());

describe("admins/{supervisorUid} read (TAS-612)", () => {
  test("company-bound marketing of the chain reads the supervisor phone", async () => {
    const snap = await assertSucceeds(getDoc(doc(as("mkCo"), adminPath)));
    if (snap.get("phone") !== "01500061200") throw new Error("phone not readable");
  });
  test("chain marketing reads it too", async () => {
    await assertSucceeds(getDoc(doc(as("mkChain"), adminPath)));
  });
  test("marketing of another chain is denied by the rule", async () => {
    await assertDeniedByRule(getDoc(doc(as("mkOther"), adminPath)));
  });
  test("a delegate of another chain is denied by the rule", async () => {
    await assertDeniedByRule(getDoc(doc(as("delOther"), adminPath)));
  });
});
