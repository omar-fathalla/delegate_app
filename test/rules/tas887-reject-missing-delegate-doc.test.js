/**
 * TAS-887: rejecting a new_delegate request that has no nested delegate doc.
 * The app now reads the doc first and updates it only when it exists, so the
 * roles that reject (technical support, super admin) must be able to `get` a
 * missing nested delegate doc, and an update on it stays refused (that refusal
 * is what turned a successful rejection into «فشل رفض الطلب»).
 * Emulator only (project demo-tas887). Fake data only.
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertFails, assertSucceeds} = require("./_rules_testing");
const {doc, getDoc, updateDoc, serverTimestamp} = require("firebase/firestore");

const PROJECT_ID = "demo-tas887";
const ORG = "seed-fake-tas887-o1";
const CO = "seed-fake-tas887-c1";
const delPath = (id) => `organizations/${ORG}/companies/${CO}/delegates/${id}`;
const rejectUpdate = {status: "rejected", statusReason: "سبب", updatedAt: serverTimestamp()};

describe("TAS-887 reject without a nested delegate doc", () => {
  let env;
  const as = (uid, role) =>
    env.authenticatedContext(uid, {role, firebase: {sign_in_provider: "password"}}).firestore();
  const ts = () => as("seed-fake-tas887-ts", "technical_support");
  const sa = () => as("seed-fake-tas887-sa", "super_admin");
  const seed = (p, d) => env.withSecurityRulesDisabled((c) => c.firestore().doc(p).set(d));

  before(async () => {
    env = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
    });
    await seed("users/seed-fake-tas887-ts", {role: "technical_support", fullName: "Fake TS"});
    await seed("users/seed-fake-tas887-sa", {role: "super_admin", fullName: "Fake SA"});
    await seed(`organizations/${ORG}`, {name: "Org"});
    await seed(`organizations/${ORG}/companies/${CO}`, {name: "C", organizationUID: ORG});
    await seed(delPath("seed-fake-tas887-stub"), {
      status: "pending", fullName: "Fake Stub", organizationUID: ORG, companyUID: CO,
    });
  });
  after(async () => env.cleanup());

  test("tech support and super admin can read a missing nested delegate doc", async () => {
    await assertSucceeds(getDoc(doc(ts(), delPath("seed-fake-tas887-missing"))));
    await assertSucceeds(getDoc(doc(sa(), delPath("seed-fake-tas887-missing"))));
  });

  test("an update on a missing doc is refused (why the app must read first)", async () => {
    await assertFails(updateDoc(doc(ts(), delPath("seed-fake-tas887-missing")), rejectUpdate));
  });

  test("a pending stub can still be marked rejected", async () => {
    await assertSucceeds(updateDoc(doc(ts(), delPath("seed-fake-tas887-stub")), rejectUpdate));
    let status;
    await env.withSecurityRulesDisabled(async (c) => {
      status = (await c.firestore().doc(delPath("seed-fake-tas887-stub")).get()).data().status;
    });
    if (status !== "rejected") throw new Error(`stub not rejected: ${status}`);
  });
});
