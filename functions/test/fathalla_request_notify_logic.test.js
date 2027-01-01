/** TAS-1191: which change is a decision, and what the supervisor reads. */
const test = require("node:test");
const assert = require("node:assert/strict");
const {fathallaDecision, fathallaRequestNotification, baseChainMove} = require("../lib/fathalla_request_notify_logic");

const at = (ms) => ({toMillis: () => ms});
const IDS = {orgId: "base", companyId: "co1", requestId: "r1"};
const pending = {status: "pending", actionType: "create", requestedBy: "sup", targetDelegateName: "أحمد علي"};
const decide = (extra, before = pending) =>
  fathallaRequestNotification(IDS, before, {...pending, reviewedAt: at(5), ...extra});

test("only a move out of an open request to a decision counts", () => {
  const d = (a, b) => fathallaDecision({status: a}, {status: b});
  assert.equal(d("pending", "approved"), "approved");
  assert.equal(d("pending", "rejected"), "rejected");
  assert.equal(d("pending", "action_required"), "action_required");
  assert.equal(d("action_required", "rejected"), "rejected");
  assert.equal(d("action_required", "action_required"), null, "an edit of the same state");
  assert.equal(d("action_required", "pending"), null, "the supervisor sent it again");
  assert.equal(d("pending", "cancelled"), null, "the supervisor cancelled it");
  assert.equal(d("approved", "rejected"), null);
  assert.equal(fathallaDecision(undefined, {status: "approved"}), null);
});

test("approved: to the one who sent it, with the action and the name", () => {
  const n = decide({status: "approved", rejectionReason: "old reason"});
  assert.equal(n.id, "fathalla_req_r1_approved_5");
  assert.deepEqual(n.doc, {
    delegateUid: "sup", organizationUID: "base", organizationId: "base", companyUID: "co1", companyId: "co1",
    title: "فتح الله وافقت على طلبك", body: "طلب إضافة المندوب «أحمد علي» اتوافق عليه.",
    type: "fathalla_request_approved", requestId: "r1", isRead: false, createdBy: "system",
  });
});

test("rejected and sent back carry the reason", () => {
  assert.equal(decide({status: "rejected", actionType: "delete", rejectionReason: " عليه عهدة "}).doc.body,
    "طلب حذف المندوب «أحمد علي» اترفض: عليه عهدة");
  const back = decide({status: "action_required", review: {documents: [
    {documentKey: "a", status: "rejected", reason: "الصورة مش واضحة"},
    {documentKey: "b", status: "rejected", reason: "الصورة مش واضحة"},
    {documentKey: "c", status: "approved", reason: "x"},
  ]}});
  assert.equal(back.doc.type, "fathalla_request_changes");
  assert.equal(back.doc.body, "طلب إضافة المندوب «أحمد علي» محتاج تعديل: الصورة مش واضحة");
});

test("sent back twice: two notifications; an unknown action still reads well", () => {
  const a = decide({status: "action_required"});
  const b = decide({status: "action_required", updatedAt: at(9)});
  assert.notEqual(a.id, b.id);
  assert.equal(decide({status: "approved", actionType: "zzz", targetDelegateName: ""}).doc.body,
    "طلب المندوب اتوافق عليه.");
});

test("only an approved create or delete moves the delegate", () => {
  const move = (actionType, status, targetDelegateId = "d1") => {
    const req = {...pending, actionType, targetDelegateId};
    return baseChainMove(req, {...req, status});
  };
  assert.deepEqual(move("delete", "approved"), {uid: "d1", joined: false});
  assert.deepEqual(move("create", "approved"), {uid: "d1", joined: true});
  assert.equal(move("delete", "rejected"), null);
  assert.equal(move("create", "action_required"), null);
  assert.equal(move("update", "approved"), null);
  assert.equal(move("create", "approved", ""), null);
});

test("no requester: nothing to send", () => {
  assert.equal(decide({status: "approved", requestedBy: ""}), null);
});
