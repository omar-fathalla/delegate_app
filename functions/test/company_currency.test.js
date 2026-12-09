// TAS-767: penalties carry and show the company's currency (AED / EGP).
const test = require("node:test");
const assert = require("node:assert/strict");
const C = require("../lib/company_currency");
const {parsePenaltyInput, buildPenaltyDoc, isSameSupervisorPenalty, MAX_FINE} =
  require("../lib/supervisor_penalty_logic");
const N = require("../lib/penalty_notify_logic");
const D = require("../lib/penalty_delegate_notify_logic");

test("currency rule matches the app's PayrollCurrency.fromCode", () => {
  assert.equal(C.companyCurrencyFromCode("AED"), "AED");
  assert.equal(C.companyCurrencyFromCode(" aed "), "AED");
  for (const odd of ["EGP", "", "USD", null, undefined, 5, {currency: "AED"}, ["AED"]]) {
    assert.equal(C.companyCurrencyFromCode(odd), "EGP", JSON.stringify(odd));
  }
  assert.equal(C.currencyLabelAr("EGP"), "ج.م");
  assert.equal(C.currencyLabelAr("AED"), "د.إ");
  assert.equal(C.currencyShortLabelAr("EGP"), "ج");
  assert.equal(C.currencyShortLabelAr("AED"), "د.إ");
});

test("config value wins; empty config falls back to the penalty, then EGP", () => {
  assert.equal(C.currencyFromConfig("AED", "EGP"), "AED");
  assert.equal(C.currencyFromConfig("EGP", "AED"), "EGP");
  assert.equal(C.currencyFromConfig(undefined, "AED"), "AED");
  assert.equal(C.currencyFromConfig("  ", undefined), "EGP");
  assert.equal(C.penaltyCompanyId({companyUID: " c9 "}), "c9");
  assert.equal(C.penaltyCompanyId(null), "");
});

function fakeDb(docs, {fail = false} = {}) {
  const reads = [];
  return {
    reads,
    collection: (name) => ({
      doc: (id) => ({
        get: async () => {
          reads.push(`${name}/${id}`);
          if (fail) throw new Error("boom");
          const data = docs[id];
          return {exists: data !== undefined, get: (k) => data?.[k]};
        },
      }),
    }),
  };
}

test("readCompanyCurrency: AED config, EGP config, missing doc, odd value", async () => {
  const db = fakeDb({ae: {currency: "aed"}, eg: {currency: "EGP"}, odd: {currency: 7}});
  assert.equal(await C.readCompanyCurrency(db, "ae"), "AED");
  assert.equal(await C.readCompanyCurrency(db, "eg"), "EGP");
  assert.equal(await C.readCompanyCurrency(db, "none"), "EGP");
  assert.equal(await C.readCompanyCurrency(db, "odd"), "EGP");
  assert.equal(await C.readCompanyCurrency(db, ""), "EGP");
  assert.deepEqual(db.reads, ["company_payroll_configs/ae", "company_payroll_configs/eg",
    "company_payroll_configs/none", "company_payroll_configs/odd"]);
  await assert.rejects(C.readCompanyCurrency(fakeDb({}, {fail: true}), "x"));
});

test("penaltyCurrency: config first; failed read uses the penalty's currency, else EGP", async () => {
  assert.equal(await C.penaltyCurrency(fakeDb({ae: {currency: "AED"}}), {companyId: "ae", currency: "EGP"}), "AED");
  assert.equal(await C.penaltyCurrency(fakeDb({}), {companyId: "x", currency: "AED"}), "AED");
  assert.equal(await C.penaltyCurrency(fakeDb({}, {fail: true}), {companyId: "x", currency: "AED"}), "AED");
  assert.equal(await C.penaltyCurrency(fakeDb({}, {fail: true}), {companyId: "x"}), "EGP");
});

const good = {targetDelegateId: "d2", title: "تأخير", category: "OTHER", fineAmount: 50};
const docArgs = {input: parsePenaltyInput(good), organizationUID: "o1", companyUID: "c1",
  companyName: "Co", supervisorId: "s1", supervisorName: "مشرف", supervisorPhone: "", targetName: "مندوب"};

test("buildPenaltyDoc stores the company currency (AED / EGP / missing = EGP)", () => {
  assert.equal(buildPenaltyDoc({...docArgs, currency: "AED"}).currency, "AED");
  assert.equal(buildPenaltyDoc({...docArgs, currency: "EGP"}).currency, "EGP");
  assert.equal(buildPenaltyDoc(docArgs).currency, "EGP");
});

test("a retry is the same request whatever the currency (no request_conflict)", () => {
  const aed = buildPenaltyDoc({...docArgs, currency: "AED"});
  const egp = buildPenaltyDoc({...docArgs, currency: "EGP"});
  assert.ok(isSameSupervisorPenalty(egp, aed));
  assert.ok(isSameSupervisorPenalty(aed, egp));
});

test("the MAX_FINE error shows no currency word", () => {
  const r = parsePenaltyInput({...good, fineAmount: MAX_FINE + 1});
  assert.match(r.error, new RegExp(String(MAX_FINE)));
  assert.doesNotMatch(r.error, /ج\.م|د\.إ|EGP|AED/);
});

test("manager messages: currency word per company, the 1000 limit unchanged", () => {
  const p = {title: "تأخير", fineAmount: 500, targetDelegateName: "أحمد", companyName: "شركة", branchName: "فرع"};
  const egp = N.penaltyManagerMessage(p, true, "EGP").body;
  assert.match(egp, /بمبلغ 500 ج\.م/);
  assert.match(egp, /≤ 1000 ج\.م/);
  const aed = N.penaltyManagerMessage(p, true, "AED").body;
  assert.match(aed, /بمبلغ 500 د\.إ/);
  assert.match(aed, /≤ 1000 د\.إ/);
  assert.doesNotMatch(aed, /ج\.م/);
  assert.match(N.penaltyManagerMessage({...p, fineAmount: 1000}, true, "AED").body, /ضمن صلاحية اعتمادك/);
  assert.match(N.penaltyManagerMessage({...p, fineAmount: 1500}, true, "AED").body, /> 1000 د\.إ/);
  assert.match(N.penaltyManagerMessage(p, false, "AED").body, /500 د\.إ/);
  assert.match(N.penaltyManagerMessage({...p, isConfidential: true}, false, "AED").body, /500 د\.إ/);
  // No currency passed: the penalty's own field, else EGP.
  assert.match(N.penaltyManagerMessage({...p, currency: "AED"}, false).body, /500 د\.إ/);
  assert.match(N.penaltyManagerMessage(p, false).body, /500 ج\.م/);
  assert.match(N.penaltyManagerNotification("p1", p, {uid: "u", isBmm: false, phone: ""}, "AED").body, /د\.إ/);
});

test("delegate messages: «ج» for EGP, «د.إ» for AED, every event", () => {
  const p = {title: "تأخير", fineAmount: 200, createdByName: "Fake Supervisor"};
  for (const ev of ["issued", "dispute_accepted", "dispute_rejected", "cancelled", "deducted"]) {
    assert.match(D.delegatePenaltyMessage(ev, p, "EGP").body, /200 ج[،: ]/, ev);
    const aed = D.delegatePenaltyMessage(ev, p, "AED").body;
    assert.match(aed, /200 د\.إ/, ev);
    assert.doesNotMatch(aed, /200 ج/, ev);
  }
  assert.match(D.delegatePenaltyMessage("issued", {...p, currency: "AED"}).body, /200 د\.إ/);
  const n = D.delegatePenaltyNotification("p1", null, {...p, status: "ISSUED", targetDelegateId: "d1"}, "AED");
  assert.match(n.doc.body, /200 د\.إ، من Fake Supervisor/);
  assert.match(D.disputeOpenedNotification("p1", p, "a1", "AED").body, /200 د\.إ\)/);
  assert.match(D.disputeOpenedNotification("p1", p, "a1").body, /200 ج\)/);
});
