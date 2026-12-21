/**
 * Emulator test (TAS-511): claimInvite and registerInvitedAdmin refuse an
 * invite whose organization / company is missing or being deleted, and write
 * nothing; the normal claim and the retry still work.
 *
 *   npm run test:e2e:tas511-claim-scope
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getAuth} = require("firebase-admin/auth");
const {FieldValue, getFirestore, Timestamp} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST && !!process.env.FIREBASE_AUTH_EMULATOR_HOST;

test("claimInvite / registerInvitedAdmin: scope missing or deleting is refused, normal claim and retry work", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas511"});
  const {claimInvite, registerInvitedAdmin} = require("../lib/staff_accounts");
  const db = getFirestore();
  const ORG = "seed-fake-tas511-org";
  const CO = "seed-fake-tas511-co";
  const future = Timestamp.fromMillis(Date.now() + 3600_000);

  await db.doc(`organizations/${ORG}`).set({name: "tas511", admins: 0}); // legacy doc without status
  await db.doc(`organizations/${ORG}/companies/${CO}`).set({name: "tas511 co", admins: 0});

  let n = 0;
  const invite = async (role, extra = {}) => {
    const id = `seed-fake-tas511-inv-${++n}`;
    const email = `tas511-${n}@tashil-dev.test`;
    await db.doc(`invites/${id}`).set({email, roleToAssign: role, organizationId: ORG,
      ...(role === "company-admin" ? {companyId: CO} : {}), status: "pending", expiresAt: future, ...extra});
    const user = await getAuth().createUser({email});
    return {id, email, uid: user.uid};
  };
  const claim = (inv) => claimInvite.run({inviteId: inv.id, displayName: "TAS-511"},
    {auth: {uid: inv.uid, token: {email: inv.email, email_verified: false}}});
  const admins = async (p) => (await db.doc(p).get()).get("admins");
  const nothingWritten = async (inv, scopePath) => {
    assert.equal((await db.doc(`users/${inv.uid}`).get()).exists, false);
    assert.equal((await db.doc(`${scopePath}/members/${inv.uid}`).get()).exists, false);
    assert.equal((await db.doc(`invites/${inv.id}`).get()).get("status"), "pending");
    assert.equal((await getAuth().getUser(inv.uid)).customClaims?.role, undefined);
  };

  // (a) org-admin invite, organization deleting.
  await db.doc(`organizations/${ORG}`).update({status: "deleting"});
  const a = await invite("org-admin");
  await assert.rejects(claim(a), /scope_deleting/);
  await nothingWritten(a, `organizations/${ORG}`);
  assert.equal(await admins(`organizations/${ORG}`), 0);

  // (b) company-admin invite, organization deleting, company normal.
  const b = await invite("company-admin");
  await assert.rejects(claim(b), /scope_deleting/);
  await nothingWritten(b, `organizations/${ORG}/companies/${CO}`);
  assert.equal(await admins(`organizations/${ORG}/companies/${CO}`), 0);

  // registerInvitedAdmin creates no Auth account for such an invite.
  const regId = "seed-fake-tas511-inv-reg";
  await db.doc(`invites/${regId}`).set({email: "tas511-reg@tashil-dev.test", roleToAssign: "org-admin",
    organizationId: ORG, status: "pending", expiresAt: future});
  await assert.rejects(registerInvitedAdmin.run({inviteId: regId, password: "Passw0rd!Passw0rd", displayName: "x"}, {}),
    /scope_deleting/);
  await assert.rejects(getAuth().getUserByEmail("tas511-reg@tashil-dev.test"));
  await db.doc(`organizations/${ORG}`).update({status: FieldValue.delete()});

  // (c) company-admin invite, company deleting.
  await db.doc(`organizations/${ORG}/companies/${CO}`).update({status: "deleting"});
  const c = await invite("company-admin");
  await assert.rejects(claim(c), /scope_deleting/);
  await nothingWritten(c, `organizations/${ORG}/companies/${CO}`);
  await db.doc(`organizations/${ORG}/companies/${CO}`).update({status: FieldValue.delete()});

  // TAS-515: an invite id with "/" creates no Auth account and claimInvite answers invite_invalid.
  const slashId = "seed-fake-tas515-inv-slash";
  await db.doc(`invites/${slashId}`).set({email: "tas515-slash@tashil-dev.test", roleToAssign: "company-admin",
    organizationId: ORG, companyId: "a/b", status: "pending", expiresAt: future});
  await assert.rejects(registerInvitedAdmin.run({inviteId: slashId, password: "Passw0rd!Passw0rd", displayName: "x"}, {}),
    /invite_invalid/);
  await assert.rejects(getAuth().getUserByEmail("tas515-slash@tashil-dev.test"));
  const slashUser = await getAuth().createUser({email: "tas515-slash@tashil-dev.test"});
  await assert.rejects(claimInvite.run({inviteId: slashId, displayName: "x"},
    {auth: {uid: slashUser.uid, token: {email: "tas515-slash@tashil-dev.test"}}}), /invite_invalid/);

  // (d) missing scope.
  const d = await invite("company-admin", {companyId: "seed-fake-tas511-gone"});
  await assert.rejects(claim(d), /scope_not_found/);

  // (e) normal claim on a doc without status, admins +1.
  const e = await invite("company-admin");
  const res = await claim(e);
  assert.equal(res.status, "claimed");
  assert.equal(await admins(`organizations/${ORG}/companies/${CO}`), 1);

  // (f) retry of an already claimed invite returns the same result, nothing written again.
  const again = await claim(e);
  assert.equal(again.status, "claimed");
  assert.equal(await admins(`organizations/${ORG}/companies/${CO}`), 1);
});
