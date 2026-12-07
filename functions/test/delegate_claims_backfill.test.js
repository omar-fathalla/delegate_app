// TAS-674: the claims backfill decides like delegateLoginV2 (pure logic).
const test = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/delegate_login_logic");
const script = require("../scripts/backfill-delegate-claims.js");

const ID = "AbCdEfGhIjKlMnOpQrSt";
const person = {phoneNumber: "01500000674", nationalityID: "29001010100674", status: "active"};

function rows(chains, extra = {}) {
  const out = [];
  for (let i = 0; i < chains; i++) {
    out.push({
      path: `organizations/Organization${String(i).padStart(9, "0")}/companies/Company${String(i).padStart(13, "0")}/delegates/${ID}`,
      id: ID,
      data: {...person, uid: ID, createdAt: new Date(2026, 0, 1 + i), ...extra},
    });
  }
  return out;
}

test("TAS-674 backfill: a 39-chain delegate with no claims gets compact claims", () => {
  const index = L.indexDelegateDocs(rows(39));
  const plan = L.planDelegateClaimsBackfill({uid: ID, claims: {}, isStaff: false, index});
  assert.equal(plan.action, "set");
  assert.equal(plan.delegateId, ID);
  assert.ok(plan.bytes <= L.DELEGATE_CLAIMS_MAX_BYTES);
  assert.equal(plan.claims.role, "delegate");
  assert.equal(plan.claims.delegateId, ID);
  assert.equal(plan.claims.orgId, "Organization000000000");
  assert.equal(plan.claims.companyId, "Company0000000000000");
  assert.equal(plan.membership.orgIds.length, 39);
  assert.equal(plan.membership.companyIds.length, 39);
  assert.equal(Object.prototype.hasOwnProperty.call(plan.claims, "otp_required"), false);
  assert.equal(Object.prototype.hasOwnProperty.call(plan.claims, "deviceId"), false);
});

test("TAS-674 backfill: the dlg_ uid of the same delegate gets the same claims", () => {
  const index = L.indexDelegateDocs(rows(3));
  const dlg = L.delegateAuthUid(ID, L.DLG_UID_SCHEME);
  const plan = L.planDelegateClaimsBackfill({uid: dlg, claims: null, isStaff: false, index});
  assert.equal(plan.action, "set");
  assert.equal(plan.claims.delegateId, ID);
  assert.deepEqual(plan.claims.orgIds.length, 3);
});

test("TAS-674 backfill: skips accounts it must not touch", () => {
  const index = L.indexDelegateDocs(rows(2));
  const skip = (over) => L.planDelegateClaimsBackfill({uid: ID, claims: {}, isStaff: false, index, ...over}).reason;
  assert.equal(skip({claims: {role: "delegate"}}), "has_role_claim");
  assert.equal(skip({claims: {role: "hr"}}), "has_role_claim");
  assert.equal(skip({isStaff: true}), "staff_account");
  assert.equal(skip({disabled: true}), "disabled");
  assert.equal(skip({uid: "someStaffUid00000000"}), "not_delegate");
  const suspended = L.indexDelegateDocs(rows(2, {status: "suspended"}));
  assert.match(L.planDelegateClaimsBackfill({uid: ID, claims: {}, isStaff: false, index: suspended}).reason, /^login_/);
});

test("TAS-674 backfill: a doc with the same id for another person is dropped, a colliding primary skipped", () => {
  const mine = rows(2);
  const stranger = {path: `organizations/oX/companies/cX/delegates/${ID}`, id: ID,
    data: {phoneNumber: "01599999999", nationalityID: "29912310199999", status: "active", uid: ID}};
  const plan = L.planDelegateClaimsBackfill({uid: ID, claims: {}, isStaff: false,
    index: L.indexDelegateDocs([...mine, stranger])});
  assert.equal(plan.action, "skip");
  assert.equal(plan.reason, "id_collision");
});

test("TAS-674 backfill: production needs the allow flag, and ALLOW_PROD=1 to write", () => {
  const P = "practice-firebase-72df1";
  assert.throws(() => script.checkProject(script.parseArgs(["--project", P]), {}), /allow-prod-project/);
  script.checkProject(script.parseArgs(["--project", P, `--allow-prod-project=${P}`]), {});
  assert.throws(() => script.checkProject(script.parseArgs(["--project", P, `--allow-prod-project=${P}`, "--apply"]), {}),
    /ALLOW_PROD=1/);
  script.checkProject(script.parseArgs(["--project", P, `--allow-prod-project=${P}`, "--apply"]), {ALLOW_PROD: "1"});
  assert.throws(() => script.checkProject(script.parseArgs(["--project", "other"]), {}), /unknown project/);
  assert.throws(() => script.checkProject(script.parseArgs([]), {}), /usage/);
});
