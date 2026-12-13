/**
 * TAS-557: «عدد المناديب» is now a live count() on
 * organizations/{o}/companies/{c}/delegates with status in
 * [active, suspended, Active, Suspended] (web profile pages, company
 * dashboard, app company details / search). No rules change: this pins that
 * the roles that show the number may run the count, and a company admin of
 * another company or another chain may not. Fake data only.
 *
 * npm run test:rules:tas557
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertFails, assertSucceeds} = require("./_rules_testing");
const {doc, setDoc, collection, query, where, getCountFromServer} = require("firebase/firestore");

const ORG = "seed-fake-tas557-org";
const OTHER_ORG = "seed-fake-tas557-org2";
const ALPHA = "seed-fake-tas557-alpha";
const BETA = "seed-fake-tas557-beta";
const STATUSES = ["active", "suspended", "Active", "Suspended"];

const users = {
  "ca-alpha": {role: "company_admin", organizationUID: ORG, companyUID: ALPHA},
  "ca-beta": {role: "company_admin", organizationUID: ORG, companyUID: BETA},
  "oa": {role: "organization_admin", organizationUID: ORG},
  "oa-other": {role: "organization_admin", organizationUID: OTHER_ORG},
  "mkt-alpha": {role: "marketing", organizationUID: ORG, companyUID: ALPHA},
  "sa": {role: "super_admin"},
  "ts": {role: "technical_support"},
};

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas557-count",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(users)) {
      await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    }
    for (const co of [ALPHA, BETA]) {
      await setDoc(doc(db, `organizations/${ORG}/companies/${co}`), {name: co, delegates: 0, fake: true});
      let i = 0;
      for (const status of ["active", "Suspended", "pending"]) {
        await setDoc(doc(db, `organizations/${ORG}/companies/${co}/delegates/d-${co}-${i++}`), {
          status, organizationUID: ORG, companyUID: co, fake: true,
        });
      }
    }
  });
});

after(async () => env && env.cleanup());

const liveCount = (uid, co) => getCountFromServer(query(
  collection(env.authenticatedContext(uid).firestore(), `organizations/${ORG}/companies/${co}/delegates`),
  where("status", "in", STATUSES),
));

describe("TAS-557 live delegate count", () => {
  for (const uid of ["ca-alpha", "oa", "mkt-alpha", "sa", "ts"]) {
    test(`${uid} may count ALPHA's delegates`, async () => {
      const snap = await assertSucceeds(liveCount(uid, ALPHA));
      if (snap.data().count !== 2) throw new Error(`expected 2, got ${snap.data().count}`);
    });
  }

  test("a company admin of another company may not count", async () => {
    await assertFails(liveCount("ca-beta", ALPHA));
  });

  test("an org admin of another chain may not count", async () => {
    await assertFails(liveCount("oa-other", ALPHA));
  });

  test("a delegate token may not count its company", async () => {
    const db = env.authenticatedContext("d-x", {
      role: "delegate", delegateId: "d-x", delegateIds: ["d-x"], orgId: ORG, companyId: ALPHA,
    }).firestore();
    await assertFails(getCountFromServer(query(
      collection(db, `organizations/${ORG}/companies/${ALPHA}/delegates`),
      where("status", "in", STATUSES),
    )));
  });
});
