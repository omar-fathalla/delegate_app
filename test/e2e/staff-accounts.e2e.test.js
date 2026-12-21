/**
 * createStaffUser / resendStaffSetupLink / claimInvite against the Auth +
 * Firestore emulators (handlers run in-process via the v1 callable .run()).
 * Staff accounts only; delegate login is covered by delegate-login.e2e.
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const {deleteApp, getApps} = require("../../functions/node_modules/firebase-admin/lib/app");
const {getAuth} = require("../../functions/node_modules/firebase-admin/lib/auth");
const {getFirestore, Timestamp} = require("../../functions/node_modules/firebase-admin/lib/firestore");

let fn; let db;
// TAS-23: the callables read the caller role and scope from the token claims.
const CLAIMS = {
  sa: {role: "super-admin"},
  ca: {role: "company-admin", orgId: "o1", companyId: "c1"},
  sup: {role: "supervisor", orgId: "o1", companyId: "c1"},
  hr2: {role: "hr", orgId: "o1", companyId: "c1"},
  del: {role: "delegate"},
};
const ctx = (uid, extra = {}) => ({auth: {uid, token: {firebase: {sign_in_provider: "password"}, ...(CLAIMS[uid] || {}), ...extra}}, rawRequest: {headers: {}}});

test.before(async () => {
  process.env.STAFF_CREATE_ENABLED = "true";
  fn = require("../../functions/lib/index.js");
  db = getFirestore();
  await db.doc("organizations/o1").set({name: "O"});
  await db.doc("organizations/o1/companies/c1").set({name: "C"});
  await db.doc("users/sa").set({role: "super-admin"});
  await db.doc("users/ca").set({role: "company-admin", organizationUID: "o1", companyUID: "c1"});
  await db.doc("users/sup").set({role: "supervisor", organizationUID: "o1", companyUID: "c1"});
  await db.doc("users/hr2").set({role: "hr", organizationUID: "o1", companyUID: "c1"});
  await db.doc("users/del").set({role: "delegate", organizationUID: "o1", companyUID: "c1"});
});
test.after(async () => { await Promise.all(getApps().map((a) => deleteApp(a))); });

async function code(p) { try { await p; return "ok"; } catch (e) { return e.details?.reason || e.code; } }

test("super-admin creates staff: Auth user with no password, no password in Firestore, link only in mail", async () => {
  const r = await fn.createStaffUser.run({email: "New.HR@Example.com", phoneNumber: "01234567890",
    displayName: "HR", role: "hr", organizationUID: "o1", companyUID: "c1"}, ctx("sa"));
  assert.deepEqual(Object.keys(r), ["uid"]);
  const u = await getAuth().getUser(r.uid);
  assert.equal(u.email, "new.hr@example.com");
  assert.equal(u.passwordHash, undefined);
  const doc = (await db.doc(`users/${r.uid}`).get()).data();
  for (const k of ["password", "temporaryPassword", "tempPassword"]) assert.equal(doc[k], undefined);
  assert.equal(doc.role, "hr");
  // TAS-23: the new account gets its role claims from the server.
  assert.deepEqual(u.customClaims, {role: "hr", orgId: "o1", organizationId: "o1", companyId: "c1"});
  const mail = await db.collection("mail").where("to", "array-contains", "new.hr@example.com").get();
  assert.equal(mail.size, 1);
  assert.ok(mail.docs[0].data().message.html.includes("oobCode"));
  assert.equal(await code(fn.createStaffUser.run({email: "x2@example.com", phoneNumber: "01234567890",
    displayName: "D", role: "hr", organizationUID: "o1", companyUID: "c1"}, ctx("sa"))), "phone_taken");
  assert.equal(await code(fn.resendStaffSetupLink.run({uid: r.uid}, ctx("ca"))), "ok");
});

test("scope and staff-only checks", async () => {
  const base = {phoneNumber: "01200000001", displayName: "X", organizationUID: "o1", companyUID: "c1"};
  assert.equal(await code(fn.createStaffUser.run({...base, email: "a@e.com", role: "super-admin"}, ctx("sa"))), "super_admin_not_creatable");
  assert.equal(await code(fn.createStaffUser.run({...base, email: "b@e.com", role: "delegate"}, ctx("sa"))), "not_staff_role");
  assert.equal(await code(fn.createStaffUser.run({...base, email: "c@e.com", role: "company-admin"}, ctx("ca"))), "role_not_allowed");
  assert.equal(await code(fn.createStaffUser.run({...base, email: "d@e.com", role: "hr"}, ctx("del"))), "caller_not_allowed");
  assert.equal(await code(fn.createStaffUser.run({...base, email: "e@e.com", role: "hr"}, {rawRequest: {headers: {}}})), "sign_in_required");
  // #205 review: supervisor / HR cannot create any staff role.
  for (const r of ["marketing", "branches_marketing_manager", "accountant", "hr", "supervisor"]) {
    assert.equal(await code(fn.createStaffUser.run({...base, email: `s-${r}@e.com`, role: r}, ctx("sup"))), "role_not_allowed", r);
  }
});

test("rate limit runs before lookups (no unmetered phone/email oracle)", async () => {
  const base = {displayName: "X", role: "hr", organizationUID: "o1", companyUID: "c1", email: "taken@e.com"};
  const seen = [];
  for (let i = 0; i < 6; i++) seen.push(await code(fn.createStaffUser.run({...base, phoneNumber: "01234567890"}, ctx("hr2"))));
  assert.deepEqual(seen.slice(0, 5), Array(5).fill("role_not_allowed"));
  assert.equal(seen[5], "rate_limited");
});

test("resendStaffSetupLink: missing uid looks like out_of_scope for non-global callers", async () => {
  assert.equal(await code(fn.resendStaffSetupLink.run({uid: "nope"}, ctx("ca"))), "out_of_scope");
  assert.equal(await code(fn.resendStaffSetupLink.run({uid: "sa"}, ctx("ca"))), "super_admin_not_creatable");
  assert.equal(await code(fn.resendStaffSetupLink.run({uid: "nope"}, ctx("sa"))), "not_found");
});

test("kill switch: disabled by default", async () => {
  delete process.env.STAFF_CREATE_ENABLED;
  assert.equal(await code(fn.createStaffUser.run({email: "k@e.com", phoneNumber: "01299999999", displayName: "K",
    role: "hr", organizationUID: "o1", companyUID: "c1"}, ctx("sa"))), "staff_create_disabled");
  assert.equal(await code(fn.resendStaffSetupLink.run({uid: "ca"}, ctx("sa"))), "staff_create_disabled");
  process.env.STAFF_CREATE_ENABLED = "true";
});

test("claimInvite: the invite link proves the email (TAS-68); claims once", async () => {
  const exp = Timestamp.fromMillis(Date.now() + 86400000);
  // TAS-686: claimInvite checks the caller's account still exists.
  for (const uid of ["u1", "u2", "u3"]) await getAuth().createUser({uid});
  await db.doc("invites/i1").set({email: "inv@e.com", roleToAssign: "company-admin", organizationId: "o1",
    companyId: "c1", companyName: "C", status: "pending", expiresAt: exp, invitedByUid: "sa"});
  // TAS-68: finish-signup signs up with a password, so the email is not verified yet.
  assert.equal((await fn.claimInvite.run({inviteId: "i1", displayName: "I"}, ctx("u1", {email: "inv@e.com", email_verified: false}))).status, "claimed");
  // A different email is still refused, verified or not.
  await db.doc("invites/i9").set({email: "other@e.com", roleToAssign: "company-admin", organizationId: "o1",
    companyId: "c1", companyName: "C", status: "pending", expiresAt: exp, invitedByUid: "sa"});
  assert.equal(await code(fn.claimInvite.run({inviteId: "i9", displayName: "I"}, ctx("u3", {email: "inv@e.com", email_verified: true}))), "email_mismatch");
  const r = await fn.claimInvite.run({inviteId: "i1", displayName: "I"}, ctx("u1", {email: "inv@e.com", email_verified: true}));
  assert.equal(r.status, "claimed");
  assert.equal((await db.doc("users/u1").get()).data().role, "company-admin");
  assert.ok((await db.doc("organizations/o1/companies/c1/members/u1").get()).exists);
  assert.equal((await db.doc("organizations/o1/companies/c1").get()).data().admins, 1);
  assert.equal(await code(fn.claimInvite.run({inviteId: "i1", displayName: "I"}, ctx("u2", {email: "inv@e.com", email_verified: true}))), "invite_already_claimed");
  // Safe retry: same caller gets the same result, nothing double-counted.
  const again = await fn.claimInvite.run({inviteId: "i1", displayName: "I"}, ctx("u1", {email: "inv@e.com", email_verified: true}));
  assert.equal(again.status, "claimed");
  assert.equal((await db.doc("organizations/o1/companies/c1").get()).data().admins, 1);
  // Rate limit on claimInvite (5/hour per uid; u1 has used 3).
  const r2 = [];
  for (let i = 0; i < 3; i++) r2.push(await code(fn.claimInvite.run({inviteId: "i1", displayName: "I"}, ctx("u1", {email: "inv@e.com", email_verified: true}))));
  assert.deepEqual(r2, ["ok", "ok", "rate_limited"]);
});

test("registerInvitedAdmin (TAS-17): creates the invite's own account server-side, never touches an existing one", async () => {
  const exp = Timestamp.fromMillis(Date.now() + 86400000);
  await db.doc("invites/r1").set({status: "pending", email: "Reg.Admin@E.com", roleToAssign: "company-admin",
    organizationId: "o1", companyId: "c1", expiresAt: exp});
  await db.doc("invites/r2").set({status: "claimed", email: "r2@e.com", roleToAssign: "company-admin",
    organizationId: "o1", companyId: "c1", expiresAt: exp, claimedByUid: "x"});
  await db.doc("invites/r3").set({status: "pending", email: "r3@e.com", roleToAssign: "company-admin",
    organizationId: "o1", companyId: "c1", expiresAt: Timestamp.fromMillis(Date.now() - 1000)});
  const anon = {rawRequest: {headers: {}}};
  // No sign-in needed; the account gets the invite's email, nothing from the caller.
  const r = await fn.registerInvitedAdmin.run({inviteId: "r1", password: "Passw0rd!x", displayName: "Reg",
    email: "attacker@e.com"}, anon);
  assert.deepEqual(r, {created: true});
  const u = await getAuth().getUserByEmail("reg.admin@e.com");
  assert.equal(u.displayName, "Reg");
  assert.ok(u.passwordHash !== undefined || u.providerData.some((p) => p.providerId === "password"));
  await assert.rejects(getAuth().getUserByEmail("attacker@e.com"));
  // No role, no claims, no users doc: claimInvite still does that part.
  assert.equal(u.customClaims, undefined);
  assert.equal((await db.doc(`users/${u.uid}`).get()).exists, false);
  // TAS-686: an orphan account (password only, no claims, no users doc) is
  // deleted and made again under a new uid, so no old session keeps working.
  assert.deepEqual(await fn.registerInvitedAdmin.run({inviteId: "r1", password: "Other-pass-1"}, anon),
    {created: true, replaced: true});
  await assert.rejects(getAuth().getUser(u.uid));
  const fresh = await getAuth().getUserByEmail("reg.admin@e.com");
  assert.notEqual(fresh.uid, u.uid);
  // An account that already has claims (claimInvite ran): untouched, page signs in instead.
  await getAuth().setCustomUserClaims(fresh.uid, {role: "company-admin", orgId: "o1", companyId: "c1"});
  const before = (await getAuth().getUser(fresh.uid)).tokensValidAfterTime;
  assert.deepEqual(await fn.registerInvitedAdmin.run({inviteId: "r1", password: "Third-pass-1"}, anon), {created: false});
  const after = await getAuth().getUser(fresh.uid);
  assert.equal(after.tokensValidAfterTime, before);
  assert.equal(after.customClaims.role, "company-admin");
  // An account with a users doc is never replaced, even with no claims.
  await db.doc("invites/r4").set({status: "pending", email: "r4@e.com", roleToAssign: "company-admin",
    organizationId: "o1", companyId: "c1", expiresAt: exp});
  const r4 = await getAuth().createUser({email: "r4@e.com", password: "First-pass-1"});
  await db.doc(`users/${r4.uid}`).set({role: "hr", organizationUID: "o1", companyUID: "c1"});
  assert.deepEqual(await fn.registerInvitedAdmin.run({inviteId: "r4", password: "Other-pass-1"}, anon), {created: false});
  assert.equal((await getAuth().getUserByEmail("r4@e.com")).uid, r4.uid);
  // TAS-686 (prod 12-05): an old-web admin with no claims and no users/{uid}
  // is never replaced: its invite was claimed / it has a members doc ...
  await db.doc("invites/r5old").set({status: "claimed", email: "r5@e.com", roleToAssign: "company-admin",
    organizationId: "o1", companyId: "c1", expiresAt: exp, claimedByUid: "someone"});
  await db.doc("invites/r5").set({status: "pending", email: "r5@e.com", roleToAssign: "company-admin",
    organizationId: "o1", companyId: "c1", expiresAt: exp});
  const r5 = await getAuth().createUser({email: "r5@e.com", password: "First-pass-1"});
  assert.deepEqual(await fn.registerInvitedAdmin.run({inviteId: "r5", password: "Other-pass-1"}, anon), {created: false});
  assert.equal((await getAuth().getUserByEmail("r5@e.com")).uid, r5.uid);
  await db.doc("invites/r6").set({status: "pending", email: "r6@e.com", roleToAssign: "company-admin",
    organizationId: "o1", companyId: "c1", expiresAt: exp});
  const r6 = await getAuth().createUser({email: "r6@e.com", password: "First-pass-1"});
  await db.doc(`organizations/o1/companies/c1/members/${r6.uid}`).set({role: "company-admin", status: "active"});
  assert.deepEqual(await fn.registerInvitedAdmin.run({inviteId: "r6", password: "Other-pass-1"}, anon), {created: false});
  assert.equal((await getAuth().getUserByEmail("r6@e.com")).uid, r6.uid);
  // ... or a users doc under another id carries its email.
  await db.doc("invites/r7").set({status: "pending", email: "r7@e.com", roleToAssign: "company-admin",
    organizationId: "o1", companyId: "c1", expiresAt: exp});
  const r7 = await getAuth().createUser({email: "r7@e.com", password: "First-pass-1"});
  await db.doc("users/r7-other-id").set({email: "r7@e.com", role: "company-admin"});
  assert.deepEqual(await fn.registerInvitedAdmin.run({inviteId: "r7", password: "Other-pass-1"}, anon), {created: false});
  assert.equal((await getAuth().getUserByEmail("r7@e.com")).uid, r7.uid);
  // TAS-686: claimInvite with the token of the replaced (deleted) uid is refused.
  assert.equal(await code(fn.claimInvite.run({inviteId: "r1", displayName: "Reg"},
    ctx(u.uid, {email: "reg.admin@e.com"}))), "account_gone");
  assert.equal((await db.doc("invites/r1").get()).data().status, "pending");
  // Invite state and input checks.
  assert.equal(await code(fn.registerInvitedAdmin.run({inviteId: "r2", password: "Passw0rd!x"}, anon)), "invite_already_claimed");
  assert.equal(await code(fn.registerInvitedAdmin.run({inviteId: "r3", password: "Passw0rd!x"}, anon)), "invite_expired");
  assert.equal(await code(fn.registerInvitedAdmin.run({inviteId: "nope", password: "Passw0rd!x"}, anon)), "invite_not_found");
  assert.equal(await code(fn.registerInvitedAdmin.run({inviteId: "r1", password: "short"}, anon)), "weak_password");
  assert.equal(await code(fn.registerInvitedAdmin.run({inviteId: "a/b", password: "Passw0rd!x"}, anon)), "invalid_input");
  // Rate limit per invite id (5/hour; r1 has used 4: three calls + weak password).
  const seen = [];
  for (let i = 0; i < 3; i++) seen.push(await code(fn.registerInvitedAdmin.run({inviteId: "r1", password: "Passw0rd!x"}, anon)));
  assert.equal(seen[seen.length - 1], "rate_limited");
});

test("TAS-23: a users doc role without a matching claim grants nothing", async () => {
  // No staff claim: role and scope are cleared, so the scope check refuses first.
  const base = {phoneNumber: "01234567899", displayName: "X", role: "hr", organizationUID: "o1", companyUID: "c1"};
  await db.doc("users/forged").set({role: "super-admin"});
  assert.equal(await code(fn.createStaffUser.run({...base, email: "forged1@e.com"}, ctx("forged"))), "out_of_scope");
  assert.equal(await code(fn.createStaffUser.run({...base, email: "forged2@e.com"},
    ctx("forged", {role: "delegate"}))), "out_of_scope");
  // Doc says super-admin, claim says company admin of another company: the claim wins.
  assert.equal(await code(fn.createStaffUser.run({...base, email: "forged3@e.com"},
    ctx("forged", {role: "company-admin", orgId: "o1", companyId: "c9"}))), "out_of_scope");
});

// TAS-572: the account's own owner (signed in with its password) is not
// counted against the per-IP window; any other signed-in account is.
test("staffPhoneLookup: 21 owner lookups pass, 21 from a self-registered account hit rate_limited", async () => {
  await db.doc("users/tas572-hr").set({role: "hr", email: "tas572-hr@example.com",
    phoneNumber: "01000572001", organizationUID: "o1", companyUID: "c1"});
  const owner = {auth: {uid: "tas572-hr", token: {email: "tas572-hr@example.com", firebase: {sign_in_provider: "password"}}},
    rawRequest: {headers: {"x-forwarded-for": "198.51.100.72"}}};
  for (let i = 0; i < 21; i++) {
    const r = await fn.staffPhoneLookup.run({phone: "01000572001"}, owner);
    assert.equal(r.uid, "tas572-hr", `owner call ${i + 1}`);
  }
  const selfReg = {auth: {uid: "self-reg", token: {email: "attacker@example.com", firebase: {sign_in_provider: "password"}}},
    rawRequest: {headers: {"x-forwarded-for": "198.51.100.73"}}};
  const seen = [];
  for (let i = 0; i < 21; i++) seen.push(await code(fn.staffPhoneLookup.run({phone: "01000572001"}, selfReg)));
  assert.deepEqual(seen.slice(0, 20), Array(20).fill("ok"));
  assert.equal(seen[20], "rate_limited");
});
