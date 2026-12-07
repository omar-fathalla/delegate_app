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

/**
 * Lists in firestore.rules compared with something other than a users role
 * (Grok review, 29 Nov): an invitation's roleToAssign, a notification's
 * delegateUid / target, and the role broadcast target list. Changing
 * users.role never changes what those match.
 */
const NOT_USER_ROLE_LISTS = [
  /rta in\s*$/, /\bdu in\s*$/, /delegateUid in\s*$/, /!\(t in\s*$/,
  /function roleBroadcastTargets\(\) \{\s*return\s*$/,
];

/** Every ['...'] list of users roles in firestore.rules, and the app's parseRole map. */
function rulesAndApp() {
  const root = path.join(__dirname, "..", "..");
  const rules = fs.readFileSync(path.join(root, "firestore.rules"), "utf8");
  const all = [...rules.matchAll(/\[([^[\]]*)\]/g)];
  const skipped = all.filter((m) => NOT_USER_ROLE_LISTS.some((re) => re.test(rules.slice(Math.max(0, m.index - 120), m.index))));
  const lists = all.filter((m) => !skipped.includes(m))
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
  const perPattern = NOT_USER_ROLE_LISTS.map((re) =>
    all.filter((m) => re.test(rules.slice(Math.max(0, m.index - 120), m.index))).length);
  return {lists, app, perPattern};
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

test("TAS-318: only notification / invitation lists are left out of the check", () => {
  // Each pattern must still match: a renamed helper must not drop a users list silently.
  const {perPattern} = rulesAndApp();
  perPattern.forEach((n, i) => assert.ok(n > 0, `${NOT_USER_ROLE_LISTS[i]} matches no list`));
  const rules = fs.readFileSync(path.join(__dirname, "..", "..", "firestore.rules"), "utf8");
  for (const fn of ["companyAdminRoles", "hrRoles", "staffRoleListCompany", "superAdminRoleList", "techRoleList"]) {
    assert.ok(rules.includes(`function ${fn}()`), fn);
  }
});

test("TAS-318: the common legacy company spellings change without a claim (RULES_EQUAL)", () => {
  for (const raw of ["company_admin", "companyadmin", "admin", "company_supervisor", "human_resources",
    "branches_marketing_manager"]) {
    assert.ok(S.RULES_EQUAL.has(raw), raw);
    assert.equal(S.changeVerified(raw, S.roleChange(raw), undefined, undefined), true, raw);
  }
});

test("TAS-318: a spelling that could widen access needs the matching Auth claim", () => {
  for (const [raw, to] of [["Tech Support", "technical_support"], ["Super Admin", "super-admin"],
    ["Organization Admin", "organization-admin"], ["org-admin", "organization-admin"]]) {
    assert.equal(S.roleChange(raw), to, raw);
    assert.equal(S.needsMemberRole(to), false, to);
    assert.equal(S.changeVerified(raw, to, undefined), false, `${raw} without claim`);
    assert.equal(S.changeVerified(raw, to, "hr"), false, `${raw} other claim`);
    assert.equal(S.changeVerified(raw, to, to), true, `${raw} with claim ${to}`);
  }
  for (const raw of ["technical-support", "super_admin", "company_hr", "organization_admin"]) {
    assert.equal(S.changeVerified(raw, S.roleChange(raw), undefined), true, raw);
  }
  assert.equal(S.changeVerified("Delegate", "delegate", undefined), true, "field roles only narrow");
});

test("TAS-318: a company role needs the claim AND a members doc with that role (Grok review)", () => {
  for (const [raw, to] of [["Company Admin", "company-admin"], ["Company-Supervisor", "supervisor"],
    ["Company HR", "hr"], ["Branches Marketing", "branches_marketing"]]) {
    assert.equal(S.roleChange(raw), to, raw);
    assert.ok(!S.RULES_EQUAL.has(raw), raw);
    assert.equal(S.needsMemberRole(to), true, to);
    assert.equal(S.changeVerified(raw, to, undefined, to), false, `${raw} member only`);
    assert.equal(S.changeVerified(raw, to, to, undefined), false, `${raw} claim, no members doc`);
    assert.equal(S.changeVerified(raw, to, to, to === "hr" ? "company_admin" : "hr"), false,
      `${raw} claim + members doc of another role`);
    assert.equal(S.changeVerified(raw, to, to, to), true, `${raw} claim + members doc ${to}`);
  }
  // The members doc may use a legacy spelling of the same role.
  assert.equal(S.changeVerified("Company Admin", "company-admin", "company-admin", "company_admin"), true);
});
