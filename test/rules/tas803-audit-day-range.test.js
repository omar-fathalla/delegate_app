/**
 * TAS-803: the HR attendance tab reads one day of security_audit_logs
 * (companyUID == X && start <= timestamp < next day). The rules allow that
 * query for the company's supervisor / HR / company admin and still deny it
 * for another company. Fake data only.
 *
 * npm run test:rules:tas803
 */
const {describe, test, before, after} = require("node:test");
const assert = require("node:assert");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {doc, setDoc, getDocs, getCountFromServer, collection, query, where, Timestamp} = require("firebase/firestore");

const ORG = "seed-fake-tas803-org";
const CO_A = "seed-fake-tas803-co-a";
const CO_B = "seed-fake-tas803-co-b";

const staff = {
  "sup-a": {role: "supervisor", organizationUID: ORG, companyUID: CO_A},
  "hr-a": {role: "hr", organizationUID: ORG, companyUID: CO_A},
  "cadmin-a": {role: "company-admin", organizationUID: ORG, companyUID: CO_A},
  "cadmin-b": {role: "company-admin", organizationUID: ORG, companyUID: CO_B},
  "super": {role: "super-admin"},
  "tech": {role: "technical-support"},
};

const start = new Date(2026, 11, 9);
const next = new Date(2026, 11, 10);

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas803",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(staff)) await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    const logs = [
      ["a-old", CO_A, new Date(2026, 11, 2, 10)],
      ["a-day", CO_A, new Date(2026, 11, 9, 10)],
      ["a-late", CO_A, new Date(2026, 11, 9, 23, 59, 59, 500)],
      ["a-next", CO_A, new Date(2026, 11, 10)],
      ["b-day", CO_B, new Date(2026, 11, 9, 11)],
    ];
    for (const [id, co, at] of logs) {
      await setDoc(doc(db, `security_audit_logs/${id}`), {
        companyUID: co, organizationUID: ORG, delegateUid: `del-${id}`,
        type: "fake_gps", status: "pending_review", timestamp: Timestamp.fromDate(at), fake: true,
      });
    }
  });
});

after(async () => env && env.cleanup());

const as = (uid) => env.authenticatedContext(uid).firestore();
const dayQuery = (db, co) => getDocs(query(
  collection(db, "security_audit_logs"),
  where("companyUID", "==", co),
  where("timestamp", ">=", Timestamp.fromDate(start)),
  where("timestamp", "<", Timestamp.fromDate(next)),
));

describe("security_audit_logs day query (TAS-803)", () => {
  for (const uid of ["sup-a", "hr-a", "cadmin-a"]) {
    test(`${uid} (${staff[uid].role}) reads its company's day only`, async () => {
      const snap = await assertSucceeds(dayQuery(as(uid), CO_A));
      assert.deepStrictEqual(snap.docs.map((d) => d.id).sort(), ["a-day", "a-late"]);
    });
  }
  test("another company's staff is denied", async () => {
    await assertFails(dayQuery(as("cadmin-b"), CO_A));
  });
});

// TAS-1144: the reads of the fraud log screen (fraud_log_queries.dart).
describe("fraud log screen queries (TAS-1144)", () => {
  const logs = (db) => collection(db, "security_audit_logs");
  const staffTypes = ["geofence_tracking_toggle", "geofence_tracking_bulk_toggle", "mock_location_review"];

  for (const uid of ["super", "tech"]) {
    test(`${uid} reads one day of every company, and the total`, async () => {
      const db = as(uid);
      const snap = await assertSucceeds(getDocs(query(
        logs(db),
        where("timestamp", ">=", Timestamp.fromDate(start)),
        where("timestamp", "<", Timestamp.fromDate(next)),
      )));
      assert.deepStrictEqual(snap.docs.map((d) => d.id).sort(), ["a-day", "a-late", "b-day"]);
      assert.strictEqual((await assertSucceeds(getCountFromServer(logs(db)))).data().count, 5);
    });
  }

  test("company staff: total, staff actions and one delegate's history", async () => {
    const mine = query(logs(as("sup-a")), where("companyUID", "==", CO_A));
    assert.strictEqual((await assertSucceeds(getCountFromServer(mine))).data().count, 4);
    await assertSucceeds(getCountFromServer(query(mine, where("type", "in", staffTypes))));
    const history = await assertSucceeds(getDocs(query(mine, where("delegateUid", "==", "del-a-old"))));
    assert.deepStrictEqual(history.docs.map((d) => d.id), ["a-old"]);
    await assertSucceeds(getDocs(query(mine, where("delegatePhone", "==", "01000000009"))));
  });

  test("company staff: every company, or another one, is denied", async () => {
    const db = as("sup-a");
    await assertFails(getCountFromServer(logs(db)));
    await assertFails(getDocs(query(logs(db), where("delegateUid", "==", "del-b-day"))));
    await assertFails(getDocs(query(
      logs(db), where("companyUID", "==", CO_B), where("delegateUid", "==", "del-b-day"),
    )));
  });
});
