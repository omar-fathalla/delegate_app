/**
 * Emulator test (TAS-818): submitNationalIdUpdate and reviewNationalIdUpdate
 * accept the Emirates ID as printed on the card (784-YYYY-NNNNNNN-C) and store
 * it digits only, like login does. Before TAS-818 the dash was kept and the ID
 * was rejected as not 14/15 digits.
 *
 *   npm --prefix functions run build && bash scripts/emulators_exec.sh --only firestore \
 *     --project demo-tas818 "node --test functions/test/national_id_update_dash.emulator.test.js"
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const ORG = "seed-fake-tas818-org";
const CO = "seed-fake-tas818-co";
const OLD_A = "29001010108181";
const OLD_B = "29001010108182";
const UAE_A = "784199000818181";
const UAE_B = "784199000818182";

test("national ID update accepts the dashed Emirates ID and stores digits only",
  {skip: !live}, async () => {
    if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas818"});
    const {submitNationalIdUpdate, reviewNationalIdUpdate} = require("../lib/delegate_profile_edit");
    const db = getFirestore();

    const delPath = (uid) => `organizations/${ORG}/companies/${CO}/delegates/${uid}`;
    const seedDelegate = async (uid, nid) => {
      const base = {
        uid, organizationUID: ORG, companyUID: CO, companyName: "Fake 818",
        status: "active", fullName: "مندوب وهمي 818", phoneNumber: "",
        nationalId: nid, nationalityID: nid,
      };
      await db.doc(delPath(uid)).set(base);
      await db.doc(`users/${uid}`).set({role: "delegate", organizationUID: ORG, companyUID: CO,
        nationalId: nid, nationalityID: nid});
    };
    await seedDelegate("seed-fake-tas818-dlg-a", OLD_A);
    await seedDelegate("seed-fake-tas818-dlg-b", OLD_B);
    await db.doc("users/seed-fake-tas818-sup").set({role: "supervisor", organizationUID: ORG,
      companyUID: CO, fullName: "مشرف 818"});
    await db.doc("users/seed-fake-tas818-sa").set({role: "super-admin", fullName: "أدمن 818"});

    const sup = {auth: {uid: "seed-fake-tas818-sup",
      token: {role: "supervisor", orgId: ORG, organizationId: ORG, companyId: CO}}};
    const sa = {auth: {uid: "seed-fake-tas818-sa", token: {role: "super-admin"}}};

    // 1. Submit with the card format: accepted, proposal stored digits only.
    const sub = await submitNationalIdUpdate.run({
      companyUID: CO, delegateUid: "seed-fake-tas818-dlg-a", newNationalId: "784-1990-0081818-1",
    }, sup);
    assert.equal(sub.ok, true);
    const reqA = (await db.doc(`delegate_requests/${sub.requestId}`).get()).data();
    assert.equal(reqA.proposedNationalId, UAE_A);
    assert.equal(reqA.nationalId, OLD_A);

    // 2. Approve: the delegate, its users doc and the request get digits only.
    const rev = await reviewNationalIdUpdate.run({requestId: sub.requestId, approve: true}, sa);
    assert.equal(rev.status, "approved");
    const dA = (await db.doc(delPath("seed-fake-tas818-dlg-a")).get()).data();
    assert.equal(dA.nationalId, UAE_A);
    assert.equal(dA.nationalityID, UAE_A);
    const uA = (await db.doc("users/seed-fake-tas818-dlg-a").get()).data();
    assert.equal(uA.nationalId, UAE_A);

    // 3. A pending proposal written with dashes (Admin SDK / older data) is
    // still approved, and what lands on the delegate is digits only.
    const reqB = db.doc("delegate_requests/seed-fake-tas818-req-b");
    await reqB.set({
      id: reqB.id, requestType: "update_national_id", actionType: "update_national_id",
      status: "pending", companyUID: CO, companyName: "Fake 818", organizationUID: ORG,
      existingDelegateUid: "seed-fake-tas818-dlg-b", supervisorUid: "seed-fake-tas818-sup",
      fullName: "مندوب وهمي 818", nationalId: OLD_B, proposedNationalId: "784-1990-0081818-2",
    });
    const revB = await reviewNationalIdUpdate.run({requestId: reqB.id, approve: true}, sa);
    assert.equal(revB.status, "approved");
    const dB = (await db.doc(delPath("seed-fake-tas818-dlg-b")).get()).data();
    assert.equal(dB.nationalId, UAE_B);
    assert.equal(dB.nationalityID, UAE_B);

    // 4. The dash does not open a way around the format check.
    await assert.rejects(
      submitNationalIdUpdate.run({
        companyUID: CO, delegateUid: "seed-fake-tas818-dlg-b", newNationalId: "785-1990-0081818-3",
      }, sup),
      (e) => e.code === "invalid-argument",
    );

    // 5. A stored ID with dashes counts as the same ID: no no-op request.
    await seedDelegate("seed-fake-tas818-dlg-c", "784-1990-0081818-3");
    await assert.rejects(
      submitNationalIdUpdate.run({
        companyUID: CO, delegateUid: "seed-fake-tas818-dlg-c", newNationalId: "784199000818183",
      }, sup),
      (e) => e.code === "failed-precondition",
    );
  });
