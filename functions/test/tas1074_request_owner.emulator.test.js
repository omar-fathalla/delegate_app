/**
 * Emulator test (TAS-1074): approving a national ID update of a delegate does
 * not write the new number on another person's pending new_delegate request
 * that carries the delegate in existingDelegateUid / delegateUid; the
 * delegate's own registration and open add_organization request still get it.
 * editDelegateProfile / submitNationalIdUpdate by requestId of such a request
 * are about the request's person, not the old delegate.
 *
 *   npm run test:e2e:tas1074-request-owner
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const ORG = "seed-fake-tas1074-org";
const CO = "seed-fake-tas1074-co";
const DLG = "seed-fake-tas1074-dlg";
const OLD = "29001010107401";
const NEW = "29001010107499";
const OTHER = "29001010107403";

test("national ID update of a delegate leaves another person's new_delegate request alone",
  {skip: !live}, async () => {
    if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas1074"});
    const {submitNationalIdUpdate, reviewNationalIdUpdate, editDelegateProfile} =
      require("../lib/delegate_profile_edit");
    const db = getFirestore();
    const common = {organizationUID: ORG, companyUID: CO, companyName: "Fake 1074"};

    await db.doc(`organizations/${ORG}/companies/${CO}/delegates/${DLG}`).set({
      ...common, uid: DLG, status: "active", fullName: "مندوب 1074", phoneNumber: "",
      nationalId: OLD, nationalityID: OLD,
    });
    await db.doc(`users/${DLG}`).set({...common, role: "delegate", nationalId: OLD, nationalityID: OLD});
    // The delegate's own registration (doc id = the delegate).
    await db.doc(`delegate_requests/${DLG}`).set({
      ...common, requestType: "new_delegate", status: "approved", nationalId: OLD, nationalityID: OLD,
    });
    // Open add_organization of the same delegate.
    await db.doc("delegate_requests/seed-fake-tas1074-req-add").set({
      ...common, requestType: "add_organization", status: "pending", existingDelegateUid: DLG,
      nationalId: OLD, nationalityID: OLD,
    });
    // Another person's pending registrations naming the delegate.
    await db.doc("delegate_requests/seed-fake-tas1074-req-new").set({
      ...common, requestType: "new_delegate", status: "pending", existingDelegateUid: DLG,
      fullName: "شخص تاني 1074", nationalId: OTHER, nationalityID: OTHER,
    });
    await db.doc("delegate_requests/seed-fake-tas1074-req-legacy").set({
      ...common, status: "pending", delegateUid: DLG, // no requestType = new_delegate
      fullName: "شخص تالت 1074", nationalId: OTHER, nationalityID: OTHER,
    });
    await db.doc("users/seed-fake-tas1074-sup").set({...common, role: "supervisor", fullName: "مشرف 1074"});
    await db.doc("users/seed-fake-tas1074-sa").set({role: "super-admin", fullName: "أدمن 1074"});
    const sup = {auth: {uid: "seed-fake-tas1074-sup",
      token: {role: "supervisor", orgId: ORG, organizationId: ORG, companyId: CO}}};
    const sa = {auth: {uid: "seed-fake-tas1074-sa", token: {role: "super-admin"}}};

    const sub = await submitNationalIdUpdate.run({companyUID: CO, delegateUid: DLG, newNationalId: NEW}, sup);
    assert.equal(sub.ok, true);
    const rev = await reviewNationalIdUpdate.run({requestId: sub.requestId, approve: true}, sa);
    assert.equal(rev.status, "approved");

    const read = async (id) => (await db.doc(`delegate_requests/${id}`).get()).data();
    assert.equal((await db.doc(`organizations/${ORG}/companies/${CO}/delegates/${DLG}`).get()).get("nationalId"), NEW);
    assert.equal((await read(DLG)).nationalId, NEW, "own registration synced");
    assert.equal((await read("seed-fake-tas1074-req-add")).nationalId, NEW, "open add_organization synced");
    for (const id of ["seed-fake-tas1074-req-new", "seed-fake-tas1074-req-legacy"]) {
      const r = await read(id);
      assert.equal(r.nationalId, OTHER, `${id} nationalId untouched`);
      assert.equal(r.nationalityID, OTHER, `${id} nationalityID untouched`);
    }

    // editDelegateProfile by requestId of the other person's request edits
    // that request only, never the old delegate.
    const edit = await editDelegateProfile.run({
      companyUID: CO, requestId: "seed-fake-tas1074-req-new", fullName: "شخص تاني معدّل 1074",
    }, sup);
    assert.equal(edit.ok, true);
    assert.equal((await read("seed-fake-tas1074-req-new")).fullName, "شخص تاني معدّل 1074");
    assert.equal((await db.doc(`organizations/${ORG}/companies/${CO}/delegates/${DLG}`).get()).get("fullName"),
      "مندوب 1074", "the old delegate is not edited");
    assert.equal((await read("seed-fake-tas1074-req-add")).fullName, undefined, "nor its add_organization request");
  });
