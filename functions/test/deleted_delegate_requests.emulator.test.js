/**
 * Emulator test (TAS-743, TAS-749, TAS-750, TAS-860): when a delegate's last copy is deleted,
 * onDelegateLinkDeleted closes its requests, and checkDelegateDuplicate stops
 * reporting the national ID as taken. A copy left in another chain keeps it.
 *
 *   npm --prefix functions run build && bash scripts/emulators_exec.sh --only firestore,auth \
 *     --project demo-tas743 "node --test functions/test/deleted_delegate_requests.emulator.test.js"
 *   (or: npm run test:e2e:tas860-deleted-requests)
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const ORG = "seed-fake-tas743-org";
const ORG2 = "seed-fake-tas743-org2";
const CO = "seed-fake-tas743-co";
const NID = "29001010107431";
const NID2 = "29001010107432";

test("deleting the last copy frees the national ID; paid and approved requests keep their status",
  {skip: !live}, async () => {
    const admin = require("firebase-admin");
    if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas743"});
    const {checkDelegateDuplicate} = require("../lib/check_delegate_duplicate");
    const {onDelegateLinkDeleted} = require("../lib/delegate_link_deleted");
    const db = admin.firestore();

    await db.doc("users/hr743").set({role: "hr", organizationUID: ORG, companyUID: CO});
    const call = (nationalId) => checkDelegateDuplicate.run({nationalId, companyUID: CO}, {
      auth: {uid: "hr743", token: {role: "hr", orgId: ORG, organizationId: ORG, companyId: CO}},
    });
    const delRef = (org, id) => db.doc(`organizations/${org}/companies/${CO}/delegates/${id}`);
    const seedDelegate = (org, id, nid) => delRef(org, id).set({
      uid: id, organizationUID: org, companyUID: CO, companyName: "Fake 743",
      status: "active", nationalityID: nid, fullName: "مندوب وهمي", phoneNumber: "",
    });
    const req = (id, data) => db.doc(`delegate_requests/${id}`).set({
      companyUID: CO, companyName: "Fake 743", organizationUID: ORG, nationalId: NID, ...data,
    });
    const deleteAndFire = async (org, id) => {
      const snap = await delRef(org, id).get();
      await delRef(org, id).delete();
      await onDelegateLinkDeleted.run(snap, {params: {orgId: org, companyId: CO, delegateId: id}});
    };

    // Same shape as the prod case: join request id = delegate uid, still pending.
    await seedDelegate(ORG, "d743", NID);
    await req("d743", {requestType: "new_delegate", status: "pending", paymentStatus: "waived"});
    await req("r-nid", {requestType: "update_national_id", status: "pending", existingDelegateUid: "d743",
      paymentStatus: "not_required"});
    await req("r-paid", {requestType: "renewal", status: "pending", existingDelegateUid: "d743", paymentStatus: "paid"});
    // TAS-749: a paid new_delegate still queued for Paymob auto-approval.
    await req("r-queued", {requestType: "new_delegate", status: "pending", existingDelegateUid: "d743",
      paymentMethod: "paymob", paymentStatus: "paid", autoApproveQueue: "pending", orgCompanyCheck: "ok",
      supervisorUid: "sup743"});
    await req("r-del", {requestType: "delete_delegate", status: "approved", existingDelegateUid: "d743"});
    // TAS-750: a delete request still pending (deleted from the HR web meanwhile).
    await req("r-del-open", {requestType: "delete_delegate", status: "pending", existingDelegateUid: "d743"});

    assert.equal((await call(NID)).duplicate, true, "taken while the delegate exists");
    await deleteAndFire(ORG, "d743");

    const get = async (id) => (await db.doc(`delegate_requests/${id}`).get()).data();
    const join = await get("d743");
    assert.equal(join.status, "cancelled");
    assert.equal(join.statusReason, "delegate_deleted");
    assert.ok(join.delegateDeletedAt);
    assert.equal((await get("r-nid")).status, "cancelled");
    const paid = await get("r-paid");
    assert.equal(paid.status, "pending", "a paid request keeps its status for the refund decision");
    assert.ok(paid.delegateDeletedAt);
    // TAS-749: the queued paid request leaves the auto-approval queue, waits
    // for staff, and every approval path refuses it.
    const queued = await get("r-queued");
    assert.equal(queued.status, "pending");
    assert.equal(queued.autoApproveQueue, undefined);
    assert.equal(queued.needsReview, true);
    assert.equal(queued.autoApproveBlocked, "delegate_deleted");
    const {autoApproveRetryable} = require("../lib/paymob_auto_approve_logic");
    const {checkRequestState} = require("../lib/approve_delegate_documents_logic");
    assert.equal(autoApproveRetryable(queued), false);
    assert.deepEqual(checkRequestState("r-queued", queued), {ok: false, reason: "delegate_deleted"});
    const del = await get("r-del");
    assert.equal(del.status, "approved");
    assert.equal(del.delegateDeletedAt, undefined, "delete_delegate is left alone");
    const delOpen = await get("r-del-open");
    assert.equal(delOpen.status, "cancelled", "TAS-750: an open delete request is closed");
    assert.ok(delOpen.delegateDeletedAt);

    assert.deepEqual(await call(NID), {duplicate: false}, "free after the last copy is deleted");

    // Retry of the trigger writes nothing new.
    const before = (await db.doc("delegate_requests/d743").get()).updateTime;
    await onDelegateLinkDeleted.run(await delRef(ORG, "d743").get(),
      {params: {orgId: ORG, companyId: CO, delegateId: "d743"}});
    assert.equal((await db.doc("delegate_requests/d743").get()).updateTime.isEqual(before), true);

    // A copy in another chain is still live: nothing is closed.
    await seedDelegate(ORG, "d743b", NID2);
    await seedDelegate(ORG2, "d743b", NID2);
    await req("d743b", {requestType: "new_delegate", status: "approved", nationalId: NID2, paymentStatus: "waived"});
    await deleteAndFire(ORG, "d743b");
    const kept = await get("d743b");
    assert.equal(kept.status, "approved");
    assert.equal(kept.delegateDeletedAt, undefined);
    assert.equal((await call(NID2)).duplicate, true, "still taken while another copy exists");

    // Deleting the last copy: approved request is marked, not changed.
    await deleteAndFire(ORG2, "d743b");
    const marked = await get("d743b");
    assert.equal(marked.status, "approved");
    assert.ok(marked.delegateDeletedAt);
    assert.deepEqual(await call(NID2), {duplicate: false});

    // TAS-750: an older copy with no uid and another phone, same national ID,
    // is still the same person: nothing is closed.
    const NID3 = "29001010107503";
    await delRef(ORG, "d750").set({uid: "d750", organizationUID: ORG, companyUID: CO, status: "active",
      nationalityID: NID3, fullName: "مندوب وهمي", phoneNumber: "01500075001"});
    await delRef(ORG2, "d750").set({organizationUID: ORG2, companyUID: CO, status: "active",
      nationalityID: NID3, fullName: "مندوب وهمي", phoneNumber: "01500075002"});
    await req("d750", {requestType: "new_delegate", status: "pending", nationalId: NID3, paymentStatus: "waived"});
    await deleteAndFire(ORG, "d750");
    const stillOpen = await get("d750");
    assert.equal(stillOpen.status, "pending", "a copy found by national ID keeps the request open");
    assert.equal(stillOpen.delegateDeletedAt, undefined);
  });

// TAS-860: the app no longer deletes delegate_requests (profile screen step 3).
// The trigger now also finds requests by the deleted copy's national ID /
// phone, with the same queries as checkDelegateDuplicate, and only closes
// the ones about this delegate or about nobody, made before the delete.
test("TAS-860: requests found by national ID / phone are closed, never deleted; other people's are left alone",
  {skip: !live}, async () => {
    const admin = require("firebase-admin");
    if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas743"});
    const {checkDelegateDuplicate} = require("../lib/check_delegate_duplicate");
    const {onDelegateLinkDeleted} = require("../lib/delegate_link_deleted");
    const db = admin.firestore();
    const {Timestamp} = admin.firestore;

    const CO860 = "seed-fake-tas860-co";
    const CO_OTHER = "seed-fake-tas860-co-other";
    await db.doc("users/hr860").set({role: "hr", organizationUID: ORG, companyUID: CO860});
    const call = (nationalId) => checkDelegateDuplicate.run({nationalId, companyUID: CO860}, {
      auth: {uid: "hr860", token: {role: "hr", orgId: ORG, organizationId: ORG, companyId: CO860}},
    });
    const delRef = (id, co = CO860) => db.doc(`organizations/${ORG}/companies/${co}/delegates/${id}`);
    const reqRef = (id) => db.doc(`delegate_requests/${id}`);
    const get = async (id) => (await reqRef(id).get()).data();
    const DELETED_AT = "2026-12-13T12:00:00.000Z";
    const before = Timestamp.fromDate(new Date("2026-12-13T11:00:00.000Z"));
    const deleteAndFire = async (id) => {
      const snap = await delRef(id).get();
      await delRef(id).delete();
      await onDelegateLinkDeleted.run(snap, {
        params: {orgId: ORG, companyId: CO860, delegateId: id}, timestamp: DELETED_AT,
      });
    };

    // --- A: requests about nobody, found by identity only, are closed.
    // (د) the deleted copy stores its national ID as a number.
    const NIDA = "29001010108601";
    await delRef("d860a").set({uid: "d860a", organizationUID: ORG, companyUID: CO860, status: "active",
      nationalityID: Number(NIDA), fullName: "مندوب وهمي", phoneNumber: "01500086001"});
    const base = {companyUID: CO860, organizationUID: ORG, requestType: "update_national_id"};
    await reqRef("r860-nid").set({...base, status: "pending", nationalId: NIDA, paymentStatus: "not_required"});
    await reqRef("r860-nationality").set({...base, status: "pending", nationalityID: NIDA,
      paymentStatus: "paid", createdAt: before});
    await reqRef("r860-companyid").set({companyId: CO860, organizationUID: ORG, requestType: "update_national_id",
      status: "approved", nationalId: NIDA, paymentStatus: "paid", createdAt: "2026-12-13T11:00:00.000Z"});
    await reqRef("r860-phone").set({...base, requestType: "update_phone", status: "pending",
      phoneNumber: "+201500086001", paymentStatus: "not_required"});
    assert.equal((await call(NIDA)).duplicate, true, "taken while the delegate exists");

    await deleteAndFire("d860a");
    for (const id of ["r860-nid", "r860-nationality", "r860-companyid", "r860-phone"]) {
      assert.ok((await reqRef(id).get()).exists, `${id} is never deleted`);
    }
    const nid = await get("r860-nid");
    assert.equal(nid.status, "cancelled", "(ج) no createdAt counts as before the delete");
    assert.ok(nid.delegateDeletedAt);
    const nat = await get("r860-nationality");
    assert.equal(nat.status, "pending", "a paid request keeps its status for the refund");
    assert.equal(nat.needsReview, true);
    assert.ok(nat.delegateDeletedAt);
    const coId = await get("r860-companyid");
    assert.equal(coId.status, "approved");
    assert.ok(coId.delegateDeletedAt, "found on the legacy companyId field");
    const ph = await get("r860-phone");
    assert.equal(ph.status, "cancelled", "found by the +20 phone variant");
    assert.deepEqual(await call(NIDA), {duplicate: false}, "the national ID is free again");

    // --- B: other people's requests, and later ones, are not touched.
    const NIDB = "29001010108602";
    await delRef("d860b").set({uid: "d860b", organizationUID: ORG, companyUID: CO860, status: "inactive",
      nationalityID: NIDB, fullName: "مندوب وهمي", phoneNumber: "01500086002"});
    // (أ) Y re-added with a new uid: one with a copy, one with no copy at all.
    await delRef("d860y1").set({uid: "d860y1", organizationUID: ORG, companyUID: CO860, status: "pending",
      nationalityID: NIDB, fullName: "مندوب وهمي", phoneNumber: "01500086002"});
    await reqRef("d860y1").set({...base, requestType: "new_delegate", status: "pending", nationalId: NIDB,
      paymentStatus: "not_required", createdAt: before});
    await reqRef("d860y2").set({...base, requestType: "new_delegate", status: "pending", nationalId: NIDB,
      paymentStatus: "paid", autoApproveQueue: "pending", createdAt: before});
    // (ب) made after the delete: Timestamp and ISO string.
    await reqRef("r860-after-ts").set({...base, status: "pending", nationalId: NIDB, paymentStatus: "not_required",
      createdAt: Timestamp.fromDate(new Date("2026-12-13T12:00:05.000Z"))});
    await reqRef("r860-after-iso").set({...base, status: "pending", nationalId: NIDB, paymentStatus: "not_required",
      createdAt: "2026-12-13T12:00:05.000Z"});
    // Same national ID, another company; same phone, another person.
    await reqRef("r860-other-co").set({...base, companyUID: CO_OTHER, status: "pending", nationalId: NIDB,
      paymentStatus: "not_required"});
    await reqRef("r860-family-phone").set({...base, requestType: "update_phone", status: "pending",
      phoneNumber: "01500086002", nationalId: "29001010108699", paymentStatus: "not_required"});

    await deleteAndFire("d860b");
    const untouched = ["d860y1", "d860y2", "r860-after-ts", "r860-after-iso", "r860-other-co", "r860-family-phone"];
    for (const id of untouched) {
      const d = await get(id);
      assert.equal(d.status, "pending", `${id} keeps its status`);
      assert.equal(d.delegateDeletedAt, undefined, `${id} is not marked`);
      assert.equal(d.needsReview, undefined, `${id} stays out of review`);
    }
    assert.equal((await get("d860y2")).autoApproveQueue, "pending", "Y's paid request stays queued");

    // --- C: a copy whose national ID is separators only never queries "":
    // open renewal requests (nationalId '' and phoneNumber '') stay as they are.
    await delRef("d860c").set({uid: "d860c", organizationUID: ORG, companyUID: CO860, status: "active",
      nationalityID: "-", nationalId: "\u200B", fullName: "مندوب وهمي", phoneNumber: "-"});
    await reqRef("r860-renew-unpaid").set({...base, requestType: "renewal", status: "pending",
      nationalId: "", phoneNumber: "", paymentStatus: "pending"});
    await reqRef("r860-renew-paid").set({...base, requestType: "renewal", status: "pending",
      nationalId: "", phoneNumber: "", paymentStatus: "paid"});
    await deleteAndFire("d860c");
    for (const id of ["r860-renew-unpaid", "r860-renew-paid"]) {
      const d = await get(id);
      assert.equal(d.status, "pending");
      assert.equal(d.delegateDeletedAt, undefined, `${id} is not marked`);
    }
  });
