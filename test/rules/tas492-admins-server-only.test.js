/**
 * TAS-492: the rules on companies/{co}/admins do not change. Technical
 * support still cannot write admins from the app (approveDelegateDocuments
 * adds the supervisor on the server); the super-admin still can; technical
 * support may still create the company record in a new chain.
 * Fake data only.
 *
 * npm run test:rules:tas492
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {doc, setDoc} = require("firebase/firestore");

const ORG = "seed-fake-tas492-org";
const CO = "seed-fake-tas492-co";
const users = {
  "ts": {role: "technical_support"},
  "sa": {role: "super-admin"},
};
const adminRecord = {uid: "sup", name: "مشرف", phone: "01500000999", role: "company-admin",
  companyUID: CO, companyName: "شركة", organizationUID: ORG, organizationName: "سلسلة"};

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas492",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(users)) await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    await setDoc(doc(db, `organizations/${ORG}`), {name: "سلسلة"});
    await setDoc(doc(db, `organizations/${ORG}/companies/${CO}`), {name: "شركة"});
  });
});

after(async () => env && env.cleanup());

const as = (uid) => env.authenticatedContext(uid, {role: users[uid].role}).firestore();

describe("TAS-492 admins stay server / super-admin only", () => {
  test("technical support cannot create the supervisor's admins doc", () =>
    assertFails(setDoc(doc(as("ts"), `organizations/${ORG}/companies/${CO}/admins/sup`), adminRecord)));
  test("super-admin still can", () =>
    assertSucceeds(setDoc(doc(as("sa"), `organizations/${ORG}/companies/${CO}/admins/sup2`), adminRecord)));
  test("technical support may still create the company record in a new chain", () =>
    assertSucceeds(setDoc(doc(as("ts"), `organizations/${ORG}/companies/${CO}-new`), {name: "شركة", status: "active"})));
});
