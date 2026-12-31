/**
 * TAS-1189: `baseChainExcluded` on a delegate copy keeps the delegate out of
 * the base chain. Company staff write it when they create the pending copy
 * and can never change or remove it afterwards. Fake data only.
 *
 *   npm run test:rules:tas1189
 */
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertFails, assertSucceeds} = require("./_rules_testing");

const CO = "co1";
const path = (org, uid) => `organizations/${org}/companies/${CO}/delegates/${uid}`;
const doc = (org, uid, extra = {}) => ({
  uid, fullName: "Fake", organizationUID: org, companyUID: CO, status: "pending",
  role: "delegate", phoneNumber: "01011111189", ...extra,
});

// Every company role, plus a supervisor whose own chain is the base chain.
const USERS = {
  supBase: {role: "supervisor", organizationUID: "base", companyUID: CO},
  admin: {role: "company-admin", organizationUID: "chainA", companyUID: CO},
  hr: {role: "hr", organizationUID: "chainA", companyUID: CO},
  chainAdmin: {role: "organization-admin", organizationUID: "chainA", companyUID: ""},
  sa: {role: "super-admin"},
};

describe("baseChainExcluded on delegate copies", () => {
  let env;
  const as = (uid) => env.authenticatedContext(uid, {
    firebase: {sign_in_provider: "password"}, ...USERS[uid],
  }).firestore();

  before(async () => {
    env = await initializeTestEnvironment({
      projectId: "demo-tas1189",
      firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.deploy.rules"), "utf8")},
    });
  });
  after(async () => env.cleanup());
  beforeEach(async () => {
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await db.doc("config/subscriptions").set({freeChainOrgUids: ["base", "chainA"]});
      for (const [uid, u] of Object.entries(USERS)) await db.doc(`users/${uid}`).set(u);
      for (const org of ["base", "chainA"]) {
        await db.doc(`organizations/${org}`).set({name: org});
        await db.doc(`organizations/${org}/companies/${CO}`).set({name: "Co"});
      }
      await db.doc(path("chainA", "marked")).set(doc("chainA", "marked", {baseChainExcluded: true}));
      await db.doc(path("chainA", "plain")).set(doc("chainA", "plain"));
    });
  });

  test("a supervisor of the base chain creates the marked copy in another company chain", async () => {
    await assertSucceeds(as("supBase").doc(path("chainA", "new1")).set(doc("chainA", "new1", {baseChainExcluded: true})));
  });

  for (const who of ["supBase", "admin", "hr", "chainAdmin"]) {
    test(`${who} cannot remove, flip or add the mark`, async () => {
      const {deleteField} = require("firebase/firestore");
      await assertFails(as(who).doc(path("chainA", "marked")).update({baseChainExcluded: false}));
      await assertFails(as(who).doc(path("chainA", "marked")).update({baseChainExcluded: deleteField()}));
      await assertFails(as(who).doc(path("chainA", "plain")).update({baseChainExcluded: true}));
    });
  }

  test("a normal edit of a marked copy still works for company staff", async () => {
    await assertSucceeds(as("admin").doc(path("chainA", "marked")).update({city: "Cairo"}));
  });

  test("the super admin may change it", async () => {
    await assertSucceeds(as("sa").doc(path("chainA", "marked")).update({baseChainExcluded: false}));
  });
});
