// TAS-320 / TAS-424: the company supervisor / HR records a penalty on a delegate of its company.
const {describe, test} = require("node:test");
const assert = require("node:assert/strict");
const {parsePenaltyInput, isCompanyPenaltyRole, issuerScope, isIssuerDenial, isActiveDelegate, callerDelegateIds,
  buildPenaltyDoc, MAX_FINE} =
  require("../lib/supervisor_penalty_logic");

const good = {targetDelegateId: "d2", title: "تأخير", category: "protocol_breach", fineAmount: 50};

describe("parsePenaltyInput", () => {
  test("accepts a valid request and normalises the category", () => {
    const r = parsePenaltyInput(good);
    assert.equal(r.category, "PROTOCOL_BREACH");
    assert.equal(r.fineAmount, 50);
  });
  // TAS-827: late arrival is a category, any spelling case.
  test("accepts LATE_ARRIVAL and late_arrival", () => {
    assert.equal(parsePenaltyInput({...good, category: "LATE_ARRIVAL"}).category, "LATE_ARRIVAL");
    assert.equal(parsePenaltyInput({...good, category: "late_arrival"}).category, "LATE_ARRIVAL");
    assert.ok("error" in parsePenaltyInput({...good, category: "LATE"}));
  });
  test("defaults the category to OTHER", () => {
    assert.equal(parsePenaltyInput({...good, category: ""}).category, "OTHER");
  });
  test("refuses missing target, short title, bad category, bad amounts", () => {
    for (const bad of [
      {...good, targetDelegateId: ""}, {...good, targetDelegateId: "a/b"},
      {...good, title: "x"}, {...good, category: "HACK"},
      {...good, fineAmount: 0}, {...good, fineAmount: -5}, {...good, fineAmount: MAX_FINE + 1}, {...good, fineAmount: "abc"},
    ]) assert.ok("error" in parsePenaltyInput(bad), JSON.stringify(bad));
  });
});

describe("supervisor and target checks", () => {
  test("company supervisor and HR roles, not delegates or other staff", () => {
    for (const r of ["supervisor", "Company_Admin", "company-admin", "admin", "hr", "company_hr"]) {
      assert.ok(isCompanyPenaltyRole(r), r);
    }
    for (const r of ["delegate", "promoter", "marketing", "super-admin", "organization-admin", ""]) {
      assert.ok(!isCompanyPenaltyRole(r), r);
    }
  });
  test("issuerScope: a delegate token is refused whatever its position (TAS-424)", () => {
    const user = {role: "supervisor", companyUID: "c1", organizationUID: "o1"};
    assert.equal(issuerScope({}, {role: "delegate"}, user).reason, "delegate");
    assert.equal(issuerScope({}, undefined, user).code, "unauthenticated");
    assert.equal(issuerScope({}, {role: "supervisor"}, {...user, role: "marketing"}).reason, "not_company_supervisor");
    assert.equal(issuerScope({}, {role: "supervisor"}, undefined).reason, "not_company_supervisor");
    assert.equal(issuerScope({}, {role: "supervisor"}, {...user, status: "suspended"}).reason, "inactive");
    assert.equal(issuerScope({companyUID: "c2"}, {role: "supervisor"}, user).reason, "other_company");
    assert.equal(issuerScope({}, {role: "hr"}, {role: "hr", companyUID: "c1"}).reason, "no_company");
    const ok = issuerScope({companyUID: "c1"}, {role: "supervisor"}, user);
    assert.ok(!isIssuerDenial(ok));
    assert.deepEqual(ok, {organizationUID: "o1", companyUID: "c1"});
  });
  test("deleted / rejected delegates are not active", () => {
    assert.ok(isActiveDelegate({status: "active"}));
    assert.ok(isActiveDelegate({status: "suspended"}));
    assert.ok(!isActiveDelegate({status: "deleted"}));
    assert.ok(!isActiveDelegate(undefined));
  });
  test("caller ids are the uid plus the delegateIds claim", () => {
    assert.deepEqual(callerDelegateIds("u1", {delegateIds: ["d1", "u1", ""]}), ["u1", "d1"]);
  });
});

describe("buildPenaltyDoc", () => {
  test("is ISSUED at once and scoped to the company", () => {
    const doc = buildPenaltyDoc({input: parsePenaltyInput(good), organizationUID: "o1", companyUID: "c1",
      companyName: "Co", supervisorId: "s1", supervisorName: "مشرف", supervisorPhone: "", targetName: "مندوب"});
    assert.equal(doc.status, "ISSUED");
    assert.equal(doc.companyId, "c1");
    assert.equal(doc.organizationId, "o1");
    assert.equal(doc.targetDelegateId, "d2");
    assert.equal(doc.createdByRole, "company_supervisor");
    assert.equal(doc.fineAmount, 50);
  });
});

// TAS-580: one penalty per request.
describe("requestId (idempotency)", () => {
  const {parseRequestId, penaltyDocIdFor, isSameSupervisorPenalty} = require("../lib/supervisor_penalty_logic");
  test("missing requestId keeps the old random id path", () => {
    for (const d of [{}, {requestId: null}, {requestId: ""}, null]) {
      assert.deepEqual(parseRequestId(d), {requestId: null});
    }
  });
  test("a uuid passes and builds sp_<id>", () => {
    const id = "3b2f8c1e-9d4a-4f6b-8a2e-1c5d7e9f0a1b";
    assert.deepEqual(parseRequestId({requestId: id}), {requestId: id});
    assert.equal(penaltyDocIdFor(id), `sp_${id}`);
  });
  test("an unsafe or short id is refused", () => {
    for (const bad of ["a/b/c/d/e", "short", "x".repeat(129), "spaces here!", 123]) {
      assert.ok("error" in parseRequestId({requestId: bad}), String(bad));
    }
  });
  test("same request only when writer, delegate, amount and text all match", () => {
    const doc = buildPenaltyDoc({input: {...parsePenaltyInput(good), incidentDescription: ""},
      organizationUID: "o", companyUID: "c", companyName: "C", supervisorId: "s1",
      supervisorName: "S", supervisorPhone: "", targetName: "T"});
    assert.ok(isSameSupervisorPenalty({...doc, status: "ISSUED", penaltyId: "sp_x"}, doc));
    assert.ok(!isSameSupervisorPenalty({...doc, fineAmount: 100}, doc));
    assert.ok(!isSameSupervisorPenalty({...doc, title: "غيره"}, doc));
    assert.ok(!isSameSupervisorPenalty({...doc, createdById: "s2"}, doc));
    assert.ok(!isSameSupervisorPenalty({...doc, createdVia: "client"}, doc));
    assert.ok(!isSameSupervisorPenalty({...doc, targetDelegateId: "d9"}, doc));
    // TAS-580 (Grok on #708): the branch is part of the request too.
    assert.ok(!isSameSupervisorPenalty({...doc, branchId: "b2", branchName: "فرع تاني"}, doc));
    assert.ok(!isSameSupervisorPenalty(doc, {...doc, branchId: "b1"}));
  });
});
