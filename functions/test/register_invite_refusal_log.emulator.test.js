/**
 * Emulator test (TAS-691): when registerInvitedAdmin keeps an existing
 * account ({created:false}) it logs why, with the invite id and uid and
 * never the email; a concurrent call logs reason "concurrent".
 *
 *   npm run test:e2e:tas691-refusal-log
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getAuth} = require("firebase-admin/auth");
const {getFirestore, Timestamp} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST && !!process.env.FIREBASE_AUTH_EMULATOR_HOST;

test("registerInvitedAdmin logs the reason it kept an account, without the email", {skip: !live}, async (t) => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas691"});
  const {registerInvitedAdmin} = require("../lib/staff_accounts");
  const db = getFirestore();
  const ORG = "seed-fake-tas691-org";
  const future = Timestamp.fromMillis(Date.now() + 3600_000);
  await db.doc(`organizations/${ORG}`).set({name: "tas691", admins: 0});

  const logs = [];
  const info = t.mock.method(console, "info", (...a) => logs.push(a));
  const invite = async (n, email) => {
    const id = `seed-fake-tas691-inv-${n}`;
    await db.doc(`invites/${id}`).set({email, roleToAssign: "org-admin", organizationId: ORG,
      status: "pending", expiresAt: future});
    return id;
  };
  const kept = () => logs.filter((a) => a[0] === "registerInvitedAdmin: existing account kept");
  const concurrent = () => logs.filter((a) => a[0] === "registerInvitedAdmin: orphan replaced by a concurrent call");
  const pw = "Passw0rd!Passw0rd";

  // (a) the account has a role (claims): kept, reason "claims".
  const emailA = "tas691-a@tashil-dev.test";
  const userA = await getAuth().createUser({email: emailA, password: "Other0rd!Other0rd"});
  await getAuth().setCustomUserClaims(userA.uid, {role: "company-admin"});
  const idA = await invite("a", emailA);
  assert.deepEqual(await registerInvitedAdmin.run({inviteId: idA, password: pw, displayName: "x"}, {}), {created: false});
  assert.equal(kept().length, 1);
  assert.deepEqual(kept()[0][1], {inviteId: idA, uid: userA.uid, reason: "claims"});
  assert.ok(!JSON.stringify(logs).includes(emailA), "the email is never logged");
  assert.equal((await getAuth().getUserByEmail(emailA)).uid, userA.uid);

  // (b) a users doc under another id has the email: kept, reason "emailHasProfile".
  const emailB = "tas691-b@tashil-dev.test";
  const userB = await getAuth().createUser({email: emailB, password: "Other0rd!Other0rd"});
  await db.doc("users/seed-fake-tas691-other").set({email: emailB});
  const idB = await invite("b", emailB);
  assert.deepEqual(await registerInvitedAdmin.run({inviteId: idB, password: pw, displayName: "x"}, {}), {created: false});
  assert.deepEqual(kept()[1][1], {inviteId: idB, uid: userB.uid, reason: "emailHasProfile"});
  assert.ok(!JSON.stringify(logs).includes(emailB));

  // (d) another invite of this account was claimed: kept, reason "hasMembership".
  const emailD = "tas691-d@tashil-dev.test";
  const userD = await getAuth().createUser({email: emailD, password: "Other0rd!Other0rd"});
  await db.doc("invites/seed-fake-tas691-old-claimed").set({email: "tas691-old@tashil-dev.test",
    status: "claimed", claimedByUid: userD.uid, roleToAssign: "org-admin", organizationId: ORG});
  const idD = await invite("d", emailD);
  assert.deepEqual(await registerInvitedAdmin.run({inviteId: idD, password: pw, displayName: "x"}, {}), {created: false});
  assert.deepEqual(kept()[2][1], {inviteId: idD, uid: userD.uid, reason: "hasMembership"});
  assert.ok(!JSON.stringify(logs).includes(emailD));

  // (c) an orphan another call made again first: kept, reason "concurrent".
  const emailC = "tas691-c@tashil-dev.test";
  const userC = await getAuth().createUser({email: emailC, password: "Other0rd!Other0rd"});
  const idC = await invite("c", emailC);
  const auth = getAuth();
  const create = t.mock.method(auth, "createUser", async () => {
    throw Object.assign(new Error("exists"), {code: "auth/email-already-exists"});
  });
  try {
    assert.deepEqual(await registerInvitedAdmin.run({inviteId: idC, password: pw, displayName: "x"}, {}),
      {created: false});
  } finally {
    create.mock.restore();
  }
  assert.equal(create.mock.callCount(), 2);
  assert.equal(concurrent().length, 1);
  assert.deepEqual(concurrent()[0][1], {inviteId: idC, oldUid: userC.uid, reason: "concurrent"});
  assert.equal(kept().length, 3);
  assert.ok(!JSON.stringify(logs).includes(emailC));
  info.mock.restore();
});
