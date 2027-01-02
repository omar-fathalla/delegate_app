/**
 * TAS-1192, Auth + Firestore emulators: the whole server journey of a
 * WhatsApp / SMS invite (code → account → claim → reset by code), and the
 * ways round it that must fail. npm run test:e2e:tas1192
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getAuth} = require("firebase-admin/auth");
const {getFirestore, Timestamp} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST && !!process.env.FIREBASE_AUTH_EMULATOR_HOST;
const PW = "Passw0rd!x";
const ORG = "tas1192-org";
const CO = "tas1192-co";
let F; let R; let db; let n = 0;

const reason = async (p) => { try { await p; return "ok"; } catch (e) { return e.details?.reason || String(e); } };
const http = (ip = "10.0.0.1") => ({rawRequest: {headers: {"x-forwarded-for": ip}}});
const signIn = async (email, password) => (await fetch(
  `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=x`,
  {method: "POST", headers: {"Content-Type": "application/json"}, body: JSON.stringify({email, password, returnSecureToken: true})})).json();
async function invite(extra = {}) {
  const id = `tas1192-inv-${++n}`;
  const phoneNumber = `0101192${String(1000 + n)}`;
  await db.doc(`invites/${id}`).set({email: "", channel: "sms", phoneNumber, roleToAssign: "company-admin", organizationId: ORG,
    companyId: CO, companyName: "شركة تجربة", status: "pending", expiresAt: Timestamp.fromMillis(Date.now() + 3600_000), ...extra});
  return {id, phone: extra.phoneNumber ?? phoneNumber};
}
async function lastCode(phone) {
  const s = await db.collection("fake_outbound_messages").where("to", "==", `+2${phone}`).get();
  const d = s.docs.map((x) => x.data()).filter((x) => x.kind === "code")
    .sort((a, b) => b.createdAt.toMillis() - a.createdAt.toMillis())[0];
  return d?.params[0];
}
const register = (i, code, password = PW) => F.registerInvitedAdmin.run({inviteId: i.id, password, displayName: "مشرف", code}, {});
const claim = (i, uid, email) => F.claimInvite.run({inviteId: i.id, displayName: "مشرف"}, {auth: {uid, token: {email}}});

test("phone invites on the server", {skip: !live}, async (t) => {
  process.env.SMS_PROVIDER = "fake";
  process.env.ADMIN_WEB_BASE_URL = "https://admin.test";
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas1192"});
  F = {...require("../lib/staff_accounts"), ...require("../lib/phone_invites"), ...require("../lib/staff_password_email")};
  R = require("../lib/phone_invite_logic");
  db = getFirestore();
  await db.doc(`organizations/${ORG}`).set({name: "o"});
  await db.doc(`organizations/${ORG}/companies/${CO}`).set({name: "c", admins: 0});

  await t.test("code → account → claim → phone in the app lookup → reset by code", async () => {
    const i = await invite();
    assert.equal(await reason(register(i, undefined)), "code_expired");
    const sent = await F.requestInviteCode.run({inviteId: i.id}, {});
    assert.equal(sent.channel, "sms");
    const code = await lastCode(i.phone);
    const wrong = code === "000000" ? "111111" : "000000";
    assert.equal(await reason(register(i, wrong)), "code_wrong");
    const stored = (await db.doc(`phone_codes/invite_${i.id}`).get()).data();
    assert.equal(JSON.stringify(stored).includes(code), false);
    const r = await register(i, code);
    assert.deepEqual(r, {created: true, loginEmail: R.phoneLoginEmail(i.id)});
    const s = await signIn(r.loginEmail, PW);
    assert.ok(s.localId);
    assert.equal((await claim(i, s.localId, r.loginEmail)).status, "claimed");
    const u = (await db.doc(`users/${s.localId}`).get()).data();
    assert.equal(u.phoneNumber, i.phone);
    assert.equal(u.role, "company-admin");
    assert.equal(u.phoneLogin, true);
    assert.equal((await db.doc(`organizations/${ORG}/companies/${CO}`).get()).get("admins"), 1);
    // Single use: nothing more can be done with the link.
    assert.equal(await reason(F.requestInviteCode.run({inviteId: i.id}, {})), "invite_already_claimed");
    assert.equal(await reason(register(i, code)), "invite_already_claimed");
    // The published app: phone → email → password.
    const {staffPhoneLookup} = require("../lib/staff_phone_lookup");
    assert.deepEqual(await staffPhoneLookup.run({phone: i.phone}, http()), {email: r.loginEmail});
    // Forgotten password: a code, and no mail to the internal address.
    assert.deepEqual(await F.requestStaffPasswordReset.run({phone: i.phone}, http()), {ok: true});
    const reset = await lastCode(i.phone);
    assert.notEqual(reset, undefined);
    assert.equal((await db.collection("mail").get()).size, 0);
    const done = (c, pw) => F.completePhonePasswordReset.run({phone: i.phone, code: c, newPassword: pw}, http());
    assert.equal(await reason(done(reset, "short")), "weak_password");
    assert.equal(await reason(done(reset === "000000" ? "111111" : "000000", "NewPassw0rd!")), "code_wrong");
    assert.deepEqual(await done(reset, "NewPassw0rd!"), {ok: true});
    assert.ok((await signIn(r.loginEmail, "NewPassw0rd!")).localId);
    assert.equal((await signIn(r.loginEmail, PW)).localId, undefined);
    assert.equal(await reason(done(reset, "Another0ne!")), "code_expired");
  });

  await t.test("an account made in the browser with the internal email cannot claim, and is replaced", async () => {
    const i = await invite();
    const email = R.phoneLoginEmail(i.id);
    const squatter = await getAuth().createUser({email, password: "Squatter1!"});
    assert.equal(await reason(claim(i, squatter.uid, email)), "code_required");
    await F.requestInviteCode.run({inviteId: i.id}, {});
    const r = await register(i, await lastCode(i.phone));
    assert.equal(r.replaced, true);
    assert.equal((await signIn(email, "Squatter1!")).localId, undefined);
    const s = await signIn(email, PW);
    assert.equal((await claim(i, s.localId, email)).status, "claimed");
  });

  await t.test("a phone on another account is refused for every channel, an old invite is not checked", async () => {
    await db.doc("users/holder").set({role: "hr", phoneNumber: "+201011920001", email: "h@e.com"});
    const phoneNumber = "01011920001";
    const sms = await invite({phoneNumber});
    assert.equal(await reason(F.requestInviteCode.run({inviteId: sms.id}, {})), "phone_taken");
    const mail = await invite({phoneNumber, channel: "email", email: "sup@tashil-dev.test"});
    assert.equal(await reason(register(mail)), "phone_taken");
    const old = await invite({phoneNumber, channel: null, email: "old@tashil-dev.test"});
    assert.deepEqual(await register(old), {created: true});
  });

  await t.test("email channel: no code, real email, normalized phone", async () => {
    const i = await invite({channel: "email", email: "real@tashil-dev.test", phoneNumber: "+201011925555"});
    assert.deepEqual(await register(i), {created: true});
    const u = await getAuth().getUserByEmail("real@tashil-dev.test");
    await claim(i, u.uid, "real@tashil-dev.test");
    const d = (await db.doc(`users/${u.uid}`).get()).data();
    assert.equal(d.phoneNumber, "01011925555");
    assert.equal(d.phoneLogin, undefined);
  });

  await t.test("expired / cancelled invites, five tries, and the hourly limit", async () => {
    const gone = await invite({expiresAt: Timestamp.fromMillis(Date.now() - 1)});
    assert.equal(await reason(F.requestInviteCode.run({inviteId: gone.id}, {})), "invite_expired");
    const cancelled = await invite({status: "cancelled"});
    assert.equal(await reason(F.requestInviteCode.run({inviteId: cancelled.id}, {})), "invite_not_pending");
    const i = await invite();
    await F.requestInviteCode.run({inviteId: i.id}, {});
    const {checkPhoneCode} = F;
    const code = await lastCode(i.phone);
    const wrong = code === "000000" ? "111111" : "000000";
    for (let k = 0; k < 5; k++) assert.equal(await checkPhoneCode(`invite_${i.id}`, i.phone, wrong, false), "code_wrong");
    assert.equal(await checkPhoneCode(`invite_${i.id}`, i.phone, code, false), "code_locked");
    for (let k = 0; k < 4; k++) await F.requestInviteCode.run({inviteId: i.id}, {});
    assert.equal(await reason(F.requestInviteCode.run({inviteId: i.id}, {})), "rate_limited");
  });

  await t.test("queued invite message: sent once, failure shown, a replaced message is skipped", async () => {
    const queue = async (i, id) => {
      await db.doc(`invites/${i.id}`).update({delivery: {channel: "sms", state: "queued", messageId: id}});
      const ref = db.doc(`outbound_messages/${id}`);
      await ref.set({inviteId: i.id, channel: "sms", text: "دعوة", params: ["c", "l"], status: "queued"});
      return ref;
    };
    const state = async (i) => (await db.doc(`invites/${i.id}`).get()).get("delivery.state");
    const a = await invite();
    const ref = await queue(a, "m-a");
    assert.equal(await F.deliverOutboundMessage(ref, "m-a"), "sent");
    assert.equal(await F.deliverOutboundMessage(ref, "m-a"), "skipped");
    assert.equal(await state(a), "sent");
    const bad = await invite({phoneNumber: "01011920000"});
    assert.equal(await F.deliverOutboundMessage(await queue(bad, "m-b"), "m-b"), "failed");
    assert.equal(await state(bad), "failed");
    const c = await invite();
    const first = await queue(c, "m-c1");
    await queue(c, "m-c2");
    assert.equal(await F.deliverOutboundMessage(first, "m-c1"), "skipped");
    const off = await invite();
    const offRef = await queue(off, "m-d");
    delete process.env.SMS_PROVIDER;
    assert.equal(await F.deliverOutboundMessage(offRef, "m-d"), "not_configured");
    process.env.SMS_PROVIDER = "fake";
  });
});
