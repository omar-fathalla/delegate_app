// TAS-336: pure checks of approveDelegateDocuments (mirror of firestore.rules).
const {test} = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/approve_delegate_documents_logic");

const req = (over = {}) => ({
  status: "pending",
  requestType: "new_delegate",
  supervisorUid: "sup",
  companyUID: "c1",
  organizationUID: "o1",
  organizationUIDs: ["o1", "o2"],
  profileImageUrl: "p0",
  nationalIdFrontUrl: "f0",
  nationalIdBackUrl: "b0",
  receiptImageUrl: "r0",
  orgCompanyCheck: "ok",
  ...over,
});

const pend = (key, url, extra = {}) => ({documentKey: key, documentStatus: "pending", documentURL: url, ...extra});
const doc = (docs, over = {}) => ({status: "pending", companyUID: "c1", organizationUID: "o1", documents: docs, ...over});

test("role comes from claims only", () => {
  assert.equal(L.approverRoleFromClaims({role: "super-admin"}), "super_admin");
  assert.equal(L.approverRoleFromClaims({role: "Super_Admin "}), "super_admin");
  assert.equal(L.approverRoleFromClaims({role: "technical_support"}), "tech_support");
  assert.equal(L.approverRoleFromClaims({role: "techSupport"}), "tech_support");
  assert.equal(L.approverRoleFromClaims({role: "supervisor"}), null);
  assert.equal(L.approverRoleFromClaims({role: "organization-admin"}), null);
  assert.equal(L.approverRoleFromClaims({}), null);
  assert.equal(L.approverRoleFromClaims(null), null);
});

test("parseInput validates request id and targets", () => {
  assert.equal(L.parseInput({}).ok, false);
  assert.equal(L.parseInput({requestId: "a/b", organizationUIDs: ["o1"]}).ok, false);
  assert.equal(L.parseInput({requestId: "r1", organizationUIDs: []}).ok, false);
  assert.equal(L.parseInput({requestId: "r1", organizationUIDs: ["o/1"]}).ok, false);
  // TAS-446: up to 100 targets (no chain cap in the app any more).
  assert.equal(L.parseInput({requestId: "r1", organizationUIDs: new Array(101).fill("o")}).ok, false);
  assert.equal(L.parseInput({requestId: "r1", organizationUIDs: Array.from({length: 100}, (_, i) => `o${i}`)}).ok, true);
  const ok = L.parseInput({requestId: " r1 ", organizationUIDs: ["o1", "o1", "o2"], reviewerName: "TS"});
  assert.deepEqual(ok, {ok: true, value: {requestId: "r1", organizationUIDs: ["o1", "o2"], reviewerName: "TS"}});
});

test("checkRequest mirrors techRequestReviewOk / payment / org check", () => {
  assert.deepEqual(L.checkRequest("tech_support", "ts", "r1", req()), {ok: true});
  assert.equal(L.checkRequest("tech_support", "ts", "r1", req({status: "approved"})).reason, "request_not_pending");
  assert.equal(L.checkRequest("tech_support", "ts", "r1", req({status: "Pending"})).reason, "request_not_pending");
  assert.equal(L.checkRequest("tech_support", "sup", "r1", req()).reason, "own_request");
  assert.equal(L.checkRequest("tech_support", "ts", "r1", req({createdBy: "ts"})).reason, "own_request");
  // Super-admin is not bound by the own-request rule for supervisorUid.
  assert.deepEqual(L.checkRequest("super_admin", "sup", "r1", req()), {ok: true});
  // Nobody approves their own delegate doc.
  assert.equal(L.checkRequest("super_admin", "r1", "r1", req()).reason, "own_request");
  assert.equal(L.checkRequest("tech_support", "ts", "r1", req({requestType: "renewal"})).reason, "unsupported_request_type");
  assert.equal(L.checkRequest("tech_support", "ts", "r1",
    req({paymentMethod: "paymob", paymentStatus: "pending"})).reason, "payment_not_settled");
  assert.deepEqual(L.checkRequest("tech_support", "ts", "r1",
    req({paymentMethod: "paymob", paymentStatus: "paid"})), {ok: true});
  assert.equal(L.checkRequest("tech_support", "ts", "r1", req({orgCompanyCheck: "failed"})).reason,
    "org_company_check_not_ok");
  assert.equal(L.checkRequest("tech_support", "ts", "r1",
    req({requestType: "add_organization"})).reason, "no_bound_delegate");
  assert.deepEqual(L.checkRequest("tech_support", "ts", "r1",
    req({requestType: "add_organization", existingDelegateUid: "d9"})), {ok: true});
});

test("TAS-722: not_required never settles a new_delegate; old add_organization keeps working", () => {
  for (const m of ["paymob", "company_deduction", "free_chain"]) {
    const r = req({paymentMethod: m, paymentStatus: "not_required"});
    for (const role of ["tech_support", "super_admin"]) {
      assert.equal(L.checkRequest(role, "ts", "r1", r).ok, false, `${m} ${role}`);
    }
    assert.equal(L.checkRequestState("r1", r).ok, false, m);
  }
  assert.equal(L.checkRequest("super_admin", "ts", "r1",
    req({paymentMethod: "company_deduction", paymentStatus: "not_required"})).reason, "company_deduction_needs_decision");
  assert.equal(L.checkRequestState("r1",
    req({paymentMethod: "paymob", paymentStatus: "not_required"})).reason, "payment_not_settled");
  // waived still settles; add_organization from a pre-TAS-700 app is not a payment request.
  assert.deepEqual(L.checkRequestState("r1", req({paymentMethod: "paymob", paymentStatus: "waived"})), {ok: true});
  assert.deepEqual(L.checkRequest("tech_support", "ts", "r1", req({requestType: "add_organization",
    existingDelegateUid: "d9", paymentMethod: "free_promotion", paymentStatus: "not_required"})), {ok: true});
});

test("TAS-722 (Grok review 3): the server reads requestType like the rules, no trim, no '' default", () => {
  assert.equal(L.requestTypeOf({}), "new_delegate");
  assert.equal(L.requestTypeOf({requestType: "renewal"}), "renewal");
  for (const t of ["", " ", " new_delegate", "New_Delegate", 1, null]) {
    assert.equal(L.requestTypeOf({requestType: t}), typeof t === "string" ? t : "", String(t));
    const r = req({requestType: t, paymentMethod: "", paymentStatus: "pending"});
    assert.equal(L.checkRequestState("r1", r).reason, "unsupported_request_type", String(t));
    assert.equal(L.checkRequest("tech_support", "ts", "r1", r).reason, "unsupported_request_type", String(t));
  }
  // A legacy request with no requestType and no method is still a new_delegate.
  const legacy = req({paymentMethod: ""});
  delete legacy.requestType;
  assert.deepEqual(L.checkRequestState("r1", legacy), {ok: true});
});

test("orgAllowed mirrors techReqOk", () => {
  assert.equal(L.orgAllowed("o1", req(), ""), true);
  assert.equal(L.orgAllowed("o2", req(), ""), true);
  assert.equal(L.orgAllowed("o3", req(), ""), false);
  assert.equal(L.orgAllowed("o3", req(), "o3"), true);
  const addOrg = req({requestType: "add_organization", existingDelegateUid: "d9"});
  assert.equal(L.orgAllowed("o2", addOrg, "o2"), false);
});

test("planActivation flips 8 pending entries with request URLs", () => {
  const urls = L.requestUrlMap(req());
  const docs = [
    pend("personalPhoto", "p0"), pend("nationalityId", "f0", {secondaryURL: "b0"}),
    pend("paymentReceipt", "r0"), pend("electronicPaymentReceipt", "r0"),
    pend("electronic_payment_receipt", "r0"), pend("personalPhoto", "p0"),
    pend("paymentReceipt", "r0"), {documentKey: "x", documentStatus: "notUploaded", documentURL: ""},
  ];
  const r = L.planActivation("o1", "c1", "r1", doc(docs), urls, "TS", "t");
  assert.equal(r.ok, true);
  assert.equal(r.flipped, 7);
  assert.equal(r.update.status, "active");
  assert.equal(r.update.approvedRequestId, "r1");
  assert.equal(r.update.documents.length, 8);
  assert.deepEqual(r.update.documents[0],
    {documentKey: "personalPhoto", documentStatus: "approved", documentURL: "p0", reviewedBy: "TS", reviewedAt: "t"});
  assert.equal(r.update.documents[7].documentStatus, "notUploaded");
});

test("planActivation denies what the rules deny", () => {
  const urls = L.requestUrlMap(req());
  const ok = [pend("personalPhoto", "p0")];
  // TAS-446: active from another request, rejected and inactive are denied.
  assert.equal(L.planActivation("o1", "c1", "r1", doc(ok, {status: "active"}), urls, "", "t").reason,
    "delegate_active_other_request");
  assert.equal(L.planActivation("o1", "c1", "r1", doc(ok, {status: "active", approvedRequestId: "r2"}), urls, "", "t").reason,
    "delegate_active_other_request");
  assert.equal(L.planActivation("o1", "c1", "r1", doc(ok, {status: "rejected"}), urls, "", "t").reason, "delegate_not_pending");
  assert.equal(L.planActivation("o1", "c1", "r1", doc(ok, {status: "inactive"}), urls, "", "t").reason, "delegate_not_pending");
  assert.equal(L.planActivation("o1", "c1", "r1",
    doc(ok, {status: "active", approvedRequestId: "r1", statusReason: "delete"}), urls, "", "t").reason,
  "delegate_marked_for_delete");
  assert.equal(L.planActivation("o1", "c1", "r1", doc(ok, {statusReason: "delete"}), urls, "", "t").reason,
    "delegate_marked_for_delete");
  assert.equal(L.planActivation("o1", "c1", "r1", doc(ok, {companyUID: "c2"}), urls, "", "t").reason,
    "delegate_out_of_scope");
  assert.equal(L.planActivation("o2", "c1", "r1", doc(ok), urls, "", "t").reason, "delegate_out_of_scope");
  assert.equal(L.planActivation("o1", "c1", "r1", doc(new Array(9).fill(pend("personalPhoto", "p0"))), urls, "", "t").reason,
    "too_many_documents");
  assert.equal(L.planActivation("o1", "c1", "r1", doc([pend("personalPhoto", "other")]), urls, "", "t").reason,
    "document_url_mismatch");
  assert.equal(L.planActivation("o1", "c1", "r1", doc([pend("nationalityId", "f0", {secondaryURL: "x"})]), urls, "", "t").reason,
    "document_url_mismatch");
  assert.equal(L.planActivation("o1", "c1", "r1", doc([pend("criminalRecord", "q")]), urls, "", "t").reason,
    "document_url_mismatch");
  assert.equal(L.planActivation("o1", "c1", "r1", doc([pend("#nidBack", "b0")]), urls, "", "t").reason,
    "document_url_mismatch");
  // Title-case 'Pending' status is accepted like the rules' techSignup.
  assert.equal(L.planActivation("o1", "c1", "r1", doc(ok, {status: "Pending"}), urls, "", "t").ok, true);
});

test("alreadyApplied only when request approved and every doc bound", () => {
  const act = {status: "active", approvedRequestId: "r1"};
  assert.equal(L.alreadyApplied("r1", req({status: "approved"}), [act, act]), true);
  assert.equal(L.alreadyApplied("r1", req(), [act]), false);
  assert.equal(L.alreadyApplied("r1", req({status: "approved"}), [act, null]), false);
  assert.equal(L.alreadyApplied("r1", req({status: "approved"}), [{status: "active", approvedRequestId: "r2"}]), false);
});

test("TAS-446: doc already active from this request is skipped, not failed", () => {
  const urls = L.requestUrlMap(req());
  const d = doc([pend("personalPhoto", "p0")], {status: "active", approvedRequestId: "r1"});
  assert.deepEqual(L.planActivation("o1", "c1", "r1", d, urls, "", "t"), {ok: true, skip: true});
  // Same request id but another chain / company: not this target.
  assert.equal(L.planActivation("o2", "c1", "r1", d, urls, "", "t").reason, "delegate_active_other_request");
});

test("TAS-446: a request path must be on the entry (missing path is denied)", () => {
  const withPaths = req({profileImagePath: "delegates/r1/p.jpg", nationalIdFrontPath: "delegates/r1/f.jpg",
    nationalIdBackPath: "delegates/r1/b.jpg"});
  const urls = L.requestUrlMap(withPaths);
  const plan = (e) => L.planActivation("o1", "c1", "r1", doc([e]), urls, "", "t");
  assert.equal(plan(pend("personalPhoto", "p0")).reason, "document_url_mismatch");
  assert.equal(plan(pend("personalPhoto", "p0", {documentPath: "delegates/x/p.jpg"})).reason, "document_url_mismatch");
  assert.equal(plan(pend("personalPhoto", "p0", {documentPath: "delegates/r1/p.jpg"})).ok, true);
  assert.equal(plan(pend("nationalityId", "f0", {secondaryURL: "b0", documentPath: "delegates/r1/f.jpg"})).reason,
    "document_url_mismatch");
  assert.equal(plan(pend("nationalityId", "f0",
    {secondaryURL: "b0", documentPath: "delegates/r1/f.jpg", secondaryPath: "delegates/r1/b.jpg"})).ok, true);
  // A request without paths: the entry may have none or '' only.
  const noPath = L.requestUrlMap(req());
  const plan0 = (e) => L.planActivation("o1", "c1", "r1", doc([e]), noPath, "", "t");
  assert.equal(plan0(pend("personalPhoto", "p0")).ok, true);
  assert.equal(plan0(pend("personalPhoto", "p0", {documentPath: ""})).ok, true);
  assert.equal(plan0(pend("personalPhoto", "p0", {documentPath: "delegates/x/p.jpg"})).reason, "document_url_mismatch");
});

test("TAS-446: non-pending entries with a URL or path are bound too", () => {
  const urls = L.requestUrlMap(req());
  const plan = (e) => L.planActivation("o1", "c1", "r1", doc([pend("personalPhoto", "p0"), e]), urls, "", "t");
  assert.equal(plan({documentKey: "personalPhoto", documentStatus: "rejected", documentURL: "foreign"}).reason,
    "document_url_mismatch");
  assert.equal(plan({documentKey: "criminalRecord", documentStatus: "rejected", documentURL: "z"}).reason,
    "document_url_mismatch");
  assert.equal(plan({documentKey: "x", documentStatus: "notUploaded", documentPath: "delegates/x/a.jpg"}).reason,
    "document_url_mismatch");
  // Bound, empty, or already approved entries pass unchanged.
  assert.equal(plan({documentKey: "personalPhoto", documentStatus: "rejected", documentURL: "p0"}).ok, true);
  assert.equal(plan({documentKey: "criminalRecord", documentStatus: "notUploaded", documentURL: ""}).ok, true);
  const r = plan({documentKey: "x", documentStatus: "approved", documentURL: "old"});
  assert.equal(r.ok, true);
  assert.equal(r.update.documents[1].documentURL, "old");
});

test("TAS-446: boundProfileFields writes identity, URLs and paths from the request", () => {
  const r = req({fullName: "Fake Name", phoneNumber: "01500000000", nationalId: "29001010100001",
    profileImagePath: "delegates/r1/p.jpg", receiptImagePath: ""});
  const urls = L.requestUrlMap(r);
  const placeholder = {fullName: "Other", nationalId: "1", profileImageUrl: "foreign", photoURL: "foreign",
    profileImagePath: "delegates/x/p.jpg", nationalIdFrontPath: "delegates/x/f.jpg"};
  const b = L.boundProfileFields(r, "29001010100001", placeholder, urls);
  assert.deepEqual(b.set, {
    fullName: "Fake Name", phoneNumber: "01500000000", nationalId: "29001010100001", nationalityID: "29001010100001",
    profileImageUrl: "p0", nationalIdFrontUrl: "f0", nationalIdBackUrl: "b0", photoURL: "p0",
    profileImagePath: "delegates/r1/p.jpg",
  });
  // A path the request does not have is removed from the doc.
  assert.deepEqual(b.del, ["nationalIdFrontPath"]);
  // Older request without identity fields keeps the doc's.
  const old = L.boundProfileFields(req(), "", {}, L.requestUrlMap(req()));
  assert.equal(old.set.fullName, undefined);
  assert.equal(old.set.nationalId, undefined);
  assert.deepEqual(old.del, []);
});

test("TAS-446: liveNationalId prefers an active doc, then any, then the request", () => {
  assert.equal(L.liveNationalId([{status: "pending", nationalId: "2"}, {status: "active", nationalId: "3"}], "1"), "3");
  assert.equal(L.liveNationalId([{status: "pending", nationalityID: "2"}], "1"), "2");
  assert.equal(L.liveNationalId([{status: "active", nationalId: ""}], " 1 "), "1");
  assert.equal(L.liveNationalId([], ""), "");
});

test("TAS-446: clear Arabic reasons", () => {
  assert.match(L.reasonMessage("delegate_not_pending"), /السوبر أدمن/);
  assert.match(L.reasonMessage("delegate_active_other_request"), /طلب آخر/);
  assert.match(L.reasonMessage("not_approver"), /صلاحية حسابك/);
});

test("TAS-446: subscriptionBound (new_delegate mirror is this request)", () => {
  const r = req({fee: 150});
  assert.equal(L.subscriptionBound("r1", r, {}), true);
  assert.equal(L.subscriptionBound("r1", r, {subscription: {registrationRequestId: "r1", amountDue: 1}}), true);
  assert.equal(L.subscriptionBound("r1", r, {subscription: {registrationRequestId: "r2", amountDue: 150}}), false);
  assert.equal(L.subscriptionBound("r1", r, {subscription: {amountDue: 150}}), false);
  // add_organization copies the existing subscription: not bound here.
  assert.equal(L.subscriptionBound("r1", req({requestType: "add_organization", fee: 150}),
    {subscription: {registrationRequestId: "old", amountDue: 1}}), true);
});

test("TAS-446: subscriptionAmountFix writes the request fee when it changed (cents)", () => {
  const sub = (amountDue) => ({subscription: {registrationRequestId: "r1", amountDue}});
  assert.equal(L.subscriptionAmountFix(req({fee: 83.33}), sub(83.33)), null);
  assert.equal(L.subscriptionAmountFix(req({fee: 83.33}), sub(83.330000001)), null);
  // Re-quoted after registration (Paymob): no refusal, the fee is written.
  assert.equal(L.subscriptionAmountFix(req({fee: 175}), sub(150)), 175);
  assert.equal(L.subscriptionAmountFix(req({fee: 150}), sub("150")), 150);
  assert.equal(L.subscriptionAmountFix(req({fee: 150}), {}), null);
  assert.equal(L.subscriptionAmountFix(req({requestType: "add_organization", fee: 150}), sub(1)), null);
});

test("TAS-491: add_organization target active by autoLink is stamped, not refused", () => {
  const urls = L.requestUrlMap(req());
  const add = {addOrganization: true};
  const auto = doc([pend("personalPhoto", "p0")], {status: "active", autoLinked: true});
  const stamp = {ok: true, stamp: {approvedRequestId: "r1", reviewedBy: "TS", reviewedAt: "t"}};
  assert.deepEqual(L.planActivation("o1", "c1", "r1", auto, urls, "TS", "t", add), stamp);
  // approvedRequestId copied from the source chain by autoLink: stamped too.
  assert.deepEqual(L.planActivation("o1", "c1", "r1", {...auto, approvedRequestId: "old-registration"}, urls, "TS", "t", add), stamp);
  // Not autoLinked from another request, another chain, a string flag: refused.
  assert.equal(L.planActivation("o1", "c1", "r1", doc([], {status: "active", approvedRequestId: "r9"}), urls, "", "t", add).reason,
    "delegate_active_other_request");
  assert.equal(L.planActivation("o2", "c1", "r1", auto, urls, "", "t", add).reason, "delegate_active_other_request");
  assert.equal(L.planActivation("o1", "c1", "r1", {...auto, autoLinked: "true"}, urls, "", "t", add).reason,
    "delegate_active_other_request");
  // new_delegate (the default): an autoLinked active doc is refused.
  assert.equal(L.planActivation("o1", "c1", "r1", auto, urls, "", "t").reason, "delegate_active_other_request");
});

test("TAS-491: the stamp does not start an autoLink reconcile", () => {
  const AL = require("../lib/company_chain_autolink_logic");
  const before = {status: "active", companyUID: "c1", autoLinked: true, subscription: {periodCode: "2026-11"}};
  const after = {...before, approvedRequestId: "r1", reviewedBy: "TS", reviewedAt: "t"};
  assert.equal(AL.delegateWriteNeedsReconcile(before, after), false);
});

test("TAS-492: requestChains comes from the request, add_organization = organizationUID only", () => {
  assert.deepEqual(L.requestChains(req({organizationUIDs: ["o1", "o2", " ", "o2", "a/b"]})), ["o1", "o2"]);
  assert.deepEqual(L.requestChains(req({organizationUID: "", organizationUIDs: ["o2"]})), ["o2"]);
  assert.deepEqual(L.requestChains(req({requestType: "add_organization", organizationUIDs: ["o1", "o9"]})), ["o1"]);
  assert.deepEqual(L.requestChains({}), []);
});

test("TAS-492: requestChainName by index, then organizationName, then the id", () => {
  const r = req({organizationName: "اسم 1", organizationNames: ["", "اسم 2"]});
  assert.equal(L.requestChainName(r, "o2"), "اسم 2");
  assert.equal(L.requestChainName(r, "o1"), "اسم 1");
  assert.equal(L.requestChainName(r, "o9"), "o9");
});

test("TAS-492: supervisorAdminSkip: same company only", () => {
  assert.equal(L.supervisorAdminSkip("", {companyUID: "c1"}, "c1"), "no_supervisor");
  assert.equal(L.supervisorAdminSkip("sup", null, "c1"), "supervisor_not_found");
  assert.equal(L.supervisorAdminSkip("sup", {companyUID: "c2"}, "c1"), "supervisor_not_in_company");
  assert.equal(L.supervisorAdminSkip("sup", {}, "c1"), "supervisor_not_in_company");
  assert.equal(L.supervisorAdminSkip("sup", {companyId: "c1"}, "c1"), "");
  assert.equal(L.supervisorAdminSkip("sup", {companyUID: "c1"}, "c1"), "");
});

test("TAS-492: supervisorAdminRecord has the app's fields", () => {
  const r = req({supervisorName: " م ", supervisorPhone: "015", companyName: "ش", organizationNames: ["س1", "س2"]});
  assert.deepEqual(L.supervisorAdminRecord(r, "o2", "sup", "c1"), {
    uid: "sup", name: "م", phone: "015", role: "company-admin", companyUID: "c1",
    companyName: "ش", organizationUID: "o2", organizationName: "س2",
  });
  assert.ok(L.reasonMessage("company_not_in_chain").includes("غير مسجّلة"));
});

// TAS-749: a request whose delegate was deleted (onDelegateLinkDeleted) is never approved.
test("checkRequestState refuses a request marked delegateDeletedAt", () => {
  const ok = {status: "pending", requestType: "new_delegate", companyUID: "c1", orgCompanyCheck: "ok",
    supervisorUid: "sup", paymentMethod: "paymob", paymentStatus: "paid"};
  assert.deepEqual(L.checkRequestState("r1", ok), {ok: true});
  assert.deepEqual(L.checkRequestState("r1", {...ok, delegateDeletedAt: {seconds: 1}}),
    {ok: false, reason: "delegate_deleted"});
  assert.match(L.reasonMessage("delegate_deleted"), /اتحذف/);
});
