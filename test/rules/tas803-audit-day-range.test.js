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
const {doc, setDoc, getDocs, collection, query, where, Timestamp} = require("firebase/firestore");

const ORG = "seed-fake-tas803-org";
const CO_A = "seed-fake-tas803-co-a";
const CO_B = "seed-fake-tas803-co-b";

const staff = {
  "sup-a": {role: "supervisor", organizationUID: ORG, companyUID: CO_A},
  "hr-a": {role: "hr", organizationUID: ORG, companyUID: CO_A},
  "cadmin-a": {role: "company-admin", organizationUID: ORG, companyUID: CO_A},
  "cadmin-b": {role: "company-admin", organizationUID: ORG, companyUID: CO_B},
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
