/**
 * Emulator test (TAS-1020): a chain admin's direct delete of a delegate of a
 * company in 3 chains removes every copy (deleteDelegateFromAllChains), and a
 * reconcile like the daily one creates nothing afterwards. The reconcile also
 * re-reads the copies right before writing: copies deleted between its plan
 * and its writes get no create and no stub merge (the race seen on
 * tashil-dev on 14 Dec). Fake data only.
 *
 *   npm run test:e2e:tas1020-delete-all-chains
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const A = "seed-fake-tas1020-a";
const B = "seed-fake-tas1020-b";
const C = "seed-fake-tas1020-c";
const D = "seed-fake-tas1020-d";
const CO = "seed-fake-tas1020-co";
const CO_D = "seed-fake-tas1020-co-d";

const claims = {
  oaA: {role: "organization-admin", orgId: A, organizationId: A},
  oaD: {role: "organization-admin", orgId: D, organizationId: D},
  sup: {role: "supervisor", orgId: A, organizationId: A, companyId: CO},
  ts: {role: "technical_support"},
};

test("delete from all chains, then no reconcile brings the delegate back", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas1020"});
  const {deleteDelegateFromAllChains} = require("../lib/delete_delegate_all_chains");
  const {reconcileCompanyChainLinks} = require("../lib/company_chain_autolink");
  const db = getFirestore();
  const call = (uid, data) => deleteDelegateFromAllChains.run(data, {auth: {uid, token: claims[uid]}});
  const path = (org, uid, co = CO) => `organizations/${org}/companies/${co}/delegates/${uid}`;
  const exists = async (p) => (await db.doc(p).get()).exists;
  const copiesOf = async (uid) => {
    const out = [];
    for (const o of [A, B, C]) if (await exists(path(o, uid))) out.push(o);
    return out;
  };
  const seedCopy = (org, uid, extra = {}) => db.doc(path(org, uid)).set({
    uid, status: "active", fullName: `مندوب ${uid}`, delegatePublicId: `DEL-${uid.length}`,
    companyUID: CO, organizationUID: org, organizationName: `سلسلة ${org}`, position: "Promoter",
    allOrganizationNames: [`سلسلة ${A}`, `سلسلة ${B}`, `سلسلة ${C}`], fake: true, ...extra,
  });

  await db.doc("config/subscriptions").set({freePromotionLastDay: "2099-12-31"});
  for (const o of [A, B, C, D]) await db.doc(`organizations/${o}`).set({name: `سلسلة ${o}`, fake: true});
  for (const o of [A, B, C]) await db.doc(`organizations/${o}/companies/${CO}`).set({name: "شركة 1020", delegates: 1, fake: true});
  await db.doc(`organizations/${D}/companies/${CO_D}`).set({name: "شركة تانية", fake: true});
  await db.doc("users/oaA").set({role: "organization-admin", organizationUID: A, displayName: "أدمن أ", fake: true});

  // d1: in CO in all 3 chains, with requests in A and B.
  for (const o of [A, B, C]) await seedCopy(o, "d1");
  await db.doc("users/d1").set({role: "delegate", status: "active", companyUID: CO, fake: true});
  const req = (org, id, data) => db.doc(`organizations/${org}/companies/${CO}/requests/${id}`)
    .set({targetDelegateId: "d1", fake: true, ...data});
  await req(A, "r-open", {actionType: "update", status: "pending"});
  await req(A, "r-approved-delete", {actionType: "delete", status: "approved"});
  await req(B, "r-open-b", {actionType: "suspend", status: "pending"});
  await req(B, "r-other", {targetDelegateId: "d9", actionType: "update", status: "pending"});

  // Refused: an unrelated chain's admin, a supervisor, a company not in the chain, no reason.
  const rejects = (p, code, reason) => assert.rejects(p, (e) => {
    assert.equal(e.code, code);
    assert.equal(e.details?.reason, reason);
    return true;
  });
  const input = {organizationUID: A, companyUID: CO, delegateId: "d1", reason: "سبب تجريبي"};
  await rejects(call("oaD", input), "permission-denied", "not_allowed");
  await rejects(call("sup", input), "permission-denied", "not_allowed");
  await rejects(call("oaD", {...input, organizationUID: D}), "not-found", "company_not_in_chain");
  await rejects(call("oaA", {...input, reason: " "}), "invalid-argument", "reason_required");
  await rejects(call("oaA", {...input, delegateId: "nobody"}), "not-found", "delegate_not_found");
  assert.deepEqual(await copiesOf("d1"), [A, B, C], "nothing deleted by a refused call");

  const res = await call("oaA", input);
  assert.equal(res.deletedCopies, 3);
  assert.deepEqual([...res.chains].sort(), [A, B, C].sort());
  assert.equal(res.deletedRequests, 2);
  assert.deepEqual(await copiesOf("d1"), []);
  assert.equal(await exists(`organizations/${A}/companies/${CO}/requests/r-open`), false);
  assert.equal(await exists(`organizations/${B}/companies/${CO}/requests/r-open-b`), false);
  assert.equal(await exists(`organizations/${A}/companies/${CO}/requests/r-approved-delete`), true);
  assert.equal(await exists(`organizations/${B}/companies/${CO}/requests/r-other`), true);
  const notes = (await db.collection(`organizations/${A}/companies/${CO}/notifications`).get()).docs.map((d) => d.data());
  assert.equal(notes.length, 1);
  assert.equal(notes[0].message, "تم حذف المندوب مندوب d1 (DEL-2) بواسطة إدارة المنظمة. سبب الحذف: سبب تجريبي");
  assert.equal(notes[0].organizationId, A);
  assert.equal(notes[0].read, false);
  const sent = (await db.collection(`organizations/${A}/sent_notifications`).get()).docs.map((d) => d.data());
  assert.equal(sent.length, 1);
  assert.equal(sent[0].targetCount, 1);
  assert.equal(sent[0].message, notes[0].message);

  // Like the daily run: nothing comes back.
  const after = await reconcileCompanyChainLinks(db, CO);
  assert.equal(after.created, 0, JSON.stringify(after));
  assert.deepEqual(await copiesOf("d1"), []);

  // Control (the test can fail): a delegate in chain A only is still linked to B and C.
  await seedCopy(A, "d4");
  const linked = await reconcileCompanyChainLinks(db, CO, {onlyUid: "d4"});
  assert.equal(linked.created, 2, JSON.stringify(linked));
  assert.deepEqual(await copiesOf("d4"), [A, B, C]);

  // Race: d2 is in chain A only, so the reconcile plans copies in B and C;
  // the delete lands between the plan and the writes. No create.
  await seedCopy(A, "d2");
  await db.doc("users/d2").set({role: "delegate", status: "active", companyUID: CO, organizationNames: [], fake: true});
  const race = await reconcileCompanyChainLinks(db, CO, {
    onlyUid: "d2",
    beforeWrite: async () => {
      const r = await call("oaA", {organizationUID: A, companyUID: CO, delegateId: "d2", reason: "race"});
      assert.equal(r.deletedCopies, 1);
    },
  });
  assert.equal(race.created, 0, JSON.stringify(race));
  assert.equal(race.goneBeforeWrite, 1);
  assert.deepEqual(await copiesOf("d2"), []);

  // Race on the merges: d3 is in all chains with a stale chain list (a merge
  // is planned on each copy and on users/d3); all copies go meanwhile. No
  // copy comes back as a stub.
  for (const o of [A, B, C]) await seedCopy(o, "d3", {allOrganizationNames: ["قديم"], position: "Supervisor"});
  await db.doc("users/d3").set({role: "delegate", status: "active", companyUID: CO, organizationNames: [], fake: true});
  const race2 = await reconcileCompanyChainLinks(db, CO, {
    onlyUid: "d3",
    beforeWrite: async () => {
      await call("ts", {organizationUID: B, companyUID: CO, delegateId: "d3", reason: "race"});
    },
  });
  assert.equal(race2.created, 0);
  assert.equal(race2.updatedCopies, 0, JSON.stringify(race2));
  assert.equal(race2.updatedUsers, 0, JSON.stringify(race2));
  assert.deepEqual(await copiesOf("d3"), []);
  assert.deepEqual((await db.doc("users/d3").get()).data().organizationNames, []);
});
