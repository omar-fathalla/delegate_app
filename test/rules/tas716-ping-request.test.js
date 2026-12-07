/**
 * TAS-716: the supervisor's «request location» button writes only
 * pingRequestedAt (server time) + pingRequestedBy on delegate_tracking/{uid}.
 * HR and company admins keep their company; an organization (chain) admin
 * may write those two fields only, on a delegate of its organization.
 * Fake data only.
 *
 * npm run test:rules:tas716-ping
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const assert = require("node:assert");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {doc, setDoc, updateDoc, serverTimestamp, Timestamp} = require("firebase/firestore");

const ORG_A = "seed-fake-tas716-org-a";
const ORG_B = "seed-fake-tas716-org-b";
const CO_A1 = "seed-fake-tas716-co-a1";
const CO_A2 = "seed-fake-tas716-co-a2";
const CO_B1 = "seed-fake-tas716-co-b1";

const staff = {
  "orgadmin-a": {role: "organization-admin", organizationUID: ORG_A},
  "orgadmin-b": {role: "organization-admin", organizationUID: ORG_B},
  "mkt-a": {role: "marketing", organizationUID: ORG_A},
  "hr-a1": {role: "hr", organizationUID: ORG_A, companyUID: CO_A1},
  "cadmin-a1": {role: "company-admin", organizationUID: ORG_A, companyUID: CO_A1},
};

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas716-ping",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(staff)) {
      await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    }
    for (const [org, co] of [[ORG_A, CO_A1], [ORG_A, CO_A2], [ORG_B, CO_B1]]) {
      await setDoc(doc(db, `delegate_tracking/del-${co}`), {
        companyUID: co, organizationUID: org, delegateUid: `del-${co}`,
        currentStatus: "inside", isOnline: false, lastLatitude: 30, lastLongitude: 31,
        lastUpdated: Timestamp.fromDate(new Date("2026-12-07T08:00:00Z")), fake: true,
      });
    }
  });
});

after(async () => env && env.cleanup());

const fs = (uid) => env.authenticatedContext(uid).firestore();
const ping = (uid, co, extra = {}) => updateDoc(doc(fs(uid), `delegate_tracking/del-${co}`), {
  pingRequestedAt: serverTimestamp(), pingRequestedBy: uid, ...extra,
});

describe("company staff (existing rule)", () => {
  for (const uid of ["hr-a1", "cadmin-a1"]) {
    test(`${uid} asks a delegate of its company`, async () => {
      await assertSucceeds(ping(uid, CO_A1));
    });
    test(`${uid} cannot ask a delegate of another company`, async () => {
      await assertFails(ping(uid, CO_A2));
    });
  }
});

describe("organization (chain) admin: the request only", () => {
  test("asks a delegate in any company of its organization", async () => {
    await assertSucceeds(ping("orgadmin-a", CO_A1));
    await assertSucceeds(ping("orgadmin-a", CO_A2));
  });

  test("cannot ask a delegate of another organization", async () => {
    await assertFails(ping("orgadmin-a", CO_B1));
  });

  test("cannot write a point with the request", async () => {
    await assertFails(ping("orgadmin-a", CO_A1, {isOnline: true}));
    await assertFails(ping("orgadmin-a", CO_A1, {lastUpdated: serverTimestamp()}));
    await assertFails(ping("orgadmin-a", CO_A1, {currentStatus: "outside"}));
    await assertFails(ping("orgadmin-a", CO_A1, {lastLatitude: 29}));
  });

  test("the time must be the server's and the requester itself", async () => {
    await assertFails(ping("orgadmin-a", CO_A1, {
      pingRequestedAt: Timestamp.fromDate(new Date("2030-01-01T00:00:00Z")),
    }));
    await assertFails(ping("orgadmin-a", CO_A1, {pingRequestedBy: "hr-a1"}));
  });

  test("org-level marketing gets no write", async () => {
    await assertFails(ping("mkt-a", CO_A1));
  });
});

// Review 2, note 1: a delegate without a tracking doc. The rules see
// resource == null and refuse before the server's not-found, so the app
// gets permission-denied (PingRequestResult.notAllowed).
describe("a delegate without a tracking doc", () => {
  for (const uid of ["hr-a1", "cadmin-a1", "orgadmin-a"]) {
    test(`${uid} gets permission-denied, not not-found`, async () => {
      const err = await assertFails(ping(uid, "seed-fake-tas716-none"));
      assert.strictEqual(err.code, "permission-denied");
    });
  }
});
