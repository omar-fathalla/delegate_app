/**
 * Emulator test (TAS-676): checkDelegateDuplicate is the server-side national
 * ID check the live HR web uses instead of a client collectionGroup query over
 * the whole chain. A company staff member must learn that a sibling company in
 * the same chain already has the delegate WITHOUT being able to read it, so the
 * temporary chain read in firestore.rules (TAS-673) can be removed.
 *
 *   npm --prefix functions run build && bash scripts/emulators_exec.sh --only firestore \
 *     --project demo-tas676 "node --test functions/test/check_delegate_duplicate.emulator.test.js"
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const ORG = "seed-fake-tas676-org";
const ORG2 = "seed-fake-tas676-org2";
const CO_A = "seed-fake-tas676-co-a";
const CO_B = "seed-fake-tas676-co-b"; // sister company, same chain
const CO_X = "seed-fake-tas676-co-x"; // another chain
const NID_A = "29001010100011";
const NID_B = "29001010100022";
const NID_X = "29001010100033";
const NID_FREE = "29001010100099";
const NID_OLD = "29001010100044"; // inactive delegate in the sister company
const NID_UAE = "784199000081801"; // TAS-818: Emirates ID stored digits only

test("company staff learn a chain duplicate without reading it; scope and rate limit hold",
  {skip: !live}, async () => {
    if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas676"});
    const {checkDelegateDuplicate} = require("../lib/check_delegate_duplicate");
    const db = getFirestore();

    const del = (org, co, id, data) =>
      db.doc(`organizations/${org}/companies/${co}/delegates/${id}`).set({
        organizationUID: org, companyUID: co, status: "active", ...data,
      });
    // Same shape the live web writes: nationalityID, companyName on the doc.
    await del(ORG, CO_A, "d-a", {nationalityID: NID_A, companyName: "Fake A", fullName: "مندوب أ"});
    await del(ORG, CO_B, "d-b", {nationalityID: NID_B, companyName: "Fake B", fullName: "مندوب ب"});
    await del(ORG, CO_B, "d-old", {nationalityID: NID_OLD, companyName: "Fake B", status: "inactive"});
    await del(ORG2, CO_X, "d-x", {nationalityID: NID_X, companyName: "Fake X", fullName: "مندوب س"});
    await del(ORG, CO_B, "d-uae", {nationalityID: NID_UAE, companyName: "Fake B", fullName: "مندوب إماراتي"});

    const staff = {
      hrA: {role: "hr", co: CO_A},
      adminA: {role: "company-admin", co: CO_A},
      supA: {role: "supervisor", co: CO_A},
      rate: {role: "hr", co: CO_A},
    };
    for (const [uid, s] of Object.entries(staff)) {
      await db.doc(`users/${uid}`).set({role: s.role, organizationUID: ORG, companyUID: s.co});
    }
    await db.doc("users/delegate1").set({role: "delegate", organizationUID: ORG, companyUID: CO_A});
    // A users doc that claims staff with no claim in the token (TAS-23).
    await db.doc("users/noclaim").set({role: "hr", organizationUID: ORG, companyUID: CO_A});
    await db.doc("users/orgadm").set({role: "organization-admin", organizationUID: ORG});

    const ctx = (uid) => {
      const s = staff[uid];
      const token = s ? {role: s.role, orgId: ORG, organizationId: ORG, companyId: s.co} : {};
      if (uid === "orgadm") Object.assign(token, {role: "organization-admin", orgId: ORG, organizationId: ORG});
      return {auth: {uid, token}};
    };
    const call = (data, uid) => checkDelegateDuplicate.run(data, ctx(uid));
    const codeOf = async (p) => {
      try {
        await p;
      } catch (e) {
        return `${e.code}:${e.message}`;
      }
      return "ok";
    };

    // Sister company in the same chain: found, and only the name comes back.
    for (const uid of ["hrA", "adminA", "supA"]) {
      const r = await call({nationalId: NID_B, companyUID: CO_A}, uid);
      assert.deepEqual(r, {duplicate: true, reason: "another_company", companyName: "Fake B", field: "nationalId"}, uid);
    }
    // Own company.
    assert.deepEqual(await call({nationalId: NID_A, companyUID: CO_A}, "hrA"),
      {duplicate: true, reason: "same_company", field: "nationalId"});
    // Another chain is also a duplicate (TAS-70: a delegate belongs to one company only).
    assert.deepEqual(await call({nationalId: NID_X, companyUID: CO_A}, "hrA"),
      {duplicate: true, reason: "another_company", companyName: "Fake X", field: "nationalId"});
    // Free and inactive IDs.
    assert.deepEqual(await call({nationalId: NID_FREE, companyUID: CO_A}, "hrA"), {duplicate: false});
    assert.deepEqual(await call({nationalId: NID_OLD, companyUID: CO_A}, "hrA"), {duplicate: false});
    // Editing the same delegate's own ID (web passes excludeDelegateUid).
    assert.deepEqual(await call({nationalId: NID_A, companyUID: CO_A, excludeDelegateUid: "d-a"}, "hrA"),
      {duplicate: false});
    // excludeDelegateUid cannot hide a sister company's delegate (L-7).
    assert.equal((await call({nationalId: NID_B, companyUID: CO_A, excludeDelegateUid: "d-b"}, "hrA")).duplicate,
      true);
    // Arabic-Indic digits are normalized.
    assert.equal((await call({nationalId: "٢٩٠٠١٠١٠١٠٠٠٢٢", companyUID: CO_A}, "hrA")).duplicate, true);

    // TAS-818: the Emirates ID as printed on the card (with dashes) matches
    // the stored digits-only copy, before it was rejected as nationalId-format.
    assert.deepEqual(await call({nationalId: "784-1990-0008180-1", companyUID: CO_A}, "hrA"),
      {duplicate: true, reason: "another_company", companyName: "Fake B", field: "nationalId"});
    assert.deepEqual(await call({nationalId: "784\u20131990\u20130008180\u20131", companyUID: CO_A}, "hrA"),
      {duplicate: true, reason: "another_company", companyName: "Fake B", field: "nationalId"});
    assert.deepEqual(await call({nationalId: "784-1990-0008180-9", companyUID: CO_A}, "hrA"),
      {duplicate: false});

    // No delegate fields leak: the payload keys are fixed.
    const r = await call({nationalId: NID_B, companyUID: CO_A}, "adminA");
    assert.deepEqual(Object.keys(r).sort(), ["companyName", "duplicate", "field", "reason"]);

    // Scope: a company caller cannot check as the sister company.
    assert.match(await codeOf(call({nationalId: NID_B, companyUID: CO_B}, "hrA")), /^permission-denied/);
    assert.match(await codeOf(call({nationalId: NID_B, companyUID: CO_A}, "delegate1")), /^permission-denied/);
    assert.match(await codeOf(call({nationalId: NID_B, companyUID: CO_A}, "noclaim")), /^permission-denied/);
    assert.match(await codeOf(call({nationalId: NID_B, companyUID: CO_A}, "orgadm")),
      /^failed-precondition:org-admin-no-company/);
    assert.match(await codeOf(checkDelegateDuplicate.run({nationalId: NID_B, companyUID: CO_A}, {})),
      /^unauthenticated/);
    // TAS-1143: a shared phone is a duplicate and says so; a free ID with it does not hide it.
    await del(ORG, CO_B, "d-ph", {nationalityID: "29001010100055", phoneNumber: "+971501110143", companyName: "Fake B"});
    assert.deepEqual(await call({nationalId: NID_FREE, phoneNumber: "0501110143", companyUID: CO_A}, "hrA"),
      {duplicate: true, reason: "another_company", companyName: "Fake B", field: "phoneNumber"});
    // An ID typed backwards is refused with the reason old clients already know.
    assert.match(await codeOf(call({nationalId: "11000101010092", companyUID: CO_A}, "hrA")),
      /^invalid-argument:nationalId-format/);

    // Bad input.
    assert.match(await codeOf(call({nationalId: "123", companyUID: CO_A}, "hrA")), /^invalid-argument/);
    assert.match(await codeOf(call({nationalId: NID_B}, "hrA")), /^invalid-argument/);

    // Rate limit: 30 checks per 10 minutes per account, then resource-exhausted.
    for (let i = 0; i < 30; i++) {
      await call({nationalId: NID_FREE, companyUID: CO_A}, "rate");
    }
    assert.match(await codeOf(call({nationalId: NID_FREE, companyUID: CO_A}, "rate")), /^resource-exhausted/);
    // Other accounts are not affected.
    assert.deepEqual(await call({nationalId: NID_FREE, companyUID: CO_A}, "supA"), {duplicate: false});
  });
