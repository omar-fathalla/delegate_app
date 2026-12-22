/**
 * TAS-910: a direct photo-permission create must name its creator in
 * requestedBy. The value becomes the review notification's delegateUid, and
 * onNotificationCreated broadcasts 'all' (every app user), 'supervisor_<co>'
 * and 'phone_<n>'. Before, any creator in scope could write any value.
 * Staff: requestedBy == auth uid. Delegate token: one of its own ids
 * (delegateId claim, delegateIds, or the TAS-719 membership doc).
 * Fake data only.
 *
 * npm run test:rules:tas910
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {doc, setDoc, Timestamp} = require("firebase/firestore");

const ORG = "seed-fake-tas910-org";
const CO = "seed-fake-tas910-co";
const staff = {
  "sa": {role: "super-admin"},
  "hr-a": {role: "hr", organizationUID: ORG, companyUID: CO},
  "admin-a": {role: "company-admin", organizationUID: ORG, companyUID: CO},
  "promo": {role: "marketing_promotion", organizationUID: ORG},
};
let env;
let n = 0;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas910",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(staff)) await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    await setDoc(doc(db, `organizations/${ORG}`), {name: "Fake", fake: true});
    await setDoc(doc(db, `organizations/${ORG}/companies/${CO}`), {name: "Fake A", fake: true});
    // TAS-719: a delegate whose claims were trimmed (no orgId/companyId/
    // delegateIds keys) is in scope through its membership doc.
    await setDoc(doc(db, "delegate_memberships/d-trim"), {
      delegateIds: ["d-trim", "d-trim-2"], orgIds: [ORG], companyIds: [CO], fake: true,
    });
  });
});

after(async () => env && env.cleanup());

const as = (uid) => env.authenticatedContext(uid).firestore();
const supervisor = (uid = "d1", extra = {}) => env.authenticatedContext(uid, {
  role: "delegate", orgId: ORG, companyId: CO, delegateId: uid, ...extra,
}).firestore();
// Auth uid differs from the profile id (multi-chain supervisor).
const multi = () => env.authenticatedContext("auth-m", {
  role: "delegate", orgId: ORG, companyId: CO, delegateId: "d-m1", delegateIds: ["d-m1", "d-m2"],
}).firestore();
const trimmed = () => env.authenticatedContext("auth-t", {role: "delegate", delegateId: "d-trim"}).firestore();
const permRef = (db) => doc(db, `organizations/${ORG}/companies/${CO}/photo_permissions/p-${n++}`);

const shape = (requestedBy) => {
  const d = {
    organizationUID: ORG,
    companyUID: CO,
    companyName: "Fake A",
    companyCode: null,
    branchIds: ["b1"],
    branchNames: ["Fake Branch"],
    startDate: Timestamp.now(),
    endDate: Timestamp.now(),
    status: "pending",
    approvedBy: null,
    createdAt: Timestamp.now(),
    updatedAt: Timestamp.now(),
    isSupervisorEnabled: true,
  };
  if (requestedBy !== undefined) d.requestedBy = requestedBy;
  return d;
};

const forged = ["all", `supervisor_${CO}`, "phone_01000000000", "someone-else", "", undefined];

describe("TAS-910 photo permission requestedBy is the creator", () => {
  const cases = [
    ["HR (staff)", () => as("hr-a"), "hr-a"],
    ["company admin (staff)", () => as("admin-a"), "admin-a"],
    ["marketing promotion (staff)", () => as("promo"), "promo"],
    ["super admin", () => as("sa"), "sa"],
    ["supervisor (delegate token)", () => supervisor(), "d1"],
    ["trimmed-claims delegate (membership doc)", () => trimmed(), "d-trim"],
  ];
  for (const [name, db, own] of cases) {
    test(`${name}: own id works`, async () => {
      await assertSucceeds(setDoc(permRef(db()), shape(own)));
    });
    test(`${name}: a forged or missing requestedBy is refused`, async () => {
      for (const v of forged) await assertDeniedByRule(setDoc(permRef(db()), shape(v)));
      await assertDeniedByRule(setDoc(permRef(db()), shape("hr-a" === own ? "admin-a" : "hr-a")));
    });
  }

  test("multi-chain delegate: any of its own profile ids works, others (and its bare Auth uid) not", async () => {
    await assertSucceeds(setDoc(permRef(multi()), shape("d-m1")));
    await assertSucceeds(setDoc(permRef(multi()), shape("d-m2")));
    // TAS-541 phase 2: the Auth uid by itself (dlg_<hash> on new builds) no
    // longer names the delegate. The app writes the profile id
    // (hr_photos_tab.dart: requestedBy = hrDelegate.uid), never the Auth uid.
    await assertDeniedByRule(setDoc(permRef(multi()), shape("auth-m")));
    await assertDeniedByRule(setDoc(permRef(multi()), shape("d1")));
    await assertDeniedByRule(setDoc(permRef(multi()), shape("all")));
  });

  test("trimmed-claims delegate: its second id from the membership doc works", async () => {
    await assertSucceeds(setDoc(permRef(trimmed()), shape("d-trim-2")));
    await assertDeniedByRule(setDoc(permRef(trimmed()), shape("d1")));
  });

  test("staff cannot name a delegate as requester", async () => {
    await assertDeniedByRule(setDoc(permRef(as("hr-a")), shape("d1")));
  });
});
