/**
 * TAS-827: an app version from before LATE_ARRIVAL reads that category as
 * "other" and saves it back as OTHER. The rules refuse LATE_ARRIVAL -> OTHER
 * on penalties and penalty_rules; any other edit of such a doc, and edits of
 * docs without a category, still pass. Fake data only.
 *
 * npm run test:rules:tas827-late-arrival
 */
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {doc, setDoc, updateDoc, serverTimestamp} = require("firebase/firestore");

let env;
const base = {
  targetDelegateId: "d1", companyId: "c1", companyUID: "c1",
  organizationId: "o1", organizationUID: "o1", title: "تأخير عن الحضور", fineAmount: 100, status: "ISSUED",
};
const penalties = {
  pLate: {...base, category: "LATE_ARRIVAL"},
  pBreach: {...base, category: "PROTOCOL_BREACH"},
  pNoCategory: {...base},
};
const rules = {
  rLate: {title: "تأخير عن الحضور", defaultFine: 50, category: "LATE_ARRIVAL"},
  rNoCategory: {title: "قديم", defaultFine: 50},
};
const users = {
  sa: {role: "super-admin"},
  hr: {role: "hr", companyUID: "c1", organizationUID: "o1"},
  ca: {role: "company-admin", companyUID: "c1", organizationUID: "o1"},
};

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas827-rules",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
});
after(async () => env && env.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [id, d] of Object.entries(users)) await setDoc(doc(db, `users/${id}`), d);
    for (const [id, d] of Object.entries(penalties)) await setDoc(doc(db, `penalties/${id}`), d);
    for (const [id, d] of Object.entries(rules)) await setDoc(doc(db, `penalty_rules/${id}`), d);
  });
});

const as = (uid, extra = {}) =>
  env.authenticatedContext(uid, {firebase: {sign_in_provider: "password"}, ...extra}).firestore();
const now = () => ({updatedAt: serverTimestamp()});

describe("TAS-827: penalties keep LATE_ARRIVAL", () => {
  test("LATE_ARRIVAL -> OTHER is refused for every staff role", async () => {
    for (const uid of ["sa", "hr", "ca"]) {
      await assertDeniedByRule(updateDoc(doc(as(uid), "penalties/pLate"), {category: "OTHER", ...now()}));
    }
  });

  test("other edits of a LATE_ARRIVAL penalty pass (category kept or changed to a known type)", async () => {
    await assertSucceeds(updateDoc(doc(as("hr"), "penalties/pLate"), {fineAmount: 80, ...now()}));
    await assertSucceeds(updateDoc(doc(as("ca"), "penalties/pLate"),
      {category: "LATE_ARRIVAL", title: "تأخير 30 دقيقة", ...now()}));
    await assertSucceeds(updateDoc(doc(as("sa"), "penalties/pLate"), {category: "PROTOCOL_BREACH", ...now()}));
  });

  test("other categories and docs without category are not affected", async () => {
    await assertSucceeds(updateDoc(doc(as("hr"), "penalties/pBreach"), {category: "OTHER", ...now()}));
    await assertSucceeds(updateDoc(doc(as("hr"), "penalties/pNoCategory"), {fineAmount: 90, ...now()}));
    await assertSucceeds(updateDoc(doc(as("hr"), "penalties/pNoCategory"), {category: "OTHER", ...now()}));
  });
});

describe("TAS-827: penalty_rules keep LATE_ARRIVAL", () => {
  test("super-admin cannot save a LATE_ARRIVAL rule as OTHER", async () => {
    await assertDeniedByRule(updateDoc(doc(as("sa", {role: "super-admin"}), "penalty_rules/rLate"),
      {category: "OTHER", ...now()}));
  });

  test("super-admin still edits the rule, creates and deletes", async () => {
    const db = as("sa", {role: "super-admin"});
    await assertSucceeds(updateDoc(doc(db, "penalty_rules/rLate"), {defaultFine: 60, ...now()}));
    await assertSucceeds(updateDoc(doc(db, "penalty_rules/rNoCategory"), {category: "OTHER", ...now()}));
    await assertSucceeds(setDoc(doc(db, "penalty_rules/rNew"), {...rules.rLate}));
  });
});
