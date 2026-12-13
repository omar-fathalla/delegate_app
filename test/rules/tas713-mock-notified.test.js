/**
 * TAS-713: delegate_tracking.mockNotifiedAt (the detection the server sent
 * the fake-GPS alert for) is written by onDelegateTrackingWritten only. The
 * delegate, staff and the chain admin cannot create, change or delete it;
 * raising the flag (the app's write) still works. Fake data only.
 *
 * npm run test:rules:tas713
 */
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {
  initializeTestEnvironment, assertSucceeds, assertDeniedByRule, assertBudgetHeadroom,
} = require("./_rules_testing");
const {doc, setDoc, updateDoc, deleteField, serverTimestamp} = require("firebase/firestore");

const RULES = readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8");
const ORG = "seed-fake-tas713-org";
const CO = "seed-fake-tas713-co";
const DEL = "seed-fake-tas713-del";
const DELEGATE = {
  role: "delegate", delegateId: DEL, delegateIds: [DEL], orgId: ORG, companyId: CO,
  firebase: {sign_in_provider: "custom"},
};
const STAFF = {
  "sa": {role: "super-admin"},
  "hr": {role: "hr", organizationUID: ORG, companyUID: CO},
  "cadmin": {role: "company-admin", organizationUID: ORG, companyUID: CO},
  "oadmin": {role: "admin", organizationUID: ORG},
};
const CHECK_IN = {
  delegateId: DEL, delegateName: "fake", companyId: CO, companyUID: CO,
  organizationId: ORG, organizationUID: ORG, branchId: "b1", branchName: "fake",
  currentStatus: "inside", lastLatitude: 30.0444, lastLongitude: 31.2357, isOnline: true,
};
const PATH = `delegate_tracking/${DEL}`;
const OLD = new Date("2026-12-01T08:00:00Z");

let env;
const fs = (uid) => uid === DEL ?
  env.authenticatedContext(DEL, DELEGATE).firestore() :
  env.authenticatedContext(uid, {firebase: {sign_in_provider: "password"}}).firestore();

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas713-rules",
    firestore: {rules: RULES},
  });
});
after(async () => env && env.cleanup());

async function seed(existing) {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(STAFF)) await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    await setDoc(doc(db, `organizations/${ORG}/companies/${CO}/delegates/${DEL}`), {
      uid: DEL, organizationUID: ORG, companyUID: CO, status: "active", fullName: "fake",
    });
    if (existing) await setDoc(doc(db, PATH), {...CHECK_IN, lastUpdated: OLD, ...existing});
  });
}

describe("create", () => {
  beforeEach(() => seed(null));

  test("delegate cannot create with mockNotifiedAt", async () => {
    await assertDeniedByRule(setDoc(doc(fs(DEL), PATH), {
      ...CHECK_IN, isMockLocationDetected: true, mockDetectedAt: serverTimestamp(), mockNotifiedAt: OLD,
    }));
  });

  test("the app's create with the flag (no mockNotifiedAt) is allowed", async () => {
    await assertSucceeds(setDoc(doc(fs(DEL), PATH), {
      ...CHECK_IN, isMockLocationDetected: true, mockDetectedAt: serverTimestamp(), lastUpdated: serverTimestamp(),
    }));
  });

  for (const uid of ["sa", "hr", "cadmin"]) {
    test(`${uid} cannot create with mockNotifiedAt`, async () => {
      await assertDeniedByRule(setDoc(doc(fs(uid), PATH), {...CHECK_IN, mockNotifiedAt: OLD}, {merge: true}));
    });
  }
});

describe("update (the server already alerted)", () => {
  beforeEach(() => seed({isTrackingEnabled: true, isMockLocationDetected: true, mockDetectedAt: OLD,
    mockNotifiedAt: OLD}));

  test("delegate cannot change or delete mockNotifiedAt", async () => {
    await assertDeniedByRule(updateDoc(doc(fs(DEL), PATH), {mockNotifiedAt: deleteField()}));
    await assertDeniedByRule(updateDoc(doc(fs(DEL), PATH), {mockNotifiedAt: serverTimestamp()}));
    await assertDeniedByRule(updateDoc(doc(fs(DEL), PATH), {
      isMockLocationDetected: true, mockDetectedAt: serverTimestamp(), mockNotifiedAt: new Date("2030-01-01T00:00:00Z"),
    }));
  });

  test("a new detection (the app's write) is still allowed", async () => {
    await assertSucceeds(updateDoc(doc(fs(DEL), PATH), {
      isMockLocationDetected: true, mockDetectedAt: serverTimestamp(), lastUpdated: serverTimestamp(),
    }));
  });

  for (const uid of ["sa", "hr", "cadmin", "oadmin"]) {
    test(`${uid} cannot change or delete mockNotifiedAt`, async () => {
      await assertDeniedByRule(updateDoc(doc(fs(uid), PATH), {mockNotifiedAt: deleteField()}));
      await assertDeniedByRule(updateDoc(doc(fs(uid), PATH), {mockNotifiedAt: serverTimestamp()}));
    });
  }

  test("staff clearing the flag (without mockNotifiedAt) still works", async () => {
    await assertSucceeds(updateDoc(doc(fs("hr"), PATH), {isMockLocationDetected: false, mockDetectedAt: deleteField()}));
  });
});

describe("budget headroom (TAS-105)", () => {
  test("delegate detection write keeps 150 spare expressions", async () => {
    await assertBudgetHeadroom({
      rules: RULES,
      line: "allow create, update: if signedIn() && (trackingServerKeysUntouched() ? (",
      pad: Number(process.env.RULES_BUDGET_PAD_TRACKING || 150),
      projectId: "demo-tas713-headroom",
      seed: async (db) => {
        await db.doc(PATH).set({...CHECK_IN, isMockLocationDetected: true, mockDetectedAt: OLD, mockNotifiedAt: OLD});
      },
      request: (e) => e.authenticatedContext(DEL, DELEGATE).firestore().doc(PATH).update({
        isMockLocationDetected: true, mockDetectedAt: serverTimestamp(), lastLatitude: 30.05,
        lastUpdated: serverTimestamp(),
      }),
    });
  });
});
