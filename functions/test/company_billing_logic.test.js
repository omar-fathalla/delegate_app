// TAS-711: pure rules of «يخصم من الشركة» (company balance, settlement, method checks).
const {test} = require("node:test");
const assert = require("node:assert/strict");
const B = require("../lib/company_billing_logic");
const S = require("../lib/subscription_logic");
const N = require("../lib/paymob_auto_approve_logic");

const input = (items, over = {}) => ({
  companyUID: "c1", companyName: "Fake Co", organizationUID: "o1", organizationName: "Chain One",
  requestId: "r1", requestType: "renewal", periodCode: "2027_H1", month: "2027-02", items,
  approvedByUid: "sa", approvedByName: "Fake SA", ...over,
});

test("a company never billed starts at cycle 1", () => {
  assert.equal(B.currentCycle(null), 1);
  assert.equal(B.currentCycle({cycle: 0}), 1);
  assert.equal(B.currentCycle({cycle: 4}), 4);
});

test("an approval adds every delegate to the balance, in the current cycle", () => {
  const items = [{uid: "u1", fullName: "A", amountCents: 41667}, {uid: "u2", fullName: "B", amountCents: 41667}];
  const first = B.balanceAfterApproval(null, input(items));
  assert.equal(first.balanceCents, 83334);
  assert.equal(first.delegatesCount, 2);
  assert.equal(first.totalBilledCents, 83334);
  assert.equal(first.cycle, 1);
  const next = B.balanceAfterApproval({...first, cycle: 3}, input([items[0]], {companyName: ""}));
  assert.equal(next.balanceCents, 125001);
  assert.equal(next.delegatesCount, 3);
  assert.equal(next.companyName, "Fake Co");
  assert.equal(next.cycle, 3);
  const entries = B.billingEntries(input(items), 3);
  assert.deepEqual(entries.map((e) => e.id), ["r1_u1", "r1_u2"]);
  assert.equal(entries[0].data.cycle, 3);
  assert.equal(entries[0].data.month, "2027-02");
});

test("settlement: zero, next cycle, refused on nothing or a changed balance", () => {
  assert.deepEqual(B.planSettlement(null, 5), {ok: false, reason: "nothing_to_settle"});
  assert.deepEqual(B.planSettlement({balanceCents: 0}, 0), {ok: false, reason: "nothing_to_settle"});
  const bal = {companyUID: "c1", balanceCents: 1000, delegatesCount: 2, cycle: 2, totalSettledCents: 500};
  assert.deepEqual(B.planSettlement(bal, 999), {ok: false, reason: "balance_changed"});
  const p = B.planSettlement(bal, 1000);
  assert.equal(p.ok, true);
  assert.deepEqual(p.balance, {balanceCents: 0, delegatesCount: 0, cycle: 3, totalSettledCents: 1500});
  assert.deepEqual(p.settlement, {companyUID: "c1", amountCents: 1000, delegatesCount: 2, cycle: 2});
  assert.match(B.settleReasonMessage("balance_changed"), /اتغير/);
});

test("only Paymob (or an old request with no method) is payable by checkout", () => {
  assert.equal(S.isPaymobPayableMethod(""), true);
  assert.equal(S.isPaymobPayableMethod(undefined), true);
  assert.equal(S.isPaymobPayableMethod("paymob"), true);
  assert.equal(S.isPaymobPayableMethod("company_deduction"), false);
  assert.equal(S.isCompanyDeduction({paymentMethod: "company_deduction"}), true);
  assert.equal(S.isCompanyDeduction({paymentMethod: "paymob"}), false);
});

test("billing month is the Cairo month", () => {
  // 31 Jan 23:30 UTC = 1 Feb 01:30 Cairo.
  assert.equal(S.billingMonth(new Date("2027-01-31T23:30:00Z")), "2027-02");
  assert.equal(S.billingMonth(new Date("2027-07-15T10:00:00Z")), "2027-07");
});

test("the supervisor notification says the company pays", () => {
  const req = {supervisorUid: "sup", fullName: "Fake D", organizationName: "Chain One"};
  const notes = N.approvalNotifications(req, "r1", {byCompany: true});
  assert.ok(notes.some((n) => /بالخصم من حساب الشركة/.test(String(n.body))));
  const paymob = N.approvalNotifications(req, "r1");
  assert.ok(!paymob.some((n) => /بالخصم من حساب الشركة/.test(String(n.body))));
});
