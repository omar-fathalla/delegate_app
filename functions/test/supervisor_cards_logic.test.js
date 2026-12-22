// TAS-55: a delegate gets only name / phone / email / photo of its supervisors.
const {describe, test} = require("node:test");
const assert = require("node:assert/strict");
const {parseScope, resolveScope, refusalLogLine, toCard, cardsFrom, isDenial, companySupervisorDocs} = require("../lib/supervisor_cards_logic");

const tok = {role: "delegate", orgId: "o1", companyId: "c1"};

describe("parseScope", () => {
  test("defaults to the token's company", () => {
    assert.deepEqual(parseScope({}, tok), {organizationUID: "o1", companyUID: "c1"});
  });
  test("another company of the same delegate (orgIds / companyIds)", () => {
    const t = {...tok, orgIds: ["o1", "o2"], companyIds: ["c1", "c2"]};
    assert.deepEqual(parseScope({organizationUID: "o2", companyUID: "c2"}, t),
      {organizationUID: "o2", companyUID: "c2"});
  });
  test("a company the token does not cover is denied", () => {
    const r = parseScope({organizationUID: "o1", companyUID: "c9"}, tok);
    assert.ok(isDenial(r));
    assert.equal(r.reason, "other_company");
  });
  test("staff tokens and no token are denied", () => {
    assert.equal(parseScope({}, {role: "company-admin"}).reason, "not_delegate");
    assert.equal(parseScope({}, {}).reason, "not_delegate");
    assert.equal(parseScope({}, undefined).reason, "unauthenticated");
  });
  test("no company anywhere", () => {
    assert.equal(parseScope({}, {role: "delegate"}).reason, "no_company");
  });
});

describe("toCard", () => {
  test("keeps only the four allowed fields", () => {
    const card = toCard("s1", {
      fullName: "مشرف تجريبي", phoneNumber: "01000000009", email: "sup@example.test",
      profileImageUrl: "https://example.test/p.jpg",
      nationalityID: "29001010000000", documents: [{documentURL: "https://x"}], status: "active",
    });
    assert.deepEqual(card, {
      uid: "s1", displayName: "مشرف تجريبي", phoneNumber: "01000000009",
      email: "sup@example.test", photoUrl: "https://example.test/p.jpg",
    });
    assert.equal(Object.keys(card).length, 5);
  });
  test("name falls back like the app", () => {
    assert.equal(toCard("x", {firstName: "أ", lastName: "ب"}).displayName, "أ ب");
    assert.equal(toCard("x", {name: "ج"}).displayName, "ج");
  });
});

describe("cardsFrom", () => {
  test("skips the caller, inactive supervisors and duplicate phones", () => {
    const cards = cardsFrom("me", [
      {id: "me", data: {fullName: "أنا", phoneNumber: "01000000001", status: "active"}},
      {id: "s1", data: {fullName: "س1", phoneNumber: "01000000002", status: "active"}},
      {id: "s1b", data: {fullName: "س1 نسخة", phoneNumber: "01000000002", status: "active"}},
      {id: "s2", data: {fullName: "س2", phoneNumber: "01000000003", status: "suspended"}},
      {id: "s3", data: {fullName: "س3", phoneNumber: "01000000004"}},
    ]);
    assert.deepEqual(cards.map((c) => c.uid), ["s1", "s3"]);
  });
});

// TAS-434: the cards come from the company's staff, never from a delegate
// whose position is Supervisor.
describe("companySupervisorDocs", () => {
  test("keeps company supervisor / admin staff, drops delegates and other roles", () => {
    const docs = companySupervisorDocs([
      {id: "sup", data: {role: "supervisor", companyUID: "c1"}},
      {id: "adm", data: {role: "company-admin", companyUID: "c1"}},
      {id: "adm", data: {role: "company-admin", companyId: "c1"}},
      {id: "d-pos", data: {role: "delegate", position: "Supervisor"}},
      {id: "d-noRole", data: {position: "Supervisor"}},
      {id: "hr", data: {role: "hr"}},
      {id: "acc", data: {role: "accountant"}},
      {id: "off", data: {role: "supervisor", isActive: false}},
    ]);
    assert.deepEqual(docs.map((d) => d.id), ["sup", "adm"]);
  });
  test("cards from staff keep only the allowed fields", () => {
    const cards = cardsFrom("me", companySupervisorDocs([
      {id: "sup", data: {role: "supervisor", fullName: "مشرف الشركة", phoneNumber: "01000000010",
        email: "s@example.test", nationalID: "29001010000000", status: "active"}},
      {id: "gone", data: {role: "supervisor", fullName: "موقوف", status: "suspended"}},
    ]));
    assert.deepEqual(cards, [{uid: "sup", displayName: "مشرف الشركة", phoneNumber: "01000000010",
      email: "s@example.test", photoUrl: ""}]);
  });
});

// TAS-490: staff accounts are "approved" on tashil-dev / prod; they must show.
describe("cardsFrom with staff statuses", () => {
  test("approved / active / no status show; stopped ones do not", () => {
    const cards = cardsFrom("me", [
      {id: "ok-approved", data: {fullName: "أ", phoneNumber: "01000000021", status: "approved"}},
      {id: "ok-active", data: {fullName: "ب", phoneNumber: "01000000022", status: "active"}},
      {id: "ok-none", data: {fullName: "ج", phoneNumber: "01000000023"}},
      {id: "off-suspended", data: {fullName: "د", phoneNumber: "01000000024", status: "suspended"}},
      {id: "off-rejected", data: {fullName: "ه", phoneNumber: "01000000025", status: "rejected"}},
      {id: "off-flag", data: {fullName: "و", phoneNumber: "01000000026", status: "approved", isActive: false}},
    ]);
    assert.deepEqual(cards.map((c) => c.uid), ["ok-approved", "ok-active", "ok-none"]);
  });
});

// TAS-1118: fitDelegateClaims drops orgIds / companyIds for a delegate in many
// chains; delegate_memberships then decides, like delegateInOrg/InCompany.
describe("resolveScope", () => {
  const reader = (doc) => {
    const read = async () => { read.calls++; if (doc instanceof Error) throw doc; return doc; };
    read.calls = 0;
    return read;
  };
  const other = {organizationUID: "o2", companyUID: "c2"};
  const doc = {orgIds: ["o1", "o2"], companyIds: ["c1", "c2"]};

  test("trimmed claims: a company in delegate_memberships is accepted", async () => {
    const read = reader(doc);
    assert.deepEqual(await resolveScope(other, tok, read), {scope: other, membership: "covered"});
    assert.equal(read.calls, 1);
  });
  test("the chain and the company must both be covered", async () => {
    for (const d of [{orgIds: ["o2"], companyIds: ["c1"]}, {orgIds: ["o1"], companyIds: ["c2"]}, {}, {orgIds: "o2", companyIds: "c2"}]) {
      const r = await resolveScope(other, tok, reader(d));
      assert.equal(r.scope.reason, "other_company");
      assert.equal(r.membership, "not_covered");
    }
  });
  test("claims that cover the company never read the doc", async () => {
    const read = reader(doc);
    const r = await resolveScope({organizationUID: "o1", companyUID: "c1"}, tok, read);
    assert.deepEqual(r, {scope: {organizationUID: "o1", companyUID: "c1"}, membership: "not_read"});
    assert.equal(read.calls, 0);
  });
  test("staff, signed out and no company are refused without a read", async () => {
    const read = reader(doc);
    assert.equal((await resolveScope(other, {role: "company-admin"}, read)).scope.reason, "not_delegate");
    assert.equal((await resolveScope(other, undefined, read)).scope.reason, "unauthenticated");
    assert.equal((await resolveScope({}, {role: "delegate"}, read)).scope.reason, "no_company");
    assert.equal(read.calls, 0);
  });
  test("no doc or a failed read keeps the refusal", async () => {
    const none = await resolveScope(other, tok, reader(null));
    assert.equal(none.scope.code, "permission-denied");
    assert.equal(none.membership, "no_doc");
    const failed = await resolveScope(other, tok, reader(new Error("unavailable")));
    assert.equal(failed.scope.code, "permission-denied");
    assert.equal(failed.membership, "read_failed");
  });
  test("an empty id in the doc never matches an empty id", async () => {
    const r = await resolveScope({organizationUID: " ", companyUID: ""}, {role: "delegate"}, reader({orgIds: [""], companyIds: [""]}));
    assert.equal(r.scope.reason, "no_company");
  });
});

describe("refusalLogLine", () => {
  test("says why, with no id, phone or name", () => {
    const token = {...tok, orgIds: ["org-secret"], delegateId: "del-secret", phone_number: "+201000000001", name: "سري"};
    const data = {organizationUID: "org-secret", companyUID: "co-secret"};
    const line = refusalLogLine(parseScope(data, token), data, token, "not_covered");
    assert.deepEqual(line, {
      reason: "other_company", delegateToken: true, claimOrgs: 1, claimCompanies: 0, hasOrgClaim: true,
      hasCompanyClaim: true, requestHasOrg: true, requestHasCompany: true, orgInClaims: true,
      companyInClaims: false, membership: "not_covered",
    });
    assert.doesNotMatch(JSON.stringify(line), /secret|2010|سري/);
  });
  test("a signed-out call has a line too", () => {
    const line = refusalLogLine(parseScope({}, undefined), {}, undefined, "not_read");
    assert.equal(line.reason, "unauthenticated");
    assert.equal(line.delegateToken, false);
  });
});
