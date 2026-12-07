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

const ROOT = path.join(__dirname, "..", "..");
/** Both rules files (Grok review, 7 Dec: storage.rules has users role lists too). */
const RULES_FILES = ["firestore.rules", "storage.rules"];
const readRules = (f) => fs.readFileSync(path.join(ROOT, f), "utf8");

/** Every ['...'] list of users roles in the rules files, and the app's parseRole map. */
function rulesAndApp() {
  const root = ROOT;
  const rules = readRules("firestore.rules");
  const all = [...rules.matchAll(/\[([^[\]]*)\]/g)];
  const skipped = all.filter((m) => NOT_USER_ROLE_LISTS.some((re) => re.test(rules.slice(Math.max(0, m.index - 120), m.index))));
  const toList = (m) => [...m[1].matchAll(/'([^']*)'/g)].map((x) => x[1]);
  // storage.rules has no notification / invitation lists: every list counts.
  const storageLists = [...readRules("storage.rules").matchAll(/\[([^[\]]*)\]/g)].map(toList);
  const lists = [...all.filter((m) => !skipped.includes(m)).map(toList), ...storageLists].filter((l) => l.length);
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

/**
 * Comparisons with == / != against one spelling (Grok review, 7 Dec). Each
 * one left here is not a check of what the users doc's holder may do:
 *  - rta == '...': an invitation's roleToAssign;
 *  - d.role != 'super-admin' || sa: the role field of an invitation;
 *  - newRoleOk: which spelling a client may write into a users doc. A doc
 *    still on "super_admin" cannot be written by any client today; after the
 *    change it can again under the usual users rules. That gives its holder
 *    no read or role it lacked (super admins pass superAdminRoleList with
 *    both spellings).
 */
const NOT_USER_ROLE_COMPARES = [
  /\brta == '[^']*'/,
  /\bd\.role != 'super-admin' \|\| sa\b/,
  /return r == 'super-admin' \|\| normRoleStr\(r\) != 'superadmin'/,
];

/** Lines in the rules files that compare something with == / != to one of these spellings. */
function equalityLines(spellings) {
  const out = [];
  for (const f of RULES_FILES) {
    readRules(f).split("\n").forEach((line, i) => {
      for (const sp of spellings) {
        const q = `'${sp}'`;
        const e = q.replace(/[.*+?^${}()|[\]\\-]/g, "\\$&");
        if (new RegExp(`(==|!=)\\s*${e}|${e}\\s*(==|!=)`).test(line)) {
          out.push(`${f}:${i + 1}: ${line.trim()}`);
        }
      }
    });
  }
  return out;
}

test("TAS-318: no rule compares a users role to a RULES_EQUAL target with == (Grok review)", () => {
  const targets = [...new Set([...S.RULES_EQUAL].map((r) => S.roleChange(r)))];
  const hits = equalityLines(targets);
  const users = hits.filter((h) => !NOT_USER_ROLE_COMPARES.some((re) => re.test(h)));
  assert.deepEqual(users, [], "a == on a users role gives the new spelling access the old one lacks");
  // Each exception must still match: a rewritten line must be looked at again.
  NOT_USER_ROLE_COMPARES.forEach((re) => assert.ok(hits.some((h) => re.test(h)), `${re} matches no line`));
});

test("TAS-318: storage.rules lists are part of the RULES_EQUAL check", () => {
  const {lists} = rulesAndApp();
  // isStorageGlobalRole / isStorageCompanyStaffRole lists are in.
  assert.ok(lists.some((l) => l.includes("SUPER_ADMIN")), "storage global list");
  assert.ok(lists.some((l) => l.includes("org-admin") && l.includes("company_hr")), "storage company list");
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

/** Auth custom claims as the claims sync writes them. */
const cl = (role, org = "", co = "") => ({role, orgId: org, organizationId: org, companyId: co});
const O1 = {organizationUID: "o1"};
const C1 = {organizationUID: "o1", companyUID: "c1"};

test("TAS-318: a spelling that could widen access needs the matching Auth claims", () => {
  for (const [raw, to, doc, org] of [["Tech Support", "technical_support", {}, ""],
    ["Super Admin", "super-admin", {}, ""], ["Organization Admin", "organization-admin", O1, "o1"],
    ["org-admin", "organization-admin", O1, "o1"]]) {
    assert.equal(S.roleChange(raw), to, raw);
    assert.equal(S.needsMemberRole(to), false, to);
    assert.equal(S.changeVerified(raw, to, undefined, undefined, doc), false, `${raw} without claim`);
    assert.equal(S.changeVerified(raw, to, cl("hr", org, "c1"), undefined, doc), false, `${raw} other claim`);
    assert.equal(S.changeVerified(raw, to, cl(to, org), undefined, doc), true, `${raw} with claims ${to}`);
  }
  for (const raw of ["technical-support", "super_admin", "company_hr", "organization_admin"]) {
    assert.equal(S.changeVerified(raw, S.roleChange(raw), undefined), true, raw);
  }
  assert.equal(S.changeVerified("Delegate", "delegate", undefined), true, "field roles only narrow");
});

test("TAS-318: the claims must name the users doc's chain and company (Grok review, 7 Dec)", () => {
  // organization-admin of chain X does not prove "Organization Admin" on chain Y:
  // the rules read the chain from the users doc.
  const to = "organization-admin";
  assert.equal(S.changeVerified("Organization Admin", to, cl(to, "o2"), undefined, O1), false, "other chain");
  assert.equal(S.changeVerified("Organization Admin", to, cl(to, ""), undefined, O1), false, "no chain in claims");
  assert.equal(S.changeVerified("Organization Admin", to, cl(to, "o1"), undefined, {}), false, "no chain on doc");
  assert.equal(S.changeVerified("Organization Admin", to, cl(to, "o1"), undefined, O1), true, "same chain");
  // organizationId on the doc counts like organizationUID (desiredFromDoc).
  assert.equal(S.changeVerified("Organization Admin", to, cl(to, "o1"), undefined, {organizationId: "o1"}), true);
  // A company role: the company must match too, even with a members doc of that role.
  assert.equal(S.changeVerified("Company Admin", "company-admin", cl("company-admin", "o1", "c2"),
    "company-admin", C1), false, "other company");
  assert.equal(S.changeVerified("Company Admin", "company-admin", cl("company-admin", "o2", "c1"),
    "company-admin", C1), false, "other chain");
  // A global role's claims carry no chain; one that does is not what the sync writes.
  assert.equal(S.changeVerified("Super Admin", "super-admin", cl("super-admin", "o1"), undefined, O1), false);
  assert.equal(S.changeVerified("Super Admin", "super-admin", cl("super-admin"), undefined, O1), true);
  // Old claim spellings are read like the sync reads them (currentStaffClaims).
  assert.equal(S.changeVerified("Organization Admin", to, {role: "organization_admin", organizationId: "o1"},
    undefined, O1), true);
});

test("TAS-318: a company role needs the claims AND a members doc with that role (Grok review)", () => {
  for (const [raw, to] of [["Company Admin", "company-admin"], ["Company-Supervisor", "supervisor"],
    ["Company HR", "hr"], ["Branches Marketing", "branches_marketing"]]) {
    const c = cl(to, "o1", "c1");
    assert.equal(S.roleChange(raw), to, raw);
    assert.ok(!S.RULES_EQUAL.has(raw), raw);
    assert.equal(S.needsMemberRole(to), true, to);
    assert.equal(S.changeVerified(raw, to, undefined, to, C1), false, `${raw} member only`);
    assert.equal(S.changeVerified(raw, to, c, undefined, C1), false, `${raw} claim, no members doc`);
    assert.equal(S.changeVerified(raw, to, c, to === "hr" ? "company_admin" : "hr", C1), false,
      `${raw} claim + members doc of another role`);
    assert.equal(S.changeVerified(raw, to, c, to, C1), true, `${raw} claim + members doc ${to}`);
  }
  // The members doc may use a legacy spelling of the same role.
  assert.equal(S.changeVerified("Company Admin", "company-admin", cl("company-admin", "o1", "c1"),
    "company_admin", C1), true);
});

test("TAS-723: fake test data is counted seed-legacy and planned only with --include-fake", async () => {
  const doc = (id, data) => ({id, data: () => data, get: (k) => data[k],
    ref: {path: `users/${id}`}, updateTime: {}});
  const docs = [
    doc("real-hr", {role: "company_hr", organizationUID: "o1", companyUID: "c1"}),
    doc("seed-hr", {role: "company_hr", organizationUID: "o1", companyUID: "c1",
      seedTag: "tashil-dev-hr-web-fake-v1", fake: true}),
    doc("fixture-sup", {role: "company_supervisor", isFake: true}),
    doc("seed-fine", {role: "hr", fake: true}),
  ];
  const db = {collection: () => ({select: () => ({get: async () => ({size: docs.length, docs})})})};
  const noClaims = async () => new Map();

  const p = await S.plan(db, noClaims);
  assert.deepEqual(p.rows.map((r) => r.path), ["users/real-hr"]);
  assert.deepEqual(p.seedLegacy, {"\"company_hr\" -> hr": 1, "\"company_supervisor\" -> supervisor": 1});
  assert.equal(p.unchanged, 1);

  const all = await S.plan(db, noClaims, S.memberRole, {includeFake: true});
  assert.deepEqual(all.rows.map((r) => r.path).sort(), ["users/fixture-sup", "users/real-hr", "users/seed-hr"]);
  assert.deepEqual(all.seedLegacy, {});

  assert.equal(S.isFakeDoc({fake: true}), true);
  assert.equal(S.isFakeDoc({isFake: true}), true);
  assert.equal(S.isFakeDoc({fake: "true"}), false);
  assert.equal(S.isFakeDoc({seedTag: "x"}), false);
  assert.equal(S.isFakeDoc(undefined), false);
  assert.equal(S.parseArgs(["--project", "tashil-dev", "--include-fake"]).includeFake, true);
});
