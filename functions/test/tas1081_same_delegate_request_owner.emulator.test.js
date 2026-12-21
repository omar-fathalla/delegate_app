/**
 * Emulator test (TAS-1081): the duplicate check behind checkDelegateDuplicate
 * and the profile edits (findDuplicateDecision) must not skip another person's
 * pending new_delegate request just because it carries the edited delegate's
 * uid in existingDelegateUid / delegateUid. The delegate's own registration
 * request (doc id = delegate uid) and their add_organization request are still
 * skipped.
 *
 *   npm run test:e2e:tas1081-same-delegate
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const ORG = "seed-fake-tas1081-org";
const CO = "seed-fake-tas1081-co";
const D1 = "seed-fake-tas1081-d1";
const NID_D1 = "29001010108101";
const NID_OTHER = "29001010108133"; // another person's pending registration
const NID_OTHER2 = "29001010108144"; // same, with no requestType and delegateUid

test("another person's new_delegate request with the delegate's uid still blocks the national ID",
  {skip: !live}, async () => {
    if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas1081"});
    const {findDuplicateDecision} = require("../lib/check_delegate_duplicate_query");
    const db = getFirestore();

    await db.doc(`organizations/${ORG}/companies/${CO}/delegates/${D1}`).set({
      organizationUID: ORG, companyUID: CO, status: "active", nationalityID: NID_D1, uid: D1,
    });
    // D1's own registration and add_organization requests.
    await db.doc(`delegate_requests/${D1}`).set({
      requestType: "new_delegate", status: "approved", companyUID: CO, nationalityID: NID_D1,
    });
    await db.doc("delegate_requests/seed-fake-tas1081-addorg").set({
      requestType: "add_organization", status: "pending", companyUID: CO,
      nationalityID: NID_D1, existingDelegateUid: D1,
    });
    // Other people's pending registrations that carry D1's uid.
    await db.doc("delegate_requests/seed-fake-tas1081-other").set({
      requestType: "new_delegate", status: "pending", companyUID: CO,
      nationalityID: NID_OTHER, existingDelegateUid: D1,
    });
    await db.doc("delegate_requests/seed-fake-tas1081-other2").set({
      status: "pending", companyUID: CO, nationalityID: NID_OTHER2, delegateUid: D1,
    });

    const check = (nationalId) =>
      findDuplicateDecision(db, {nationalId, companyUID: CO, excludeDelegateUid: D1});

    // D1 keeps their own number: their own delegate doc and requests are skipped.
    assert.deepEqual(await check(NID_D1), {duplicate: false});
    // D1 moving to another person's pending number is a duplicate.
    for (const nid of [NID_OTHER, NID_OTHER2]) {
      const r = await check(nid);
      assert.equal(r.duplicate, true, nid);
      assert.equal(r.reason, "same_company", nid);
    }
  });
