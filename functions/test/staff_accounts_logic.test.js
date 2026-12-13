const test = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/staff_accounts_logic");

const T = (role, org = "o1", co = "c1") => ({role, organizationUID: org, companyUID: co});

test("super-admin creates any non-super staff role; never super-admin", () => {
  const sa = {role: "super-admin"};
  for (const r of ["organization-admin", "company-admin", "hr", "technical_support", "Supervisor"]) {
    assert.equal(L.decideStaffCreate(sa, T(r)).ok, true, r);
  }
  for (const r of ["super-admin", "super_admin", "superadmin"]) {
    assert.equal(L.decideStaffCreate(sa, T(r)).ok, false, r);
  }
});

test("staff-only: delegate/promoter/unknown roles are refused (delegates unchanged)", () => {
  for (const r of ["delegate", "promoter", "", "random"]) {
    assert.deepEqual(L.decideStaffCreate({role: "super-admin"}, T(r)), {ok: false, reason: "not_staff_role"});
  }
});

test("org-admin: own org only, no org-admin or tech support", () => {
  const oa = {role: "organization-admin", organizationUID: "o1"};
  assert.equal(L.decideStaffCreate(oa, T("company-admin")).ok, true);
  assert.equal(L.decideStaffCreate(oa, T("company-admin", "o2")).ok, false);
  assert.equal(L.decideStaffCreate(oa, T("organization-admin")).ok, false);
  assert.equal(L.decideStaffCreate(oa, T("technical-support")).ok, false);
});

test("company admin: own company, supervisor/HR only (rules companyCanGrant)", () => {
  const c = {role: "company-admin", organizationUID: "o1", companyUID: "c1"};
  for (const r of ["supervisor", "company_supervisor", "hr", "company-hr"]) assert.equal(L.decideStaffCreate(c, T(r)).ok, true, r);
  assert.equal(L.decideStaffCreate(c, T("hr", "o1", "c2")).reason, "out_of_scope");
  for (const r of ["company-admin", "marketing", "branches_marketing_manager", "accountant", "organization-admin"]) {
    assert.equal(L.decideStaffCreate(c, T(r)).ok, false, r);
  }
});

test("supervisor / HR: no staff role at all (field roles only, via the delegate flow)", () => {
  for (const role of ["Supervisor", "company_supervisor", "hr", "company-hr", "human_resources"]) {
    const c = {role, organizationUID: "o1", companyUID: "c1"};
    for (const r of ["marketing", "branches_marketing_manager", "accountant", "hr", "supervisor", "company-admin", "organization-admin"]) {
      assert.equal(L.decideStaffCreate(c, T(r)).ok, false, `${role}->${r}`);
    }
  }
});

test("company-admin target needs a company, even for super-admin / org-admin", () => {
  assert.equal(L.decideStaffCreate({role: "organization-admin", organizationUID: "o1"}, T("company-admin", "o1", "")).reason, "company_required");
  assert.equal(L.decideStaffCreate({role: "super-admin"}, T("company-admin", "o1", "")).reason, "company_required");
});

test("kill switch is off unless STAFF_CREATE_ENABLED is exactly true", () => {
  assert.equal(L.staffCreateEnabled({}), false);
  assert.equal(L.staffCreateEnabled({STAFF_CREATE_ENABLED: "1"}), false);
  assert.equal(L.staffCreateEnabled({STAFF_CREATE_ENABLED: "true"}), true);
});

test("inactive, missing or field callers are refused", () => {
  assert.equal(L.decideStaffCreate(null, T("hr")).ok, false);
  assert.equal(L.decideStaffCreate({role: "super-admin", isActive: false}, T("hr")).ok, false);
  assert.equal(L.decideStaffCreate({role: "delegate", organizationUID: "o1", companyUID: "c1"}, T("hr")).ok, false);
});

test("rate limit: 5 per hour per caller", () => {
  let s; const now = 1e12;
  for (let i = 0; i < 5; i++) { s = L.nextRate(s, now); assert.ok(s); }
  assert.equal(L.nextRate(s, now + 1000), null);
  assert.deepEqual(L.nextRate(s, now + L.SETUP_RATE_WINDOW_MS), {count: 1, windowStart: now + L.SETUP_RATE_WINDOW_MS});
});

test("claimInvite checks", () => {
  const inv = {email: "A@x.com", roleToAssign: "company-admin", organizationId: "o", companyId: "c", status: "pending"};
  const u = {email: "a@x.com", emailVerified: true};
  assert.deepEqual(L.decideClaim(inv, u, 1, 2), {ok: true});
  // TAS-68: the invite link proves the email; an unverified email may claim.
  assert.equal(L.decideClaim(inv, {...u, emailVerified: false}, 1, 2).ok, true);
  assert.equal(L.decideClaim({...inv, status: "claimed"}, u, 1, 2).reason, "invite_not_pending");
  assert.equal(L.decideClaim(inv, u, 3, 2).reason, "invite_expired");
  assert.equal(L.decideClaim(inv, {...u, email: "b@x.com"}, 1, 2).reason, "email_mismatch");
  assert.equal(L.decideClaim({...inv, roleToAssign: "super-admin"}, u, 1, 2).reason, "role_not_allowed");
  assert.equal(L.decideClaim({...inv, companyId: ""}, u, 1, 2).reason, "invite_invalid");
  assert.equal(L.decideClaim(undefined, u, 1, 2).reason, "invite_not_found");
  assert.equal(L.decideClaim({...inv, claimedBy: "zz"}, u, 1, 2).reason, "invite_already_claimed");
  assert.equal(L.decideClaim({...inv, claimedByUid: "zz"}, u, 1, 2).reason, "invite_already_claimed");
  // the extra `role` key is ignored; only roleToAssign decides
  assert.deepEqual(L.decideClaim({...inv, role: "organization-admin"}, u, 1, 2), {ok: true});
  assert.equal(L.decideClaim({...inv, roleToAssign: "technical_support"}, u, 1, 2).reason, "role_not_allowed");
});

test("setup email escapes the name and never carries a password", () => {
  const m = L.setupEmail("<b>x</b>", "https://example.test/a?b=1&c=2");
  assert.ok(!m.html.includes("<b>x</b>"));
  assert.ok(m.html.includes("&amp;c=2"));
  assert.ok(!/password|كلمة السر المؤقتة/i.test(m.html));
});

test("TAS-17: registerInvitedAdmin only for a pending, unexpired admin invite with a usable password", () => {
  const inv = {status: "pending", email: "New@X.test", roleToAssign: "company-admin", organizationId: "o1", companyId: "c1"};
  const pw = "longenough";
  assert.deepEqual(L.decideInviteRegistration(inv, pw, 1, 2), {ok: true});
  assert.deepEqual(L.decideInviteRegistration({...inv, roleToAssign: "org-admin", companyId: ""}, pw, 1, 2), {ok: true});
  // password
  assert.equal(L.decideInviteRegistration(inv, "short", 1, 2).reason, "weak_password");
  assert.equal(L.decideInviteRegistration(inv, "x".repeat(129), 1, 2).reason, "weak_password");
  assert.equal(L.decideInviteRegistration(inv, 12345678, 1, 2).reason, "weak_password");
  assert.equal(L.decideInviteRegistration(inv, undefined, 1, 2).reason, "weak_password");
  // invite state
  assert.equal(L.decideInviteRegistration(undefined, pw, 1, 2).reason, "invite_not_found");
  assert.equal(L.decideInviteRegistration({...inv, status: "claimed"}, pw, 1, 2).reason, "invite_not_pending");
  assert.equal(L.decideInviteRegistration({...inv, claimedByUid: "u"}, pw, 1, 2).reason, "invite_already_claimed");
  assert.equal(L.decideInviteRegistration(inv, pw, 5, 2).reason, "invite_expired");
  assert.equal(L.decideInviteRegistration(inv, pw, 1, null).reason, "invite_expired");
  // what the invite grants
  assert.equal(L.decideInviteRegistration({...inv, roleToAssign: "super-admin"}, pw, 1, 2).reason, "role_not_allowed");
  assert.equal(L.decideInviteRegistration({...inv, roleToAssign: "hr"}, pw, 1, 2).reason, "role_not_allowed");
  assert.equal(L.decideInviteRegistration({...inv, organizationId: ""}, pw, 1, 2).reason, "invite_invalid");
  assert.equal(L.decideInviteRegistration({...inv, companyId: ""}, pw, 1, 2).reason, "invite_invalid");
  assert.equal(L.decideInviteRegistration({...inv, email: "not-an-email"}, pw, 1, 2).reason, "invite_invalid");
});

test("TAS-471: adminCounterPath picks the scope of an organization / company admin only", () => {
  assert.equal(L.adminCounterPath(T("organization-admin")), "organizations/o1");
  assert.equal(L.adminCounterPath(T("org_admin")), "organizations/o1");
  assert.equal(L.adminCounterPath(T("organizationAdmin")), "organizations/o1");
  assert.equal(L.adminCounterPath(T("company-admin")), "organizations/o1/companies/c1");
  assert.equal(L.adminCounterPath(T("admin")), "organizations/o1/companies/c1");
  for (const r of ["hr", "supervisor", "technical_support", "super-admin"]) {
    assert.equal(L.adminCounterPath(T(r)), null, r);
  }
  assert.equal(L.adminCounterPath(T("company-admin", "o1", "")), null);
  assert.equal(L.adminCounterPath(T("organization-admin", "bad/id")), null);
});

test("TAS-511: scopeBlockReason", () => {
  assert.equal(L.scopeBlockReason([{exists: true}]), null);
  assert.equal(L.scopeBlockReason([{exists: true, status: "Active"}, {exists: true}]), null);
  assert.equal(L.scopeBlockReason([{exists: false}]), "scope_not_found");
  assert.equal(L.scopeBlockReason([{exists: true, status: "deleting"}, {exists: true}]), "scope_deleting");
  assert.equal(L.scopeBlockReason([{exists: true}, {exists: true, status: "deleting"}]), "scope_deleting");
  assert.equal(L.scopeBlockReason([{exists: true}, {exists: false}]), "scope_not_found");
});

test("TAS-515: invite ids must be usable document ids (no '/', no surrounding spaces)", () => {
  const pw = "Passw0rd!Passw0rd";
  const org = {email: "a@tashil-dev.test", roleToAssign: "org-admin", organizationId: "o1", status: "pending"};
  const co = {...org, roleToAssign: "company-admin", companyId: "c1"};
  const user = {email: "a@tashil-dev.test", emailVerified: true};
  for (const bad of [{...org, organizationId: "a/b"}, {...co, companyId: "c/d"}, {...org, organizationId: " o1"}]) {
    assert.equal(L.decideInviteRegistration(bad, pw, 1, 2).reason, "invite_invalid", JSON.stringify(bad));
    assert.equal(L.decideClaim(bad, user, 1, 2).reason, "invite_invalid", JSON.stringify(bad));
  }
  // An org-admin invite ignores companyId, even a broken one.
  assert.equal(L.decideInviteRegistration({...org, companyId: "c/d"}, pw, 1, 2).ok, true);
  assert.equal(L.decideClaim({...org, companyId: "c/d"}, user, 1, 2).ok, true);
  assert.deepEqual(L.inviteScope({...org, companyId: "c/d"}), {organizationId: "o1", companyId: null});
  assert.deepEqual(L.inviteScope(co), {organizationId: "o1", companyId: "c1"});
  assert.equal(L.inviteScope({...co, companyId: ""}), null);
});

test("TAS-686: orphan invite account = password only, no claims, no profile, enabled", () => {
  const base = {customClaims: null, providerIds: ["password"], disabled: false, hasProfile: false,
    hasMembership: false, emailHasProfile: false};
  assert.equal(L.isOrphanInviteAccount(base), true);
  assert.equal(L.isOrphanInviteAccount({...base, customClaims: {}}), true);
  // Never touched: a profile, any claim, disabled, another or no provider.
  assert.equal(L.isOrphanInviteAccount({...base, hasProfile: true}), false);
  assert.equal(L.isOrphanInviteAccount({...base, customClaims: {role: "company-admin"}}), false);
  assert.equal(L.isOrphanInviteAccount({...base, customClaims: {role: "delegate"}}), false);
  assert.equal(L.isOrphanInviteAccount({...base, disabled: true}), false);
  assert.equal(L.isOrphanInviteAccount({...base, providerIds: []}), false);
  assert.equal(L.isOrphanInviteAccount({...base, providerIds: ["phone"]}), false);
  assert.equal(L.isOrphanInviteAccount({...base, providerIds: ["password", "google.com"]}), false);
  // An old-flow admin: claimed invite / members doc, or a users doc with its email under another id.
  assert.equal(L.isOrphanInviteAccount({...base, hasMembership: true}), false);
  assert.equal(L.isOrphanInviteAccount({...base, emailHasProfile: true}), false);
});

test("TAS-691: orphanRefusalReason gives the first reason in a fixed order, null for an orphan", () => {
  const base = {customClaims: null, providerIds: ["password"], disabled: false,
    hasProfile: false, hasMembership: false, emailHasProfile: false};
  assert.equal(L.orphanRefusalReason(base), null);
  assert.equal(L.orphanRefusalReason({...base, customClaims: {}}), null);
  assert.equal(L.orphanRefusalReason({...base, disabled: true}), "disabled");
  assert.equal(L.orphanRefusalReason({...base, customClaims: {role: "company-admin"}}), "claims");
  assert.equal(L.orphanRefusalReason({...base, providerIds: []}), "provider");
  assert.equal(L.orphanRefusalReason({...base, providerIds: ["phone"]}), "provider");
  assert.equal(L.orphanRefusalReason({...base, providerIds: ["password", "google.com"]}), "provider");
  assert.equal(L.orphanRefusalReason({...base, hasProfile: true}), "hasProfile");
  assert.equal(L.orphanRefusalReason({...base, emailHasProfile: true}), "emailHasProfile");
  assert.equal(L.orphanRefusalReason({...base, hasMembership: true}), "hasMembership");
  // Several reasons: the first one only.
  const all = {customClaims: {role: "x"}, providerIds: ["phone"], disabled: true,
    hasProfile: true, hasMembership: true, emailHasProfile: true};
  assert.equal(L.orphanRefusalReason(all), "disabled");
  assert.equal(L.orphanRefusalReason({...all, disabled: false}), "claims");
  assert.equal(L.orphanRefusalReason({...all, disabled: false, customClaims: null}), "provider");
  assert.equal(L.orphanRefusalReason({...all, disabled: false, customClaims: null, providerIds: ["password"]}),
    "hasProfile");
  assert.equal(L.orphanRefusalReason({...base, emailHasProfile: true, hasMembership: true}), "emailHasProfile");
  // The verdict did not change.
  for (const v of [base, {...base, disabled: true}, {...base, providerIds: []}, {...base, hasMembership: true}, all]) {
    assert.equal(L.isOrphanInviteAccount(v), L.orphanRefusalReason(v) === null);
  }
});

test("TAS-723: a new staff account stores the claim spelling of its role", () => {
  const cases = {
    "company_supervisor": "supervisor",
    "Company_HR": "hr",
    "company-hr": "hr",
    "human_resources": "hr",
    "company_admin": "company-admin",
    "companyadmin": "company-admin",
    "admin": "company-admin",
    "organization_admin": "organization-admin",
    "technical-support": "technical_support",
    "marketingPromotion": "marketing_promotion",
    "branches_marketing_manager": "branches_marketing",
    " hr ": "hr",
    "supervisor": "supervisor",
  };
  for (const [input, want] of Object.entries(cases)) {
    assert.equal(L.storedStaffRole(input), want, input);
  }
  // Every stored spelling is one the create decision still accepts.
  const sa = {role: "super-admin"};
  for (const input of Object.keys(cases)) {
    const t = T(input);
    assert.equal(L.decideStaffCreate(sa, T(L.storedStaffRole(input), t.organizationUID, t.companyUID)).ok,
      L.decideStaffCreate(sa, t).ok, input);
  }
});
