/**
 * TAS-914: the update onDelegateLinkDeleted and the orphan-requests script
 * share, the live-copy predicate, and the orphan classification (pure).
 */
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {
  buildDeletedRequestUpdate, classifyOrphanRequest, orphanCategoryApplies,
} = require("../lib/deleted_request_update");
const {isLiveDelegateCopy} = require("../lib/delegate_identity");

const S = {now: "NOW", remove: "DEL"};
const M = {delegateDeletedAt: "NOW", delegateDeletedPath: null, delegateDeletedBy: "tas914_script"};

test("update: cancel, approved mark, paid open mark (same fields as the trigger)", () => {
  assert.deepEqual(buildDeletedRequestUpdate("cancel", {status: "pending"}, M, S), {
    ...M, status: "cancelled", statusReason: "delegate_deleted", cancelledReason: "delegate_deleted", updatedAt: "NOW",
  });
  assert.deepEqual(buildDeletedRequestUpdate("mark", {status: "approved"}, M, S), M);
  const paid = buildDeletedRequestUpdate("mark", {status: "pending", paymentStatus: "paid"}, M, S);
  assert.equal(paid.needsReview, true);
  assert.equal(paid.autoApproveBlocked, "delegate_deleted");
  assert.ok(paid.autoApproveBlockedText.length > 0);
  assert.equal(paid.autoApproveQueue, "DEL");
  assert.equal(paid.updatedAt, "NOW");
  assert.equal(paid.status, undefined, "status stays as it is");
});

test("live copy: identity and not deleted", () => {
  assert.equal(isLiveDelegateCopy({fullName: "x", status: "active"}), true);
  assert.equal(isLiveDelegateCopy({nationalityID: "29001010100001", status: "pending"}), true);
  assert.equal(isLiveDelegateCopy({status: "active"}), false, "ghost: no identity");
  assert.equal(isLiveDelegateCopy({fullName: "x", status: "deleted"}), false);
  assert.equal(isLiveDelegateCopy(null), false);
});

const C = (data, copies = []) => classifyOrphanRequest({data, docId: "req1", copies});
const LIVE = {fullName: "x", status: "active"};
const DEAD = {fullName: "x", status: "deleted"};

test("classify: orphans by owner field, approved of any type", () => {
  assert.deepEqual(C({requestType: "update_national_id", status: "pending", existingDelegateUid: "d1",
    paymentStatus: "not_required", nationalId: "1"}), {category: "orphan", owner: "d1", action: "cancel"});
  assert.deepEqual(C({requestType: "update_phone", status: "action_required", delegateUid: "d1",
    paymentStatus: "paid"}), {category: "orphan", owner: "d1", action: "mark"});
  // approved new_delegate: the approval makes the copies, so none = orphan
  assert.deepEqual(C({status: "approved"}), {category: "orphan", owner: "req1", action: "mark"});
  // an open delete_delegate is cancelled (it does not hold the identity)
  assert.deepEqual(C({requestType: "delete_delegate", status: "pending", existingDelegateUid: "d1"}),
      {category: "orphan", owner: "d1", action: "cancel"});
});

test("classify: never applied", () => {
  // pending new_delegate with no placeholder (company in no chain yet), paid or not
  assert.equal(C({status: "pending", paymentStatus: "paid"}).category, "info_new_delegate");
  assert.equal(C({requestType: "new_delegate", status: "action_required"}).category, "info_new_delegate");
  assert.equal(C({requestType: "new_delegate", status: "pending", existingDelegateUid: "d1"}).category,
      "info_new_delegate");
  assert.equal(C({requestType: "renewal", status: "pending", existingDelegateUid: "d1", paymentStatus: "paid"}).category,
      "info_renewal");
  assert.equal(C({requestType: "update_phone", status: "pending"}).category, "no_owner");
  assert.equal(C({requestType: "update_phone", status: "pending", delegateUid: "d1"}, [LIVE]).category,
      "has_live_copy");
  assert.equal(C({requestType: "update_phone", status: "cancelled", delegateUid: "d1"}).category, "not_open");
  assert.equal(C({requestType: "update_phone", status: "pending", delegateUid: "d1", delegateDeletedAt: 1}).category,
      "not_open");
  assert.equal(C({requestType: "delete_delegate", status: "approved", existingDelegateUid: "d1"}).category, "not_open");
});

test("classify: dead copies only, applied only with the flag", () => {
  const r = C({requestType: "update_phone", status: "pending", delegateUid: "d1"}, [DEAD, {status: "active"}]);
  assert.equal(r.category, "dead_copies_only");
  assert.equal(orphanCategoryApplies("dead_copies_only", false), false);
  assert.equal(orphanCategoryApplies("dead_copies_only", true), true);
  assert.equal(orphanCategoryApplies("orphan", false), true);
  for (const c of ["info_new_delegate", "info_renewal", "no_owner", "has_live_copy", "not_open"]) {
    assert.equal(orphanCategoryApplies(c, true), false, c);
  }
});
