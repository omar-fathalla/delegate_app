const test = require("node:test");
const assert = require("node:assert/strict");
const S = require("../scripts/normalize-staff-roles");
const {canonicalStaffRole} = require("../lib/staff_claims_sync_logic");

test("TAS-318: legacy staff spellings go to the claim spelling", () => {
  const cases = {
    "super_admin": "super-admin", "superAdmin": "super-admin", "SUPER_ADMIN": "super-admin",
    "Super-Admin": "super-admin", "superadmin": "super-admin",
    "technical-support": "technical_support", "technicalSupport": "technical_support",
    "tech_support": "technical_support", "techsupport": "technical_support",
    "organization_admin": "organization-admin", "organizationAdmin": "organization-admin",
    "org-admin": "organization-admin",
    "company_admin": "company-admin", "companyadmin": "company-admin", "admin": "company-admin",
    " Admin ": "company-admin",
    "company_supervisor": "supervisor", "Supervisor": "supervisor",
    "company-hr": "hr", "company_hr": "hr", "human_resources": "hr",
    "marketingPromotion": "marketing_promotion", "marketingpromotion": "marketing_promotion",
    "branches-marketing": "branches_marketing", "branches_marketing_manager": "branches_marketing",
    "branchesMarketingManager": "branches_marketing",
    "accounting": "accountant", "account_admin": "accountant",
  };
  for (const [from, to] of Object.entries(cases)) {
    assert.equal(S.roleChange(from), to, from);
    // The claim the doc asks for never changes.
    assert.equal(canonicalStaffRole(to), canonicalStaffRole(from), from);
  }
});

test("TAS-318: canonical spellings are left as they are; supervisor stays supervisor", () => {
  for (const r of ["super-admin", "technical_support", "organization-admin", "company-admin", "supervisor",
    "hr", "marketing", "marketing_promotion", "branches_marketing", "accountant", "delegate", "promoter"]) {
    assert.equal(S.roleChange(r), null, r);
  }
  assert.deepEqual(S.targetRole("supervisor"), {kind: "staff", to: "supervisor"});
});

test("TAS-318: delegate / promoter only get trim + lower case", () => {
  assert.equal(S.roleChange("Delegate"), "delegate");
  assert.equal(S.roleChange("delegate "), "delegate");
  assert.equal(S.roleChange(" PROMOTER"), "promoter");
  assert.equal(S.targetRole("Delegate").kind, "field");
});

test("TAS-318: unknown values are never touched", () => {
  for (const r of ["", "x", "مندوب", "owner", null, undefined, 5, {}, ["admin"]]) {
    assert.equal(S.roleChange(r), null, String(r));
    assert.equal(S.targetRole(r).kind, "unknown", String(r));
  }
});

test("TAS-318: project guard", () => {
  const c = (...a) => S.checkProject(S.parseArgs(a));
  assert.throws(() => c(), /usage/);
  assert.throws(() => c("--project", "other"), /unknown project/);
  assert.throws(() => c("--project", S.PROD), /allow-prod-project/);
  assert.throws(() => c("--project", S.PROD, "--apply"), /allow-prod-project/);
  assert.throws(() => c("--project", S.PROD, "--allow-prod-project=tashil-dev"), /allow-prod-project/);
  assert.doesNotThrow(() => c("--project", S.PROD, `--allow-prod-project=${S.PROD}`));
  assert.doesNotThrow(() => c("--project", "tashil-dev", "--apply"));
  assert.doesNotThrow(() => c("--project=demo-tas318"));
  assert.throws(() => c("--project", "tashil-dev", "--apply", "--revert", "f.json"), /separate/);
});
