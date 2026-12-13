/**
 * TAS-901: the super admin's bulk logout writes the company stamp and the
 * delegate flags in every chain of the company. A company admin may not
 * write the stamp (companyAdminEditOk). Fake data only.
 *
 * npm run test:rules:tas901
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {doc, setDoc, updateDoc, serverTimestamp, deleteField} = require("firebase/firestore");

const ORG_A = "seed-fake-tas901-org-a";
const ORG_B = "seed-fake-tas901-org-b";
const CO = "seed-fake-tas901-co";
const staff = {
  "sa": {role: "super-admin"},
  "admin-a": {role: "company-admin", organizationUID: ORG_A, companyUID: CO},
};
let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas901",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(staff)) await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    for (const org of [ORG_A, ORG_B]) {
      await setDoc(doc(db, `organizations/${org}`), {name: "Fake", fake: true});
      await setDoc(doc(db, `organizations/${org}/companies/${CO}`), {name: "Fake Co", fake: true});
      await setDoc(doc(db, `organizations/${org}/companies/${CO}/delegates/d1`), {
        companyUID: CO, organizationUID: org, status: "active", fake: true,
      });
    }
  });
});

after(async () => env && env.cleanup());

const as = (uid) => env.authenticatedContext(uid).firestore();
const stamp = () => ({
  delegatesForceLogoutAt: serverTimestamp(),
  forceLogoutReason: "Fake TAS-901 reason",
  forceLogoutBy: "sa",
});
const mark = () => ({
  requireReLogin: true,
  forceLogoutAt: serverTimestamp(),
  forceLogoutReason: "Fake TAS-901 reason",
  forceLogoutCode: deleteField(),
  forceLogoutBy: "sa",
});

describe("TAS-901 bulk logout writes in every chain", () => {
  for (const org of [ORG_A, ORG_B]) {
    test(`super admin stamps the company and marks delegates in ${org}`, async () => {
      await assertSucceeds(updateDoc(doc(as("sa"), `organizations/${org}/companies/${CO}`), stamp()));
      await assertSucceeds(updateDoc(doc(as("sa"), `organizations/${org}/companies/${CO}/delegates/d1`), mark()));
    });
  }

  test("a company admin cannot write the company logout stamp", async () => {
    await assertDeniedByRule(updateDoc(doc(as("admin-a"), `organizations/${ORG_A}/companies/${CO}`), stamp()));
  });
});
