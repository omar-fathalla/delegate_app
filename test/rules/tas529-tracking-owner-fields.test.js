/**
 * TAS-529: on delegate_tracking/{id} the delegate (doc owner) cannot turn the
 * supervisor's switch (isTrackingEnabled), cannot lower or delete the fake-GPS
 * flag, and mockDetectedAt / lastUpdated must be the server time. Staff
 * (super admin, HR, company admin) keep toggling and can clear the flag; an
 * organization admin only reads. Fake data only.
 *
 * npm run test:rules:tas529
 */
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {
  initializeTestEnvironment, assertSucceeds, assertDeniedByRule, assertBudgetHeadroom,
} = require("./_rules_testing");
const {doc, setDoc, updateDoc, deleteField, serverTimestamp, writeBatch} = require("firebase/firestore");

const RULES = readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8");
const ORG = "seed-fake-tas529-org";
const CO = "seed-fake-tas529-co";
const DEL = "seed-fake-tas529-del";
const DEL2 = "seed-fake-tas529-del2";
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
// What the app writes on check-in (attendance_remote_data_source.dart:1608).
const CHECK_IN = {
  delegateId: DEL, delegateName: "fake", companyId: CO, companyUID: CO,
  organizationId: ORG, organizationUID: ORG, branchId: "b1", branchName: "fake",
  branchLat: 30.0444, branchLng: 31.2357, geofenceRadius: 100,
  currentStatus: "inside", currentDistanceMeters: 3, lastLatitude: 30.0444, lastLongitude: 31.2357,
  isOnline: true, checkInTime: new Date("2026-12-06T07:00:00Z"),
};
const PATH = `delegate_tracking/${DEL}`;
const OLD = new Date("2026-12-01T08:00:00Z");

let env;
const fs = (uid) => uid === DEL ?
  env.authenticatedContext(DEL, DELEGATE).firestore() :
  env.authenticatedContext(uid, {firebase: {sign_in_provider: "password"}}).firestore();

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas529",
    firestore: {rules: RULES},
  });
});
after(async () => env && env.cleanup());

async function seed(existing) {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(STAFF)) await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    for (const id of [DEL, DEL2]) {
      await setDoc(doc(db, `organizations/${ORG}/companies/${CO}/delegates/${id}`), {
        uid: id, organizationUID: ORG, companyUID: CO, status: "active", fullName: "fake",
      });
    }
    if (existing) {
      await setDoc(doc(db, PATH), {...CHECK_IN, lastUpdated: OLD, ...existing});
      await setDoc(doc(db, `delegate_tracking/${DEL2}`), {...CHECK_IN, delegateId: DEL2, lastUpdated: OLD});
    }
  });
}

describe("delegate create (no doc yet)", () => {
  beforeEach(() => seed(null));

  test("check-in merge without the protected fields is allowed", async () => {
    await assertSucceeds(setDoc(doc(fs(DEL), PATH), {...CHECK_IN, lastUpdated: serverTimestamp()}, {merge: true}));
  });

  test("create with isTrackingEnabled: true or isMockLocationDetected: true is allowed", async () => {
    await assertSucceeds(setDoc(doc(fs(DEL), PATH), {
      ...CHECK_IN, isTrackingEnabled: true, isMockLocationDetected: true, mockDetectedAt: serverTimestamp(),
    }));
  });

  test("create with isTrackingEnabled: false is denied", async () => {
    await assertDeniedByRule(setDoc(doc(fs(DEL), PATH), {...CHECK_IN, isTrackingEnabled: false}, {merge: true}));
  });

  test("create with isMockLocationDetected: false is denied", async () => {
    await assertDeniedByRule(setDoc(doc(fs(DEL), PATH), {...CHECK_IN, isMockLocationDetected: false}));
  });

  test("create with a phone-made lastUpdated or mockDetectedAt is denied", async () => {
    await assertDeniedByRule(setDoc(doc(fs(DEL), PATH), {...CHECK_IN, lastUpdated: new Date("2030-01-01T00:00:00Z")}));
    await assertDeniedByRule(setDoc(doc(fs(DEL), PATH), {
      ...CHECK_IN, isMockLocationDetected: true, mockDetectedAt: OLD,
    }));
  });
});

describe("delegate update (existing doc, tracking on, no flag)", () => {
  beforeEach(() => seed({isTrackingEnabled: true}));

  test("position update with server lastUpdated is allowed", async () => {
    await assertSucceeds(updateDoc(doc(fs(DEL), PATH), {
      currentStatus: "outside", currentDistanceMeters: 400, lastLatitude: 30.05, lastLongitude: 31.24,
      batteryLevel: 50, lastUpdated: serverTimestamp(),
    }));
  });

  test("check-in merge (current app) is allowed", async () => {
    await assertSucceeds(setDoc(doc(fs(DEL), PATH), {
      ...CHECK_IN, lastUpdated: serverTimestamp(), checkInTime: new Date("2026-12-07T07:00:00Z"),
      checkOutTime: deleteField(),
    }, {merge: true}));
  });

  test("check-out (current app) is allowed", async () => {
    await assertSucceeds(updateDoc(doc(fs(DEL), PATH), {
      currentStatus: "checked_out", isOnline: false, checkOutTime: serverTimestamp(), lastUpdated: serverTimestamp(),
    }));
  });

  test("markDelegateOffline shape (no lastUpdated) is allowed", async () => {
    await assertSucceeds(updateDoc(doc(fs(DEL), PATH), {
      isOnline: false, currentStatus: "offline", lastOfflineAt: serverTimestamp(),
    }));
  });

  test("first fake-GPS mark (true + server time) is allowed", async () => {
    await assertSucceeds(updateDoc(doc(fs(DEL), PATH), {
      isMockLocationDetected: true, mockDetectedAt: serverTimestamp(),
    }));
  });

  test("old check-out with isTrackingEnabled: false is denied", async () => {
    await assertDeniedByRule(updateDoc(doc(fs(DEL), PATH), {
      currentStatus: "checked_out", isTrackingEnabled: false, checkOutTime: serverTimestamp(),
    }));
  });

  test("delegate cannot turn tracking off or delete the switch", async () => {
    await assertDeniedByRule(updateDoc(doc(fs(DEL), PATH), {isTrackingEnabled: false}));
    await assertDeniedByRule(updateDoc(doc(fs(DEL), PATH), {isTrackingEnabled: deleteField()}));
  });

  test("phone-made lastUpdated is denied", async () => {
    await assertDeniedByRule(updateDoc(doc(fs(DEL), PATH), {
      lastLatitude: 30.05, lastUpdated: new Date("2030-01-01T00:00:00Z"),
    }));
  });

  test("mockDetectedAt without the flag is denied", async () => {
    await assertDeniedByRule(updateDoc(doc(fs(DEL), PATH), {mockDetectedAt: serverTimestamp()}));
  });

  test("delegate cannot write another delegate's doc", async () => {
    await assertDeniedByRule(updateDoc(doc(fs(DEL), `delegate_tracking/${DEL2}`), {lastUpdated: serverTimestamp()}));
  });
});

describe("delegate update (supervisor paused tracking, flag raised)", () => {
  beforeEach(() => seed({isTrackingEnabled: false, isMockLocationDetected: true, mockDetectedAt: OLD}));

  test("delegate cannot turn the paused tracking back on", async () => {
    await assertDeniedByRule(updateDoc(doc(fs(DEL), PATH), {isTrackingEnabled: true}));
    await assertDeniedByRule(setDoc(doc(fs(DEL), PATH), {...CHECK_IN, isTrackingEnabled: true}, {merge: true}));
  });

  test("delegate cannot lower or delete the flag or its time", async () => {
    await assertDeniedByRule(updateDoc(doc(fs(DEL), PATH), {isMockLocationDetected: false}));
    await assertDeniedByRule(updateDoc(doc(fs(DEL), PATH), {isMockLocationDetected: deleteField()}));
    await assertDeniedByRule(updateDoc(doc(fs(DEL), PATH), {mockDetectedAt: deleteField()}));
    await assertDeniedByRule(updateDoc(doc(fs(DEL), PATH), {mockDetectedAt: new Date("2030-01-01T00:00:00Z")}));
  });

  test("new-shift re-notify (mockDetectedAt = server time) is allowed", async () => {
    await assertSucceeds(updateDoc(doc(fs(DEL), PATH), {
      isMockLocationDetected: true, mockDetectedAt: serverTimestamp(),
    }));
  });

  test("normal position update keeps working while paused", async () => {
    await assertSucceeds(updateDoc(doc(fs(DEL), PATH), {isOnline: true, lastUpdated: serverTimestamp()}));
  });
});

describe("staff", () => {
  beforeEach(() => seed({isTrackingEnabled: true, isMockLocationDetected: true, mockDetectedAt: OLD}));

  for (const uid of ["sa", "hr", "cadmin"]) {
    test(`${uid}: toggle, bulk toggle and clearing the flag are allowed`, async () => {
      const db = fs(uid);
      await assertSucceeds(setDoc(doc(db, PATH), {
        isTrackingEnabled: false, trackingUpdatedBy: uid, trackingUpdatedAt: serverTimestamp(),
      }, {merge: true}));
      const b = writeBatch(db);
      for (const id of [DEL, DEL2]) {
        b.set(doc(db, `delegate_tracking/${id}`), {isTrackingEnabled: true, trackingUpdatedBy: uid}, {merge: true});
      }
      await assertSucceeds(b.commit());
      await assertSucceeds(updateDoc(doc(db, PATH), {
        isMockLocationDetected: false, mockClearedBy: uid, mockClearedAt: serverTimestamp(),
      }));
    });
  }

  test("organization admin reads but cannot toggle or clear", async () => {
    await assertDeniedByRule(setDoc(doc(fs("oadmin"), PATH), {isTrackingEnabled: false}, {merge: true}));
    await assertDeniedByRule(updateDoc(doc(fs("oadmin"), PATH), {isMockLocationDetected: false}));
  });
});

describe("budget headroom (TAS-105)", () => {
  const line = "allow create, update: if signedIn() && (trackingServerKeysUntouched() ? (";
  const pad = Number(process.env.RULES_BUDGET_PAD_TRACKING || 150);

  test("delegate check-in merge keeps 150 spare expressions", async () => {
    await assertBudgetHeadroom({
      rules: RULES, line, pad, projectId: "demo-tas529-headroom-1",
      seed: async (db) => {
        await db.doc(PATH).set({...CHECK_IN, isTrackingEnabled: true, isMockLocationDetected: true, mockDetectedAt: OLD});
      },
      request: (e) => e.authenticatedContext(DEL, DELEGATE).firestore().doc(PATH).set({
        ...CHECK_IN, currentStatus: "outside", isMockLocationDetected: true,
      }, {merge: true}),
    });
  });

  test("delegate first-time create keeps 150 spare expressions", async () => {
    await assertBudgetHeadroom({
      rules: RULES, line, pad, projectId: "demo-tas529-headroom-2",
      seed: async () => {},
      request: (e) => e.authenticatedContext(DEL, DELEGATE).firestore().doc(PATH).set({
        ...CHECK_IN, isTrackingEnabled: true, isMockLocationDetected: true,
      }),
    });
  });
});
