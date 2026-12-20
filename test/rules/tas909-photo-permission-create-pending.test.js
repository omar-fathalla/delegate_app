/**
 * TAS-909: a photo permission is always created pending and unreviewed, and
 * names the company and chain of its path. Before, anyone allowed to create
 * (supervisor / HR delegate token, staff in scope) could write it already
 * approved and skip the review. The app (v1.15.1 and later) writes
 * status 'pending' and approvedBy null, so that shape keeps working.
 * Fake data only.
 *
 * npm run test:rules:tas909
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {doc, setDoc, updateDoc, Timestamp} = require("firebase/firestore");

const ORG = "seed-fake-tas909-org";
const ORG_B = "seed-fake-tas909-org-b";
const CO = "seed-fake-tas909-co";
const CO_B = "seed-fake-tas909-co-b";
const staff = {
  "sa": {role: "super-admin"},
  "tech": {role: "technical_support"},
  "hr-a": {role: "hr", organizationUID: ORG, companyUID: CO},
  "admin-a": {role: "company-admin", organizationUID: ORG, companyUID: CO},
  "mkt": {role: "marketing", organizationUID: ORG},
  "promo": {role: "marketing_promotion", organizationUID: ORG},
};
let env;
let n = 0;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas909",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(staff)) await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    await setDoc(doc(db, `organizations/${ORG}`), {name: "Fake", fake: true});
    await setDoc(doc(db, `organizations/${ORG}/companies/${CO}`), {name: "Fake A", fake: true});
    await setDoc(doc(db, `organizations/${ORG}/companies/${CO}/photo_permissions/existing`), {
      organizationUID: ORG, companyUID: CO, status: "pending", approvedBy: null, isSupervisorEnabled: true,
      requestedBy: "d1", fake: true,
    });
  });
});

after(async () => env && env.cleanup());

const as = (uid) => env.authenticatedContext(uid).firestore();
const supervisor = (uid = "d1") => env.authenticatedContext(uid, {
  role: "delegate", orgId: ORG, companyId: CO, delegateId: uid,
}).firestore();
const permRef = (db, org = ORG, co = CO) =>
  doc(db, `organizations/${org}/companies/${co}/photo_permissions/p-${n++}`);

// The exact shape PhotoPermissionModel.toFirestore writes (v1.15.1).
const appShape = (extra = {}) => ({
  organizationUID: ORG,
  companyUID: CO,
  companyName: "Fake A",
  companyCode: null,
  branchIds: ["b1"],
  branchNames: ["Fake Branch"],
  startDate: Timestamp.now(),
  endDate: Timestamp.now(),
  status: "pending",
  requestedBy: "d1",
  approvedBy: null,
  createdAt: Timestamp.now(),
  updatedAt: Timestamp.now(),
  isSupervisorEnabled: true,
  ...extra,
});

// TAS-910: requestedBy is the creator's own id.
const creators = [
  ["supervisor (delegate token)", () => supervisor(), "d1"],
  ["HR (staff)", () => as("hr-a"), "hr-a"],
  ["company admin (staff)", () => as("admin-a"), "admin-a"],
  ["super admin", () => as("sa"), "sa"],
  ["technical support", () => as("tech"), "tech"],
];

describe("TAS-909 photo permission create is pending only", () => {
  for (const [name, db, rb] of creators) {
    const shape = (extra = {}) => appShape({requestedBy: rb, ...extra});
    // TAS-918: no direct create at all; requests come from the callable.
    test(`${name}: even the app shape (pending, approvedBy null) is refused (TAS-918)`, async () => {
      await assertDeniedByRule(setDoc(permRef(db()), shape()));
      await assertDeniedByRule(setDoc(permRef(db()), shape({department: "Fake Dept"})));
    });

    test(`${name}: created approved or rejected is refused`, async () => {
      await assertDeniedByRule(setDoc(permRef(db()), shape({status: "approved"})));
      await assertDeniedByRule(setDoc(permRef(db()), shape({status: "rejected"})));
      await assertDeniedByRule(setDoc(permRef(db()), shape({status: null})));
    });

    test(`${name}: review fields on create are refused`, async () => {
      await assertDeniedByRule(setDoc(permRef(db()), shape({approvedBy: "sa"})));
      for (const key of ["approvedAt", "approvedByName", "rejectedBy", "rejectedAt",
        "reviewedBy", "reviewedAt", "rejectionReason"]) {
        await assertDeniedByRule(setDoc(permRef(db()), shape({[key]: "x"})));
      }
    });

    test(`${name}: company or chain other than the path is refused`, async () => {
      await assertDeniedByRule(setDoc(permRef(db()), shape({companyUID: CO_B})));
      await assertDeniedByRule(setDoc(permRef(db()), shape({organizationUID: ORG_B})));
      const noScope = shape();
      delete noScope.companyUID;
      await assertDeniedByRule(setDoc(permRef(db()), noScope));
    });
  }

  test("the review update by the super admin still works", async () => {
    await assertSucceeds(updateDoc(doc(as("sa"), `organizations/${ORG}/companies/${CO}/photo_permissions/existing`), {
      status: "approved", approvedBy: "sa", approvedAt: Timestamp.now(), updatedAt: Timestamp.now(),
    }));
  });
});
