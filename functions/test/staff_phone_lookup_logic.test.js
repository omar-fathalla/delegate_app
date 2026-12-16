const test = require("node:test");
const assert = require("node:assert/strict");
const {
  isStaffRole,
  publicStaffProfile,
  pickStaffProfile,
  staffRoleWeight,
} = require("../lib/staff_phone_lookup_logic");

test("staff lookup accepts canonical and legacy role spellings and rejects delegates", () => {
  assert.equal(isStaffRole("super-admin"), true);
  assert.equal(isStaffRole("super_admin"), true);
  assert.equal(isStaffRole("superadmin"), true);
  assert.equal(isStaffRole("company_hr"), true);
  assert.equal(isStaffRole("account_admin"), true);
  assert.equal(isStaffRole("technical-support"), true);
  assert.equal(isStaffRole("delegate"), false);
  assert.equal(isStaffRole(""), false);
  assert.ok(staffRoleWeight("super_admin") > staffRoleWeight("hr"));
  assert.equal(staffRoleWeight("supervisor"), staffRoleWeight("admin"));
  assert.equal(staffRoleWeight("company_supervisor"), staffRoleWeight("company_admin"));
});

test("public staff profile keeps email and org fields and drops non-staff", () => {
  const profile = publicStaffProfile("uid-1", {
    role: "super_admin",
    email: "omar@example.com",
    displayName: "Omar Fathalla",
    organizationUID: "org",
    companyUID: "comp",
    nationalityID: "secret",
  }, "01508899965");
  assert.equal(profile.uid, "uid-1");
  assert.equal(profile.email, "omar@example.com");
  assert.equal(profile.role, "super_admin");
  assert.equal(profile.phoneNumber, "01508899965");
  assert.equal(profile.organizationUID, "org");
  assert.equal(Object.prototype.hasOwnProperty.call(profile, "nationalityID"), false);
  assert.equal(publicStaffProfile("uid-2", {role: "delegate", email: "d@example.com"}, "010"), null);
  assert.equal(publicStaffProfile("uid-3", {role: "hr"}, "010"), null);
});

test("pickStaffProfile prefers the higher staff role", () => {
  const picked = pickStaffProfile([
    {uid: "hr", role: "hr", email: "hr@example.com"},
    {uid: "sa", role: "super-admin", email: "sa@example.com"},
  ]);
  assert.equal(picked.uid, "sa");
  assert.equal(pickStaffProfile([]), null);
});

// TAS-24: per-IP window.
const {ipWindowNext, callerIp, IP_MAX_LOOKUPS, IP_WINDOW_MS} = require("../lib/staff_phone_lookup_logic");

test("ip window allows IP_MAX_LOOKUPS then blocks until the window ends", () => {
  let s = null;
  const t0 = 1_000_000;
  for (let i = 1; i <= IP_MAX_LOOKUPS; i++) {
    s = ipWindowNext(s, t0 + i);
    assert.equal(s.allowed, true, `lookup ${i}`);
  }
  const blocked = ipWindowNext(s, t0 + IP_MAX_LOOKUPS + 1);
  assert.equal(blocked.allowed, false);
  assert.ok(blocked.retryAfterSeconds > 0);
  const later = ipWindowNext(blocked, t0 + IP_WINDOW_MS + 5);
  assert.equal(later.allowed, true);
  assert.equal(later.count, 1);
});

// TAS-571: Google appends the real client IP at the end of X-Forwarded-For;
// anything before it is client-supplied and must not pick the bucket.
test("callerIp takes the last forwarded hop, never a spoofed first hop", () => {
  assert.equal(callerIp({"x-forwarded-for": "203.0.113.77, 198.51.100.9"}), "198.51.100.9");
  assert.equal(callerIp({"x-forwarded-for": "198.51.100.9"}), "198.51.100.9");
  assert.equal(callerIp({"x-forwarded-for": "1.1.1.1, 2.2.2.2, 2001:db8::1"}), "2001:db8::1");
  assert.equal(callerIp({"x-forwarded-for": ["203.0.113.77", "198.51.100.9"]}), "198.51.100.9");
});

test("callerIp: a missing or malformed header is one shared \"unknown\" bucket, never empty", () => {
  assert.equal(callerIp({}), "unknown");
  assert.equal(callerIp(undefined), "unknown");
  assert.equal(callerIp({"x-forwarded-for": ""}), "unknown");
  assert.equal(callerIp({"x-forwarded-for": "198.51.100.9, not-an-ip"}), "unknown");
  assert.equal(callerIp({"x-forwarded-for": " , "}), "unknown");
});

test("callerIp ignores the socket ip (Express takes it from the first hop)", () => {
  assert.equal(callerIp.length, 1);
  assert.equal(callerIp({}, "9.9.9.9"), "unknown");
});

// TAS-314: a signed-out caller gets the email only.
const {lookupCallerOf, callerOwnsProfile, staffLookupResponse} = require("../lib/staff_phone_lookup_logic");

function fullProfile() {
  return publicStaffProfile("uid-1", {
    role: "organization_admin",
    email: "Owner@Example.com",
    displayName: "Owner",
    organizationUID: "org-1",
    organizationName: "Chain",
    companyUID: "co-1",
    companyName: "Company",
  }, "01500000001");
}

test("TAS-314: signed-out caller gets only the email", () => {
  const body = staffLookupResponse(fullProfile(), lookupCallerOf(undefined));
  assert.deepEqual(body, {email: "Owner@Example.com"});
  for (const key of ["uid", "role", "displayName", "organizationUID", "organizationName", "companyUID", "companyName", "phoneNumber"]) {
    assert.equal(Object.prototype.hasOwnProperty.call(body, key), false, key);
  }
});

test("TAS-314: anonymous and other signed-in callers get only the email", () => {
  const anon = lookupCallerOf({uid: "anon", token: {firebase: {sign_in_provider: "anonymous"}}});
  assert.equal(anon.anonymous, true);
  assert.deepEqual(staffLookupResponse(fullProfile(), anon), {email: "Owner@Example.com"});
  // Anonymous never owns, even with the same uid.
  const anonSameUid = lookupCallerOf({uid: "uid-1", token: {firebase: {sign_in_provider: "anonymous"}}});
  assert.equal(callerOwnsProfile(fullProfile(), anonSameUid), false);
  const other = lookupCallerOf({uid: "uid-9", token: {email: "other@example.com", firebase: {sign_in_provider: "password"}}});
  assert.deepEqual(staffLookupResponse(fullProfile(), other), {email: "Owner@Example.com"});
  const noEmail = lookupCallerOf({uid: "uid-9", token: {}});
  assert.equal(callerOwnsProfile(fullProfile(), noEmail), false);
});

test("TAS-314: the signed-in owner gets the full profile (by uid or by email)", () => {
  const byUid = lookupCallerOf({uid: "uid-1", token: {firebase: {sign_in_provider: "password"}}});
  assert.equal(staffLookupResponse(fullProfile(), byUid).role, "organization_admin");
  const byEmail = lookupCallerOf({uid: "auth-x", token: {email: " owner@example.COM ", firebase: {sign_in_provider: "password"}}});
  const body = staffLookupResponse(fullProfile(), byEmail);
  assert.equal(body.uid, "uid-1");
  assert.equal(body.organizationName, "Chain");
  assert.equal(body.companyUID, "co-1");
});

test("TAS-314: lookupCallerOf rejects malformed auth", () => {
  assert.equal(lookupCallerOf(null), null);
  assert.equal(lookupCallerOf({}), null);
  assert.equal(lookupCallerOf({uid: ""}), null);
  assert.deepEqual(lookupCallerOf({uid: "u"}), {uid: "u", email: "", anonymous: false});
});

// TAS-572: only the account's own owner skips the per-IP window.
test("countsAgainstIpWindow: only the owner of the account is free", () => {
  const {countsAgainstIpWindow, lookupCallerOf} = require("../lib/staff_phone_lookup_logic");
  const profile = {uid: "staff-1", email: "hr@example.com", role: "hr", displayName: "", phoneNumber: "01000000000",
    organizationUID: "", organizationName: "", companyUID: "", companyName: ""};
  const pw = (uid, email) => lookupCallerOf({uid, token: {email, firebase: {sign_in_provider: "password"}}});
  // signed out and anonymous count
  assert.equal(countsAgainstIpWindow(profile, null), true);
  assert.equal(countsAgainstIpWindow(profile, lookupCallerOf({uid: "anon", token: {firebase: {sign_in_provider: "anonymous"}}})), true);
  // the owner (uid or email) is free
  assert.equal(countsAgainstIpWindow(profile, pw("staff-1", "")), false);
  assert.equal(countsAgainstIpWindow(profile, pw("other-uid", "HR@example.com")), false);
  // a self-registered email/password account and a delegate custom token count
  assert.equal(countsAgainstIpWindow(profile, pw("self-reg", "attacker@example.com")), true);
  assert.equal(countsAgainstIpWindow(profile, lookupCallerOf({uid: "dlg_1", token: {firebase: {sign_in_provider: "custom"}}})), true);
  // no staff account for the phone counts, even signed in
  assert.equal(countsAgainstIpWindow(null, pw("staff-1", "hr@example.com")), true);
});

// TAS-998: an account with no name must not become «Admin» when it is a
// marketing role (the app shows the role name instead).
function nameOf(role, names) {
  return publicStaffProfile("uid-n", {role, email: "n@example.com", ...names}, "010").displayName;
}

test("TAS-998: empty-name marketing roles get an empty displayName", () => {
  const empty = {displayName: "", fullName: "  ", firstName: "", lastName: ""};
  for (const role of [
    "marketing",
    "marketing_promotion",
    "marketing-promotion",
    "marketingPromotion",
    "branches_marketing_manager",
    "branches-marketing-manager",
    "branchesMarketingManager",
    "branches_marketing",
  ]) {
    assert.equal(nameOf(role, empty), "", role);
  }
});

test("TAS-998: empty-name non-marketing staff still get Admin", () => {
  for (const role of ["admin", "company_admin", "super_admin", "hr", "supervisor"]) {
    assert.equal(nameOf(role, {}), "Admin", role);
  }
});

test("TAS-998: firstName + lastName are used when display names are empty", () => {
  assert.equal(nameOf("marketing", {firstName: " Sara ", lastName: "Ali"}), "Sara Ali");
  assert.equal(nameOf("admin", {firstName: "Sara"}), "Sara");
  assert.equal(nameOf("marketing", {lastName: "Ali"}), "Ali");
});

test("TAS-998: displayName / fullName / name win over firstName + lastName", () => {
  assert.equal(nameOf("marketing", {displayName: "Mona", firstName: "Sara", lastName: "Ali"}), "Mona");
  assert.equal(nameOf("marketing", {fullName: "Mona Adel", firstName: "Sara"}), "Mona Adel");
  assert.equal(nameOf("admin", {name: "Omar"}), "Omar");
});
