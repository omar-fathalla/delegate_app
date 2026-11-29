const test = require("node:test");
const assert = require("node:assert/strict");
const {pickSupervisorContact, isSupervisorContactCandidate} = require("../lib/supervisor_contact_logic");

// TAS-457: the phone shown to a delegate locked on a new device.
const sup = (id, data) => ({id, data: {role: "supervisor", phoneNumber: "0100" + id, ...data}});

test("roles: company supervisor, company admin and HR count; chain/super admin and support do not", () => {
  for (const role of ["supervisor", "company_supervisor", "company_admin", "company-admin", "admin", "hr", "HR"]) {
    assert.equal(isSupervisorContactCandidate({role, phoneNumber: "0100"}), true, role);
  }
  for (const role of ["organization_admin", "super_admin", "superadmin", "technical_support", "delegate", ""]) {
    assert.equal(isSupervisorContactCandidate({role, phoneNumber: "0100"}), false, role);
  }
});

test("suspended or inactive staff and staff with no phone are skipped", () => {
  assert.equal(isSupervisorContactCandidate({role: "hr", phone: "0100", isActive: false}), false);
  assert.equal(isSupervisorContactCandidate({role: "hr", phone: "0100", status: "suspended"}), false);
  assert.equal(isSupervisorContactCandidate({role: "hr"}), false);
  assert.equal(isSupervisorContactCandidate({role: "hr", phone: "0100"}), true);
});

test("the name on the delegate doc wins, then the oldest, then no createdAt, then id", () => {
  const docs = [
    sup("c", {createdAt: 100, fullName: "Old"}),
    sup("b", {createdAt: 300, fullName: "Named"}),
    sup("a", {}),
  ];
  assert.deepEqual(pickSupervisorContact(docs, " Named "), {name: "Named", phone: "0100b"});
  assert.deepEqual(pickSupervisorContact(docs, ""), {name: "Old", phone: "0100c"});
  assert.deepEqual(pickSupervisorContact([sup("z", {}), sup("y", {})], ""), {name: "", phone: "0100y"});
});

test("phone falls back to `phone`; duplicates from the two queries count once", () => {
  const doc = {id: "x", data: {role: "hr", phone: "0111", name: "HR"}};
  assert.deepEqual(pickSupervisorContact([doc, doc], ""), {name: "HR", phone: "0111"});
});

test("no supervisor means no contact", () => {
  assert.equal(pickSupervisorContact([], "X"), null);
  assert.equal(pickSupervisorContact([{id: "d", data: {role: "organization_admin", phone: "1"}}], ""), null);
});

test("TAS-457 review: role spellings with spaces, dashes or capitals count", () => {
  for (const role of ["Company Admin", "company-admin", "COMPANY_SUPERVISOR", " HR ", "Human Resources", "companyAdmin"]) {
    assert.equal(isSupervisorContactCandidate({role, phone: "0100"}), true, role);
  }
  const {SUPERVISOR_CONTACT_ROLE_SPELLINGS} = require("../lib/supervisor_contact_logic");
  assert.ok(SUPERVISOR_CONTACT_ROLE_SPELLINGS.length <= 30, "Firestore `in` takes 30 values at most");
  assert.ok(!SUPERVISOR_CONTACT_ROLE_SPELLINGS.includes("delegate"));
});

test("TAS-457 review 2: every spelling the query asks for is accepted in memory", () => {
  const {SUPERVISOR_CONTACT_ROLE_SPELLINGS} = require("../lib/supervisor_contact_logic");
  for (const role of SUPERVISOR_CONTACT_ROLE_SPELLINGS) {
    assert.equal(isSupervisorContactCandidate({role, phone: "0100"}), true, role);
  }
  for (const role of ["companySupervisor", "company-hr", "company-supervisor", "companyHR"]) {
    assert.ok(SUPERVISOR_CONTACT_ROLE_SPELLINGS.includes(role), role);
    assert.deepEqual(pickSupervisorContact([{id: "s", data: {role, phone: "0109"}}], ""), {name: "", phone: "0109"});
  }
  for (const role of ["delegate", "organization_admin", "super_admin"]) {
    assert.equal(isSupervisorContactCandidate({role, phone: "0100"}), false, role);
  }
});

// Grok review on f8fa6269 (TAS-466 rule): the lookup's logs carry the error
// code only, never error.message, and the "not found" line counts only.
test("mismatchContact logs never read error.message or contact data", () => {
  const fs = require("node:fs");
  const path = require("node:path");
  const src = fs.readFileSync(path.join(__dirname, "../src/delegate_login.ts"), "utf8");
  const start = src.indexOf("async function mismatchContact(");
  assert.ok(start > 0, "mismatchContact not found");
  const body = src.slice(start, src.indexOf("\n}\n", start));
  assert.doesNotMatch(body, /\.message/);
  assert.match(body, /lookup failed", primary\.id, describeQueryError\(error\)\)/);
  const notFound = body.split("\n").find((l) => l.includes("contact not found"));
  assert.ok(notFound, "no log when the contact is missing");
  assert.doesNotMatch(notFound, /phone|name/i);
});
