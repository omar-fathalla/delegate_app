// TAS-586: pure helpers of the Paymob auto-approval.
const {describe, it} = require("node:test");
const assert = require("node:assert/strict");
const path = require("path");

const L = require(path.join(__dirname, "../lib/paymob_auto_approve_logic.js"));
const A = require(path.join(__dirname, "../lib/approve_delegate_documents_logic.js"));

const REQ = {
  status: "pending", requestType: "new_delegate", paymentMethod: "paymob", paymentStatus: "paid",
  supervisorUid: "sup", companyUID: "c1", companyName: "Fake Co",
  organizationUID: "o1", organizationName: "Chain One", organizationUIDs: ["o1", "o2"],
  organizationNames: ["Chain One", "Chain Two"], firstName: "A", secondName: "B", thirdName: "C",
  fullName: "A B C", phoneNumber: "01500000001", nationalId: "29001010112371",
  profileImageUrl: "p0", profileImagePath: "pp", nationalIdFrontUrl: "f0", nationalIdBackUrl: "b0",
  subscriptionCycle: "2026_H2", cycleStartDate: "2026-07-01T00:00:00.000Z", fee: 166.67,
};

describe("eligibility (TAS-586)", () => {
  it("only a pending, paid Paymob new_delegate", () => {
    assert.equal(L.autoApproveEligible(REQ), true);
    for (const over of [
      {paymentMethod: "company_deduction"}, {paymentStatus: "pending"}, {paymentStatus: "waived"},
      {status: "approved"}, {requestType: "add_organization"}, {requestType: "renewal"},
      {actionType: "update_national_id"},
    ]) assert.equal(L.autoApproveEligible({...REQ, ...over}), false, JSON.stringify(over));
    assert.equal(L.autoApproveEligible(null), false);
  });

  it("runs only for a queued, clean payment; retries a late orgCompanyCheck only", () => {
    assert.equal(L.autoApproveRetryable(REQ), false, "not queued (paid before this code)");
    const Q = {...REQ, autoApproveQueue: "pending"};
    assert.equal(L.autoApproveRetryable(Q), true);
    assert.equal(L.autoApproveRetryable({...Q, paymentError: "coverage_held_elsewhere", needsReview: true}), false);
    assert.equal(L.autoApproveRetryable({...Q, laterPaymobEvent: {kind: "refund"}}), false);
    assert.equal(L.autoApproveRetryable({...Q, needsReview: true}), false);
    assert.equal(L.autoApproveRetryable({...Q, needsReview: true, autoApproveBlocked: "duplicate_national_id"}), false);
    assert.equal(L.autoApproveRetryable({...Q, needsReview: true, autoApproveBlocked: "org_company_check_not_ok",
      orgCompanyCheck: "pending"}), false);
    assert.equal(L.autoApproveRetryable({...Q, needsReview: true, autoApproveBlocked: "org_company_check_not_ok",
      orgCompanyCheck: "ok"}), true);
  });

  it("every block reason has Arabic text", () => {
    for (const r of Object.keys(L.AUTO_APPROVE_REASONS)) assert.match(L.autoApproveReasonText(r), /[؀-ۿ]/);
    assert.match(L.autoApproveReasonText("unknown"), /[؀-ۿ]/);
  });
});

describe("request state without a caller (TAS-586)", () => {
  it("checkRequestState keeps every request check, checkStaffCaller only the caller ones", () => {
    const ok = {...REQ, orgCompanyCheck: "ok"};
    assert.deepEqual(A.checkRequestState("r1", ok), {ok: true});
    assert.equal(A.checkRequestState("r1", {...ok, orgCompanyCheck: "failed"}).reason, "org_company_check_not_ok");
    assert.equal(A.checkRequestState("r1", {...ok, paymentStatus: "pending"}).reason, "payment_not_settled");
    assert.equal(A.checkRequestState("r1", {...ok, status: "approved"}).reason, "request_not_pending");
    assert.equal(A.checkStaffCaller("tech_support", "sup", "r1", ok).reason, "own_request");
    assert.equal(A.checkStaffCaller("super_admin", "r1", "r1", ok).reason, "own_request");
    // checkRequest is still the two together.
    assert.equal(A.checkRequest("tech_support", "sup", "r1", ok).reason, "own_request");
    assert.deepEqual(A.checkRequest("tech_support", "ts", "r1", ok), {ok: true});
  });
});

describe("delegate data like the app's approval (TAS-586)", () => {
  const now = new Date("2026-11-30T10:00:00Z");
  const full = L.fullDelegateData(REQ, "r1", "o2", "Chain Two", {now, reviewerName: "Paymob"});

  it("carries the app's fields, active and bound", () => {
    // The keys approveSubscriptionRequest writes (delegateData + targetDelegateData),
    // minus delegatePublicId (enforceSingleDelegatePublicId on the server).
    for (const k of ["uid", "firstName", "secondName", "thirdName", "fullName", "phoneNumber", "nationalId",
      "nationalityID", "city", "birthDate", "gender", "organizationUID", "organizationName", "companyUID",
      "companyName", "profileImageUrl", "nationalIdFrontUrl", "nationalIdBackUrl", "profileImagePath",
      "documents", "status", "position", "role", "isDeductedFromCompany", "receiptCode", "subscription",
      "originOrganizationName", "isExternal", "registeredVia", "allOrganizationNames", "approvedRequestId"]) {
      assert.ok(k in full, k);
    }
    assert.equal(full.status, "active");
    assert.equal(full.position, "Promoter");
    assert.equal(full.organizationUID, "o2");
    assert.equal(full.isExternal, true);
    assert.equal(full.city, "القاهرة");
    assert.equal(full.gender, "male");
    assert.equal(full.subscription.registrationRequestId, "r1");
    assert.equal(full.subscription.paymentStatus, "paid");
    assert.equal(full.subscription.periodStart, "2026-07-01");
    assert.equal(full.subscription.periodEnd, "2026-12-31");
    assert.deepEqual(full.allOrganizationNames, ["Chain One", "Chain Two"]);
    assert.ok(full.documents.every((d) => d.documentStatus === "approved"));
  });

  it("placeholder is pending with pending entries and no binding", () => {
    const p = L.pendingPlaceholderData(full);
    assert.equal(p.status, "pending");
    assert.equal(p.approvedRequestId, undefined);
    assert.ok(p.documents.every((d) => d.documentStatus === "pending"));
    assert.equal(full.status, "active", "the full doc is not changed");
  });

  it("the follow-up merge never touches status, documents, URLs, paths or the national ID", () => {
    const f = L.callableFollowUpFields(full);
    for (const k of ["status", "documents", "approvedRequestId", "profileImageUrl", "nationalIdFrontUrl",
      "profileImagePath", "nationalId", "nationalityID"]) assert.equal(k in f, false, k);
    assert.equal(f.subscription.paymentStatus, "paid");
  });

  it("the placeholder passes the callable's own URL check", () => {
    const plan = A.planActivation("o2", "c1", "r1", {...L.pendingPlaceholderData(full), companyUID: "c1"},
      A.requestUrlMap(REQ), "Paymob", now.toISOString());
    assert.equal(plan.ok, true);
    assert.equal(plan.update.status, "active");
  });

  it("users/{uid} is the delegate's active login record", () => {
    const u = L.delegateUserRecord(REQ, "r1");
    assert.equal(u.role, "delegate");
    assert.equal(u.status, "active");
    assert.deepEqual(u.organizationNames, ["Chain One", "Chain Two"]);
  });
});

describe("chain company record (TAS-586, buildChainCompanyRecord)", () => {
  it("copies company-wide fields only and resets the chain ones", () => {
    const rec = L.chainCompanyRecord({
      template: {name: "Fake Co", taxCard: "t1", status: "Approved", delegates: 9, organizationUID: "o1",
        companyCodeInOrg: "C1", admins: 3, hasDeferredPayment: true},
      companyUID: "c1", companyName: "x", orgId: "o2", orgName: "Chain Two", orgCode: "O2",
      companyCode: null, templateOrgId: "o1", requestId: "r1",
    });
    assert.equal(rec.taxCard, "t1");
    assert.equal(rec.status, "Approved");
    assert.equal(rec.delegates, 0);
    assert.equal(rec.admins, 0);
    assert.equal(rec.organizationUID, "o2");
    assert.equal(rec.companyCodeInOrg, "");
    assert.equal(rec.companyCodeInOrgPending, true);
    assert.equal(rec.registeredFromRequestId, "r1");
    assert.equal(rec.registeredFromOrganizationUID, "o1");
    assert.equal(rec.hasDeferredPayment, true);
  });

  it("national ID helpers", () => {
    assert.equal(L.cityFromNationalId("29001010212371"), "الإسكندرية");
    assert.equal(L.cityFromNationalId("123"), "");
    assert.equal(L.genderFromNationalId("29001010112361"), "female");
    assert.equal(L.birthDateFromNationalId("29001010112371").toISOString(), "1989-12-31T22:00:00.000Z");
    assert.equal(L.birthDateFromNationalId("19001010112371"), null);
    assert.equal(L.isHiddenChain("x", "فتح الله"), true);
  });
});

describe("notifications (TAS-586)", () => {
  it("supervisor and delegate, fixed ids from the caller", () => {
    const n = L.approvalNotifications(REQ, "r1");
    assert.deepEqual(n.map((x) => x.delegateUid), ["sup", "r1"]);
    assert.ok(n.every((x) => x.type === "subscription_approved" && x.isRead === false));
  });
});

describe("receipt code claim (TAS-921)", () => {
  it("marks a code no one holds, or one this request holds", () => {
    assert.equal(L.canMarkReceiptApproved(false, "", "r1"), true);
    assert.equal(L.canMarkReceiptApproved(true, "r1", "r1"), true);
    assert.equal(L.canMarkReceiptApproved(true, "", "r1"), true);
  });
  it("never takes over a code another request holds", () => {
    assert.equal(L.canMarkReceiptApproved(true, "other", "r1"), false);
  });
});
