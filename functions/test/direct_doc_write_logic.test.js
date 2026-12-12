// TAS-543: pure helpers of onDelegateDirectDocWrite.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const crypto = require("crypto");

const W = require("../lib/direct_doc_write_logic");
const L = require("../lib/doc_reupload_request_logic");

const dlg = (id) => `dlg_${crypto.createHash("sha256").update(id).digest("hex")}`;

test("classifyWriter: 3 kinds from the auth context", () => {
  assert.equal(W.classifyWriter("api_key", "d1", "d1"), "self");
  assert.equal(W.classifyWriter("api_key", dlg("d1"), "d1"), "self", "TAS-541 dlg_ uid is the delegate too");
  assert.equal(W.classifyWriter("api_key", "admin1", "d1"), "client_other");
  assert.equal(W.classifyWriter("api_key", "", "d1"), "client_other");
  assert.equal(W.classifyWriter("unknown", "d1", "d1"), "server", "Admin SDK writes come as unknown");
  assert.equal(W.classifyWriter("service_account", "sa@x", "d1"), "server");
  assert.equal(W.classifyWriter("system", "", "d1"), "server");
  assert.equal(W.classifyWriter("unauthenticated", "", "d1"), "server");
  assert.equal(W.classifyWriter(undefined, undefined, "d1"), "server");
});

test("directDocReviewMode: log by default, request / full only when set", () => {
  assert.equal(W.directDocReviewMode({}), "log");
  assert.equal(W.directDocReviewMode({DIRECT_DOC_REVIEW_MODE: "request"}), "request");
  assert.equal(W.directDocReviewMode({DIRECT_DOC_REVIEW_MODE: " FULL "}), "full");
  assert.equal(W.directDocReviewMode({DIRECT_DOC_REVIEW_MODE: "yes"}), "log");
});

const PHOTO = {documentKey: "personalPhoto", documentStatus: "approved", documentURL: "u/p1.jpg"};
const NID = {
  documentKey: "nationalityId", documentStatus: "approved",
  documentURL: "u/f1.jpg", secondaryURL: "u/b1.jpg", uploadedAt: "2026-01-01",
};

test("directPendingDocKeys: a new file written pending", () => {
  const after = [{...PHOTO, documentURL: "u/p2.jpg", documentStatus: "pending", uploadedAt: "2026-12-10"}, NID];
  assert.deepEqual(W.directPendingDocKeys([PHOTO, NID], after), ["personalPhoto"]);
  // a new entry that did not exist before
  assert.deepEqual(W.directPendingDocKeys([NID], [NID, {documentKey: "paymentReceipt", documentStatus: "pending",
    documentURL: "u/r.jpg"}]), ["paymentReceipt"]);
  // only the back side of the ID card
  assert.deepEqual(W.directPendingDocKeys([PHOTO, NID],
    [PHOTO, {...NID, secondaryURL: "u/b2.jpg", documentStatus: "pending"}]), ["nationalityId"]);
});

test("directPendingDocKeys ignores the review, the revert, unrelated writes", () => {
  const pending = {...PHOTO, documentURL: "u/p2.jpg", documentStatus: "pending"};
  // review: status only (pending -> approved)
  assert.deepEqual(W.directPendingDocKeys([pending], [{...pending, documentStatus: "approved", reviewedBy: "sa"}]), []);
  // the trigger's own revert: file back, approved
  assert.deepEqual(W.directPendingDocKeys([{...NID, documentURL: "u/f2.jpg", documentStatus: "pending"}], [NID]), []);
  // no change of the file (a pending doc that stays pending)
  assert.deepEqual(W.directPendingDocKeys([pending], [pending]), []);
  // a file change that is not pending (privileged upload = approved)
  assert.deepEqual(W.directPendingDocKeys([PHOTO], [{...PHOTO, documentURL: "u/p3.jpg"}]), []);
  assert.deepEqual(W.directPendingDocKeys(undefined, "x"), []);
});

test("directWriteEligible: active, or pending for the supervisor's ID card only", () => {
  assert.equal(W.directWriteEligible({status: "active"}), true);
  assert.equal(W.directWriteEligible({status: "pending", statusReason: "supervisor_id_reupload"}), true);
  assert.equal(W.directWriteEligible({status: "pending"}), false, "registration");
  assert.equal(W.directWriteEligible({status: "suspended"}), false);
});

test("idChanged / idRevertPatch: only the 4 fields and the nationalityId entry go back", () => {
  const before = {nationalIdFrontUrl: "u/f1.jpg", nationalIdBackUrl: "u/b1.jpg", documents: [PHOTO, NID]};
  const newNid = {...NID, documentURL: "u/f2.jpg", documentStatus: "pending", uploadedAt: "2026-12-10"};
  const after = {
    nationalIdFrontUrl: "u/f2.jpg", nationalIdFrontPath: "delegate_documents/d1/f2.jpg",
    nationalIdBackUrl: "u/b1.jpg", documents: [PHOTO, newNid],
  };
  assert.equal(W.idChanged(before, after), true);
  assert.equal(W.idChanged(before, {...before, profileImageUrl: "x"}), false);
  // a photo changed on the copy meanwhile stays
  const current = {...after, documents: [{...PHOTO, documentURL: "u/p9.jpg"}, newNid]};
  const patch = W.idRevertPatch(current, before);
  assert.deepEqual(patch.top, {
    nationalIdFrontUrl: "u/f1.jpg", nationalIdFrontPath: null, nationalIdBackUrl: "u/b1.jpg", nationalIdBackPath: null,
  });
  assert.deepEqual(patch.documents, [{...PHOTO, documentURL: "u/p9.jpg"}, NID]);
  // no card before: the entry is removed
  assert.deepEqual(W.idRevertPatch(current, {documents: [PHOTO]}).documents, [{...PHOTO, documentURL: "u/p9.jpg"}]);
  // key order does not matter for the snapshot
  assert.equal(W.idSnapshot({documents: [{documentStatus: "a", documentKey: "nationalityId"}]}),
    W.idSnapshot({documents: [{documentKey: "nationalityId", documentStatus: "a"}]}));
});

test("proposedIdFields + applyProposedId: the new card, applied only on approval", () => {
  const after = {
    nationalIdFrontUrl: "u/f2.jpg", nationalIdFrontPath: "p/f2.jpg", nationalIdBackUrl: "",
    documents: [{...NID, documentURL: "u/f2.jpg", documentStatus: "pending"}],
  };
  const req = {docKeys: ["nationalityId"], ...W.proposedIdFields(after)};
  assert.equal(req.proposedNationalIdFrontUrl, "u/f2.jpg");
  assert.equal(req.proposedNationalIdBackUrl, undefined, "empty values are not proposed");
  assert.equal(L.hasProposedId(req), true);
  const applied = L.applyProposedId([PHOTO, NID], req, "sa", "2026-12-10T00:00:00Z");
  const e = applied.documents.find((d) => d.documentKey === "nationalityId");
  assert.equal(e.documentURL, "u/f2.jpg");
  assert.equal(e.documentStatus, "approved");
  assert.equal(e.reviewedBy, "sa");
  assert.deepEqual(applied.top, {
    nationalIdFrontUrl: "u/f2.jpg", nationalIdFrontPath: "p/f2.jpg", nationalIdBackUrl: null, nationalIdBackPath: null,
  });
  assert.equal(L.applyProposedId([NID], {docKeys: ["nationalityId"]}, "sa", "t"), null);
});

test("docTypesFor / cardFieldsFromAfter / uploaderRoleOf", () => {
  const before = {nationalIdBackUrl: "b1", documents: [NID]};
  const after = {nationalIdBackUrl: "b2", documents: [{...NID, secondaryURL: "b2"}]};
  assert.deepEqual(W.docTypesFor(["nationalityId", "personalPhoto"], before, after), ["nationalIdBack", "personalPhoto"]);
  assert.deepEqual(W.cardFieldsFromAfter({profileImageUrl: "p", profileImagePath: "pp", receiptImageUrl: "r"},
    ["personalPhoto"]), {profileImageUrl: "p", profileImagePath: "pp"});
  assert.equal(W.uploaderRoleOf("self", "admin"), "delegate");
  assert.equal(W.uploaderRoleOf("client_other", "company-admin"), "admin");
  assert.equal(W.uploaderRoleOf("client_other", "organization_admin"), "orgAdmin");
  assert.equal(W.uploaderRoleOf("client_other", "marketing_promotion"), "marketing");
  assert.equal(W.uploaderRoleOf("client_other", "supervisor"), "supervisor");
});

test("alert texts name the real writer (Grok 10 Dec, minor 1)", () => {
  const self = L.docReuploadAlertText({kind: "new", delegateName: "Ali", docKeys: ["personalPhoto"],
    supervisorName: "", uploaderRole: "delegate"});
  assert.match(self.body, /المندوب Ali غيّر الصورة الشخصية بنفسه/);
  const admin = L.docReuploadAlertText({kind: "new", delegateName: "Ali", docKeys: ["nationalityId"],
    supervisorName: "Mona", uploaderRole: "admin"});
  assert.match(admin.body, /أدمن الشركة Mona غيّر البطاقة للمندوب Ali/);
  const sup = L.docReuploadAlertText({kind: "new", delegateName: "Ali", docKeys: ["nationalityId"],
    supervisorName: "Sami"});
  assert.match(sup.body, /^المشرف Sami/);
  const rejSelf = L.docReuploadRejectedAlertText({delegateName: "Ali", docKeys: ["personalPhoto"], reason: "x",
    audience: "delegate"});
  assert.doesNotMatch(rejSelf.body, /يرجع يشتغل/, "an active delegate is not told it stopped working");
});

// TAS-543 (Mohamed, 12 Dec 2026, decision 6-b): production runs in `request`
// like tashil-dev. `full` (ID card revert) stays off everywhere until decided.
test("both projects' env files run onDelegateDirectDocWrite in request mode", () => {
  const fs = require("node:fs");
  const path = require("node:path");
  const env = (file) => {
    const out = {};
    for (const line of fs.readFileSync(path.join(__dirname, "..", file), "utf8").split("\n")) {
      const m = line.match(/^([A-Z_]+)=(.*)$/);
      if (m) out[m[1]] = m[2].trim();
    }
    return out;
  };
  assert.equal(W.directDocReviewMode(env(".env.tashil-dev")), "request");
  assert.equal(W.directDocReviewMode(env(".env.practice-firebase-72df1")), "request");
  assert.equal(env(".env").DIRECT_DOC_REVIEW_MODE, undefined, "shared .env must not set it for every project");
});
