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

const fs = require("fs");
const path = require("path");

/** Every ['...'] list in firestore.rules, and the app's parseRole map. */
function rulesAndApp() {
  const root = path.join(__dirname, "..", "..");
  const rules = fs.readFileSync(path.join(root, "firestore.rules"), "utf8");
  const lists = [...rules.matchAll(/\[([^[\]]*)\]/g)]
    .map((m) => [...m[1].matchAll(/'([^']*)'/g)].map((x) => x[1])).filter((l) => l.length);
  const dart = fs.readFileSync(path.join(root, "lib/features/profile/data/models/delegate_model.dart"), "utf8");
  const body = dart.slice(dart.indexOf("UserRole parseRole"));
  const map = {};
  let cases = [];
  for (const line of body.slice(0, body.indexOf("default:")).split("\n")) {
    const c = line.match(/case '([^']+)':/);
    if (c) cases.push(c[1]);
    const r = line.match(/return (UserRole\.\w+)/);
    if (r) { for (const k of cases) map[k] = r[1]; cases = []; }
  }
  const app = (s) => map[s.trim().toLowerCase()] || "UserRole.delegate";
  return {lists, app};
}

test("TAS-318: RULES_EQUAL spellings get no rule or app access their target lacks", () => {
  const {lists, app} = rulesAndApp();
  for (const from of S.RULES_EQUAL) {
    const to = S.roleChange(from);
    assert.ok(to, from);
    const gain = lists.filter((l) => l.includes(to) && !l.includes(from));
    assert.deepEqual(gain, [], `${from} -> ${to}: rule lists that hold only the new spelling`);
    assert.equal(app(from), app(to), `${from}: parseRole`);
  }
});

test("TAS-318: a spelling that could widen access needs the matching Auth claim", () => {
  for (const [raw, to] of [["Tech Support", "technical_support"], ["Super Admin", "super-admin"],
    ["Organization Admin", "organization-admin"], ["org-admin", "organization-admin"],
    ["companyadmin", "company-admin"], ["company_supervisor", "supervisor"]]) {
    assert.equal(S.roleChange(raw), to, raw);
    assert.equal(S.changeVerified(raw, to, undefined), false, `${raw} without claim`);
    assert.equal(S.changeVerified(raw, to, "company-admin" === to ? "supervisor" : "hr"), false,
      `${raw} other claim`);
    assert.equal(S.changeVerified(raw, to, to), true, `${raw} with claim ${to}`);
  }
  for (const raw of ["technical-support", "super_admin", "company_hr", "organization_admin"]) {
    assert.equal(S.changeVerified(raw, S.roleChange(raw), undefined), true, raw);
  }
  assert.equal(S.changeVerified("Delegate", "delegate", undefined), true, "field roles only narrow");
});
