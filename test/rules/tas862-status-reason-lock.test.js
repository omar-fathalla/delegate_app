/**
 * TAS-862: only super admin and technical support may change a delegate's
 * statusReason from the client. The server turns statusReason into holds when
 * a delegate has none (functions/src/holds.ts seedHoldsFromLegacyStatus,
 * inferHoldsFromStatusReason): turning subscription_expired /
 * billing_cycle_reset (any spelling) into 'suspend' leaves only admin_suspend,
 * so lifting it would activate an unpaid delegate. The lock is on dev since
 * TAS-666 (staffDelegateAccountFieldsOk: !ch.hasAny(['status', 'isActive',
 * 'statusReason'])); this file pins it on the nested path and on the
 * collection-group path (delegates/{id}) before the next dev rules deploy to
 * production. Fake data only.
 *
 * npm run test:rules:tas862
 */
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {doc, setDoc, updateDoc, deleteField} = require("firebase/firestore");

const ORG = "seed-fake-tas862-org";
const CO = "seed-fake-tas862-co";
const STAFF = {firebase: {sign_in_provider: "password"}};

const users = {
  oa: {role: "organization-admin", organizationUID: ORG},
  oaUnderscore: {role: "organization_admin", organizationUID: ORG},
  ca: {role: "company-admin", organizationUID: ORG, companyUID: CO},
  hr: {role: "hr", organizationUID: ORG, companyUID: CO},
  sup: {role: "supervisor", organizationUID: ORG, companyUID: CO},
  mk: {role: "marketing", organizationUID: ORG},
  sa: {role: "super-admin"},
  ts: {role: "technical-support"},
};
const LOCKED = ["oa", "oaUnderscore", "ca", "hr", "sup", "mk"];
const GLOBAL = ["sa", "ts"];

const base = {
  fullName: "fake tas862", phoneNumber: "01500086200", organizationUID: ORG, companyUID: CO,
  position: "Promoter", fake: true,
};
const BILLING = {
  sub: "subscription_expired",
  bcr: "billing_cycle_reset",
  subCase: "Subscription-Expired",
  bcrCase: "Billing-Cycle-Reset",
};
const docs = {
  ...Object.fromEntries(Object.entries(BILLING).map(([id, reason]) =>
    [id, {...base, status: "suspended", statusReason: reason}])),
  susp: {...base, status: "suspended", statusReason: "suspend"},
  // An old delegate with no statusReason at all (Grok note 3).
  noReason: {...base, status: "active"},
};

const PATHS = {
  nested: (id) => `organizations/${ORG}/companies/${CO}/delegates/${id}`,
  collectionGroup: (id) => `delegates/${id}`,
};

// The live HR web (75e5dd2 delegate-approval.service.ts:522-526) on a
// rejected activate request.
const liveWebReject = {status: "suspended", statusReason: "suspend", latestRequestId: null, pendingAction: null};

let env;
const as = (uid) => env.authenticatedContext(uid, STAFF).firestore();

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas862",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
});
after(async () => env && env.cleanup());

const seedAll = () => env.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  for (const [uid, u] of Object.entries(users)) {
    await setDoc(doc(db, `users/${uid}`), {...u, fake: true, email: `${uid}@example.com`});
  }
  await setDoc(doc(db, `organizations/${ORG}`), {name: "org", fake: true});
  await setDoc(doc(db, `organizations/${ORG}/companies/${CO}`), {name: "co", organizationUID: ORG, fake: true});
  for (const p of Object.values(PATHS)) {
    for (const [id, d] of Object.entries(docs)) await setDoc(doc(db, p(id)), d);
  }
});

beforeEach(seedAll);

for (const [pathName, path] of Object.entries(PATHS)) {
  describe(`${pathName} path`, () => {
    test("staff below global cannot turn a billing reason into 'suspend' (statusReason alone)", async () => {
      for (const uid of LOCKED) {
        for (const id of Object.keys(BILLING)) {
          await assertDeniedByRule(updateDoc(doc(as(uid), path(id)), {statusReason: "suspend"}));
        }
      }
    });

    test("super admin and technical support still can", async () => {
      for (const uid of GLOBAL) {
        for (const id of Object.keys(BILLING)) {
          await seedAll();
          await assertSucceeds(updateDoc(doc(as(uid), path(id)), {statusReason: "suspend"}));
        }
      }
    });

    test("the live web's reject payload: denied on a billing reason, allowed when nothing changes", async () => {
      for (const uid of LOCKED) {
        await assertDeniedByRule(updateDoc(doc(as(uid), path("sub")), liveWebReject));
        await assertDeniedByRule(updateDoc(doc(as(uid), path("bcrCase")), liveWebReject));
      }
      // Company / chain staff that manage the delegate: same status and reason
      // is no change.
      for (const uid of ["oa", "oaUnderscore", "ca", "hr", "sup"]) {
        await assertSucceeds(updateDoc(doc(as(uid), path("susp")), liveWebReject));
      }
    });

    test("statusReason cannot be deleted, emptied or nulled", async () => {
      for (const uid of LOCKED) {
        for (const value of [deleteField(), "", null]) {
          await assertDeniedByRule(updateDoc(doc(as(uid), path("sub")), {statusReason: value}));
        }
      }
    });

    test("a plain edit that leaves statusReason alone still works, also with no statusReason at all", async () => {
      for (const uid of ["oa", "oaUnderscore", "ca", "hr", "sup"]) {
        await assertSucceeds(updateDoc(doc(as(uid), path("noReason")), {notes: `fake ${uid}`}));
        await assertSucceeds(updateDoc(doc(as(uid), path("sub")), {notes: `fake ${uid}`}));
      }
      // Writing statusReason on a delegate that never had one is a change too.
      await assertDeniedByRule(updateDoc(doc(as("ca"), path("noReason")), {statusReason: null}));
    });
  });
}
