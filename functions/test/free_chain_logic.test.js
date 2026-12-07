// TAS-727: «مجاني (السلسلة الأساسية)» pure checks.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const F = require("../lib/free_chain_logic");
const A = require("../lib/approve_delegate_documents_logic");

const FREE = new Set(["base", "exempt"]);

test("isFreeChainOnly: only free chains", () => {
  assert.equal(F.isFreeChainOnly(["base"], FREE), true);
  assert.equal(F.isFreeChainOnly(["base", "exempt"], FREE), true);
  assert.equal(F.isFreeChainOnly(["base", "base", " "], FREE), true);
  assert.equal(F.isFreeChainOnly(["base", "paid1"], FREE), false);
  assert.equal(F.isFreeChainOnly(["paid1"], FREE), false);
  assert.equal(F.isFreeChainOnly([], FREE), false);
  assert.equal(F.isFreeChainOnly(["base"], new Set()), false);
});

test("freeChainRequestToVerify: pending, unpaid free_chain only", () => {
  const r = {paymentMethod: "free_chain", status: "pending", paymentStatus: "pending"};
  assert.equal(F.freeChainRequestToVerify(r), true);
  assert.equal(F.freeChainRequestToVerify({...r, paymentStatus: "waived"}), false);
  assert.equal(F.freeChainRequestToVerify({...r, status: "rejected"}), false);
  assert.equal(F.freeChainRequestToVerify({...r, paymentMethod: "paymob"}), false);
});

test("checkRequestState: any payment method must be settled (Grok point 3)", () => {
  const ok = {status: "pending", requestType: "new_delegate", companyUID: "c1", orgCompanyCheck: "ok",
    supervisorUid: "sup"};
  assert.equal(A.checkRequestState("r1", {...ok, paymentMethod: "free_chain", paymentStatus: "pending"}).reason,
    "free_chain_unverified");
  assert.deepEqual(A.checkRequestState("r1", {...ok, paymentMethod: "free_chain", paymentStatus: "waived"}), {ok: true});
  for (const m of ["branch_receipt", "instapay", "something_new", "company_deduction"]) {
    assert.equal(A.checkRequestState("r1", {...ok, paymentMethod: m, paymentStatus: "pending"}).reason,
      "payment_not_settled", m);
  }
  assert.deepEqual(A.checkRequestState("r1", {...ok, paymentMethod: "free_promotion", paymentStatus: "waived"}),
    {ok: true});
  // A legacy request with no method keeps approving as before.
  assert.deepEqual(A.checkRequestState("r1", {...ok, paymentStatus: "pending"}), {ok: true});
  assert.match(A.reasonMessage("free_chain_unverified"), /السلسلة الأساسية/);
});

test("TAS-727: company_deduction passes only for the company-deduction billing path", () => {
  const {checkRequestState} = require("../lib/approve_delegate_documents_logic");
  const req = {requestType: "new_delegate", status: "pending", paymentMethod: "company_deduction",
    paymentStatus: "pending", orgCompanyCheck: "ok", companyUID: "c1", delegateId: "d1"};
  assert.equal(checkRequestState("r1", req).reason, "payment_not_settled");
  const billed = checkRequestState("r1", req, {companyDeductionBilling: true});
  assert.notEqual(billed.reason, "payment_not_settled");
  const freeChain = checkRequestState("r1", {...req, paymentMethod: "free_chain"}, {companyDeductionBilling: true});
  assert.equal(freeChain.reason, "free_chain_unverified");
});
