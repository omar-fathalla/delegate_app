/**
 * TAS-484 (user decision 2026-11-29): a marketing account bound to a company
 * (companyUID set) reads, edits and deletes its own company's delegates only.
 * Chain marketing (no companyUID) and the chain admin keep the whole chain.
 * Same for marketing_promotion. Every deny comes from a rule, not from the
 * 1000-expression budget. Fake data only.
 *
 * npm run test:rules:tas484
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {collection, collectionGroup, deleteDoc, doc, getDoc, getDocs, query, setDoc, updateDoc, where} =
  require("firebase/firestore");

const ORG = "seed-fake-tas484-org";
const CO_A = "seed-fake-tas484-co-a";
const CO_B = "seed-fake-tas484-co-b";
const STAFF = {firebase: {sign_in_provider: "password"}};

const users = {
  mkA: {role: "marketing", organizationUID: ORG, companyUID: CO_A},
  prA: {role: "marketing_promotion", organizationUID: ORG, companyUID: CO_A},
  mkOrg: {role: "marketing", organizationUID: ORG},
  prOrg: {role: "marketing_promotion", organizationUID: ORG},
  oa: {role: "organization-admin", organizationUID: ORG},
  hrA: {role: "hr", organizationUID: ORG, companyUID: CO_A},
  // Grok review 2: companyUID stored as null is chain marketing.
  mkNull: {role: "marketing", organizationUID: ORG, companyUID: null},
  // Grok review 2: a companyId claim with an empty users.companyUID is
  // chain marketing too (one source: users.companyUID, like the app).
  mkClaim: {role: "marketing", organizationUID: ORG, companyUID: ""},
};

let env;
const as = (uid) => env.authenticatedContext(uid,
  uid === "mkClaim" ? {...STAFF, companyId: CO_A, orgId: ORG} : STAFF).firestore();
const nested = (co, id) => `organizations/${ORG}/companies/${co}/delegates/${id}`;
const stats = (co) => `organizations/${ORG}/companies/${co}/stats/summary`;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas484",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(users)) {
      await setDoc(doc(db, `users/${uid}`), {...u, fake: true, email: `${uid}@example.com`});
    }
    for (const [co, tag] of [[CO_A, "a"], [CO_B, "b"]]) {
      await setDoc(doc(db, `organizations/${ORG}/companies/${co}`), {name: `co-${tag}`, fake: true});
      for (const n of [1, 2]) {
        await setDoc(doc(db, nested(co, `del-${tag}${n}`)), {
          fullName: `fake ${tag}${n}`, phoneNumber: `0150000${tag === "a" ? 1 : 2}00${n}`,
          organizationUID: ORG, companyUID: co, status: "active", fake: true,
        });
      }
      await setDoc(doc(db, stats(co)), {count: 2, fake: true});
    }
  });
});

after(async () => env && env.cleanup());

const cgOrg = (db) => getDocs(query(collectionGroup(db, "delegates"), where("organizationUID", "==", ORG)));
const cgCo = (db, co) => getDocs(query(collectionGroup(db, "delegates"),
  where("organizationUID", "==", ORG), where("companyUID", "==", co)));
const cgPhone = (db, co, phone) => getDocs(query(collection(db, `organizations/${ORG}/companies/${co}/delegates`),
  where("phoneNumber", "==", phone)));

for (const uid of ["mkA", "prA"]) {
  describe(`company-bound ${users[uid].role} (TAS-484)`, () => {
    test("reads its own company's delegates (get, company list, collection group by company)", async () => {
      const db = as(uid);
      await assertSucceeds(getDoc(doc(db, nested(CO_A, "del-a1"))));
      const list = await assertSucceeds(getDocs(collection(db, `organizations/${ORG}/companies/${CO_A}/delegates`)));
      if (list.size !== 2) throw new Error(`expected 2, got ${list.size}`);
      const cg = await assertSucceeds(cgCo(db, CO_A));
      if (cg.size !== 2) throw new Error(`expected 2, got ${cg.size}`);
      const byPhone = await assertSucceeds(cgPhone(db, CO_A, "01500001001"));
      if (byPhone.size !== 1) throw new Error(`expected 1, got ${byPhone.size}`);
      await assertSucceeds(getDoc(doc(db, stats(CO_A))));
    });
    test("cannot read a sister company's delegate, list, stats or a chain-wide query", async () => {
      const db = as(uid);
      await assertDeniedByRule(getDoc(doc(db, nested(CO_B, "del-b1"))));
      await assertDeniedByRule(getDocs(collection(db, `organizations/${ORG}/companies/${CO_B}/delegates`)));
      await assertDeniedByRule(cgCo(db, CO_B));
      await assertDeniedByRule(cgOrg(db));
      await assertDeniedByRule(getDoc(doc(db, stats(CO_B))));
    });
    test("cannot edit or delete a sister company's delegate", async () => {
      const db = as(uid);
      await assertDeniedByRule(updateDoc(doc(db, nested(CO_B, "del-b1")), {notes: "x"}));
      await assertDeniedByRule(deleteDoc(doc(db, nested(CO_B, "del-b2"))));
    });
  });
}

describe("chain-wide staff keep the whole chain (TAS-484)", () => {
  for (const uid of ["mkOrg", "prOrg", "oa"]) {
    test(`${uid} reads both companies and the chain-wide query`, async () => {
      const db = as(uid);
      await assertSucceeds(getDoc(doc(db, nested(CO_A, "del-a1"))));
      await assertSucceeds(getDoc(doc(db, nested(CO_B, "del-b1"))));
      const cg = await assertSucceeds(cgOrg(db));
      if (cg.size !== 4) throw new Error(`expected 4, got ${cg.size}`);
      await assertSucceeds(getDoc(doc(db, stats(CO_B))));
    });
  }
  test("company HR: own company yes, sister company read only (TAS-673, temporary)", async () => {
    const db = as("hrA");
    await assertSucceeds(cgCo(db, CO_A));
    // TAS-673: the live HR web checks national IDs across the chain.
    await assertSucceeds(getDoc(doc(db, nested(CO_B, "del-b1"))));
    await assertDeniedByRule(deleteDoc(doc(db, nested(CO_B, "del-b1"))));
  });
});

describe("company-bound marketing in its own company (TAS-484)", () => {
  test("delete in its own company still works as before", async () => {
    await assertSucceeds(deleteDoc(doc(as("mkA"), nested(CO_A, "del-a2"))));
  });
  test("chain marketing still deletes in any company of the chain", async () => {
    await assertSucceeds(deleteDoc(doc(as("mkOrg"), nested(CO_B, "del-b2"))));
  });
});

describe("company source is users.companyUID only (TAS-484, review 2)", () => {
  test("marketing with companyUID: null edits, deletes and reads in any company", async () => {
    const db = as("mkNull");
    await assertSucceeds(getDoc(doc(db, nested(CO_B, "del-b1"))));
    await assertSucceeds(updateDoc(doc(db, nested(CO_B, "del-b1")), {notes: "ok"}));
    await assertSucceeds(cgOrg(db));
    // Grok review 3: the !(co is string) path of nestedDelegateDeleteOk.
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), nested(CO_B, "del-null")),
      {organizationUID: ORG, companyUID: CO_B, fake: true}));
    await assertSucceeds(deleteDoc(doc(db, nested(CO_B, "del-null"))));
  });
  test("a companyId claim without users.companyUID stays chain marketing", async () => {
    const db = as("mkClaim");
    await assertSucceeds(getDoc(doc(db, nested(CO_B, "del-b1"))));
    await assertSucceeds(cgOrg(db));
    await assertSucceeds(getDoc(doc(db, stats(CO_B))));
  });
});
