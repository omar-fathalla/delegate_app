// TAS-534: pure helpers of the doc_reupload request.
const {test} = require("node:test");
const assert = require("node:assert/strict");

const L = require("../lib/doc_reupload_request_logic");
const S = require("../lib/supervisor_delegate_doc_reupload_logic");

const id = (st) => ({documentKey: "nationalityId", documentStatus: st});
const photo = (st) => ({documentKey: "personalPhoto", documentStatus: st});

test("addDocKey maps ID front/back to one key and keeps order", () => {
  assert.deepEqual(L.addDocKey([], "nationalIdFront"), ["nationalityId"]);
  assert.deepEqual(L.addDocKey(["nationalityId"], "nationalIdBack"), ["nationalityId"]);
  assert.deepEqual(L.addDocKey(["nationalityId"], "personalPhoto"), ["nationalityId", "personalPhoto"]);
  assert.deepEqual(L.addDocKey(undefined, "paymentReceipt"), ["paymentReceipt"]);
});

test("docReuploadOutcome: pending while any key is pending, rejected beats approved", () => {
  assert.equal(L.docReuploadOutcome([id("pending"), photo("approved")], ["nationalityId", "personalPhoto"]), "pending");
  assert.equal(L.docReuploadOutcome([id("approved"), photo("approved")], ["nationalityId", "personalPhoto"]), "approved");
  assert.equal(L.docReuploadOutcome([id("rejected"), photo("approved")], ["nationalityId", "personalPhoto"]), "rejected");
  // A key of another document that is pending does not keep this request open.
  assert.equal(L.docReuploadOutcome([id("approved"), photo("pending")], ["nationalityId"]), "approved");
});

test("pendingDocKeys lists only the request's pending keys", () => {
  assert.deepEqual(L.pendingDocKeys([id("pending"), photo("pending")], ["nationalityId"]), ["nationalityId"]);
  assert.deepEqual(L.pendingDocKeys([id("approved")], ["nationalityId"]), []);
});

test("alert id: per request, recipient and kind (a later request alerts again)", () => {
  assert.equal(L.docReuploadAlertId("r1", "sa", "new"), "doc_reupload_r1_sa");
  assert.equal(L.docReuploadAlertId("r1", "sa", "reminder"), "doc_reupload_reminder_r1_sa");
  assert.notEqual(L.docReuploadAlertId("r1", "sa", "new"), L.docReuploadAlertId("r2", "sa", "new"));
  assert.notEqual(L.docReuploadAlertId("r1", "sa", "new"), L.docReuploadAlertId("r1", "ts", "new"));
});

test("alert text names the delegate and the documents, never a phone or ID number", () => {
  const t = L.docReuploadAlertText({kind: "new", delegateName: "أحمد", docKeys: ["nationalityId"], supervisorName: "سامي"});
  assert.match(t.body, /أحمد/);
  assert.match(t.body, /البطاقة/);
  assert.doesNotMatch(t.body, /\d{6,}/);
  const r = L.docReuploadAlertText({kind: "reminder", delegateName: "أحمد", docKeys: ["personalPhoto"], supervisorName: ""});
  assert.match(r.title, /تذكير/);
});

test("docReuploadOverdue: 24 hours (user decision 2026-11-29), once", () => {
  const now = Date.parse("2026-11-30T12:00:00Z");
  const base = {requestType: "doc_reupload", status: "pending"};
  assert.equal(L.DOC_REUPLOAD_SLA_MS, 24 * 3600 * 1000);
  assert.equal(L.docReuploadOverdue({...base, createdAt: "2026-11-29T11:59:00Z"}, now), true);
  assert.equal(L.docReuploadOverdue({...base, createdAt: "2026-11-29T12:30:00Z"}, now), false);
  assert.equal(L.docReuploadOverdue({...base, createdAt: "2026-11-28T00:00:00Z", reminderSentAt: "x"}, now), false);
  assert.equal(L.docReuploadOverdue({...base, status: "approved", createdAt: "2026-11-28T00:00:00Z"}, now), false);
  assert.equal(L.docReuploadOverdue({requestType: "new_delegate", status: "pending", createdAt: "2026-11-01"}, now), false);
  assert.equal(L.docReuploadOverdue({...base, createdAt: "garbage"}, now), false);
});

test("supervisor may replace the ID card again while the delegate waits for that review (decision 2)", () => {
  const sup = {uid: "s", role: "supervisor", organizationUID: "o1", companyUID: "c1"};
  const t = {delegateUid: "d1", organizationUID: "o1", companyUID: "c1", status: "pending",
    statusReason: "supervisor_id_reupload"};
  assert.deepEqual(S.decideSupervisorDocReupload(sup, t, "nationalIdBack"), {ok: true});
  assert.deepEqual(S.decideSupervisorDocReupload(sup, t, "nationalIdFront"), {ok: true});
  // Photo and receipt still need an active delegate.
  assert.equal(S.decideSupervisorDocReupload(sup, t, "personalPhoto").ok, false);
  // A pending delegate for another reason (new, unpaid) stays out of reach.
  assert.equal(S.decideSupervisorDocReupload(sup, {...t, statusReason: ""}, "nationalIdFront").ok, false);
  // Old callers that pass no docType keep the old rule.
  assert.equal(S.decideSupervisorDocReupload(sup, t).ok, false);
});
