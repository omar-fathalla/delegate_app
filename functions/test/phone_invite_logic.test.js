// TAS-1192: phone-only invites — login email, codes, channel rules, providers.
const test = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/phone_invite_logic");
const A = require("../lib/staff_accounts_logic");
const P = require("../lib/message_providers");

const inv = (o = {}) => ({roleToAssign: "company-admin", organizationId: "o", companyId: "c", status: "pending",
  channel: "sms", phoneNumber: "01012345678", email: "", ...o});

test("login email: stable per invite, different between invites, never a mailbox", () => {
  const a = L.phoneLoginEmail("i1");
  assert.equal(a, L.phoneLoginEmail("i1"));
  assert.notEqual(a, L.phoneLoginEmail("i2"));
  assert.ok(L.isPhoneLoginEmail(a.toUpperCase()));
  assert.equal(L.isPhoneLoginEmail("x@example.com"), false);
  assert.equal(A.isValidEmail(a), false);
  assert.equal(A.isValidEmail("x@example.com"), true);
});

test("a delegate's supervisor card never carries the internal email", () => {
  const {toCard} = require("../lib/supervisor_cards_logic");
  assert.equal(toCard("u", {displayName: "م", email: L.phoneLoginEmail("i1")}).email, "");
  assert.equal(toCard("u", {displayName: "م", email: "a@b.co"}).email, "a@b.co");
});

test("registration decision by channel; an old invite is unchanged", () => {
  const d = (i) => A.decideInviteRegistration(i, "Passw0rd!", 1, 2);
  assert.deepEqual(d(inv()), {ok: true});
  assert.equal(d(inv({phoneNumber: "123"})).reason, "invalid_phone");
  assert.equal(d(inv({roleToAssign: "org-admin"})).reason, "role_not_allowed");
  assert.equal(d(inv({channel: "fax", email: "a@b.co"})).reason, "invite_invalid");
  assert.equal(d(inv({channel: "email"})).reason, "invite_invalid");
  assert.equal(d(inv({channel: "email", email: "a@b.co", phoneNumber: null})).reason, "invalid_phone");
  assert.deepEqual(d(inv({channel: undefined, email: "a@b.co", phoneNumber: null})), {ok: true});
  // An email invite cannot take the internal email of someone's phone invite.
  assert.equal(d(inv({channel: "email", email: L.phoneLoginEmail("other")})).reason, "invite_invalid");
});

test("claim decision: a phone invite takes only its own internal email", () => {
  const d = (i, email) => A.decideClaim(i, {email, emailVerified: false}, 1, 2, "i1");
  assert.deepEqual(d(inv(), L.phoneLoginEmail("i1")), {ok: true});
  assert.equal(d(inv(), L.phoneLoginEmail("i2")).reason, "email_mismatch");
  assert.equal(d(inv({email: "a@b.co"}), "a@b.co").reason, "email_mismatch");
  assert.deepEqual(d(inv({channel: "email", email: "a@b.co"}), "a@b.co"), {ok: true});
});

test("codes: bound to the phone, expire, lock after five tries", () => {
  const doc = {salt: "s", hash: L.hashPhoneCode("s", "01012345678", "123456"), attempts: 0, expiresAtMs: 100};
  assert.equal(L.judgeCode(doc, "01012345678", "123456", 50), "ok");
  assert.equal(L.judgeCode(doc, "01112345678", "123456", 50), "code_wrong");
  assert.equal(L.judgeCode(doc, "01012345678", "", 50), "code_wrong");
  assert.equal(L.judgeCode(doc, "01012345678", "123456", 100), "code_expired");
  assert.equal(L.judgeCode({...doc, attempts: 5}, "01012345678", "123456", 50), "code_locked");
  assert.equal(L.judgeCode(null, "01012345678", "123456", 50), "code_expired");
  assert.equal(L.cleanCode("١٢٣ ٤٥٦"), "123456");
  assert.equal(L.cleanCode("12345"), "");
  for (let i = 0; i < 50; i++) assert.match(L.newPhoneCode(), /^\d{6}$/);
});

test("mobiles: stored form and E.164 for Egypt and the UAE", () => {
  assert.equal(L.mobileOf("+20 101 234 5678"), "01012345678");
  assert.equal(L.toE164("01012345678"), "+201012345678");
  assert.equal(L.toE164(L.mobileOf("+971501234567")), "+971501234567");
  assert.equal(L.mobileOf("0223456789"), "");
});

const msg = {to: "+201012345678", kind: "invite", text: "hello", params: ["شركة", "https://x/y"], key: "k"};
const smsEnv = {SMS_PROVIDER: "smsmisr", SMSMISR_CLIENT_ID: "cid", SMSMISR_API_KEY: "key", SMSMISR_SENDER: "Tashil"};
const waEnv = {WHATSAPP_PROVIDER: "whatsapp_cloud", WHATSAPP_TOKEN: "t", WHATSAPP_PHONE_NUMBER_ID: "99",
  WHATSAPP_INVITE_TEMPLATE: "inv", WHATSAPP_CODE_TEMPLATE: "otp"};
const reply = (status, body, seen = {}) => async (url, init) => {
  Object.assign(seen, {url, init});
  return new Response(JSON.stringify(body), {status});
};

test("secrets are bound only for a provider that is on", () => {
  assert.deepEqual(P.messageSecrets({SMS_PROVIDER: "fake", WHATSAPP_PROVIDER: "fake"}), []);
  assert.deepEqual(P.messageSecrets({}), []);
  assert.deepEqual(P.messageSecrets({...smsEnv, ...waEnv}), ["SMSMISR_CLIENT_ID", "SMSMISR_API_KEY", "WHATSAPP_TOKEN"]);
});

test("a deploy reads the provider lines from the project's .env file", () => {
  const fs = require("node:fs");
  const dir = fs.mkdtempSync(require("node:path").join(require("node:os").tmpdir(), "tas1192-"));
  fs.writeFileSync(`${dir}/.env.p1`, "# SMS_PROVIDER=fake\nSMS_PROVIDER=smsmisr\nWHATSAPP_PROVIDER=whatsapp_cloud\n");
  const env = {FUNCTIONS_CONTROL_API: "true", GCLOUD_PROJECT: "p1"};
  assert.deepEqual(P.messageSecrets(P.providerEnv(env, dir)), ["SMSMISR_CLIENT_ID", "SMSMISR_API_KEY", "WHATSAPP_TOKEN"]);
  assert.deepEqual(P.messageSecrets(P.providerEnv({GCLOUD_PROJECT: "p1"}, dir)), []);
  assert.deepEqual(P.messageSecrets(P.providerEnv({...env, GCLOUD_PROJECT: "none"}, dir)), []);
});

test("SMS Misr v2 request and answers",async () => {
  const seen = {};
  assert.deepEqual(await P.sendPhoneMessage("sms", msg, smsEnv, reply(202, {data: {id: "m1"}}, seen)), {ok: true, providerId: "m1"});
  assert.equal(seen.url, "https://api.smsmisr.com/api/v2/messages");
  assert.equal(seen.init.headers["X-Client-Id"], "cid");
  assert.match(seen.init.headers["Idempotency-Key"], /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-8[0-9a-f]{3}-[0-9a-f]{12}$/);
  assert.deepEqual(JSON.parse(seen.init.body), {sender: "Tashil", destination: "+201012345678", body: "hello"});
  assert.deepEqual(await P.sendPhoneMessage("sms", msg, smsEnv, reply(400, {error: {code: "sms_invalid_destination"}})),
    {ok: false, reason: "rejected", code: "sms_invalid_destination"});
  assert.equal((await P.sendPhoneMessage("sms", msg, smsEnv, reply(503, {}))).reason, "unavailable");
  assert.equal((await P.sendPhoneMessage("sms", msg, smsEnv, async () => { throw new Error("x"); })).reason, "unavailable");
  assert.equal((await P.sendPhoneMessage("sms", msg, {SMS_PROVIDER: "smsmisr"}, reply(200, {}))).reason, "not_configured");
});

test("WhatsApp: invite template has the values in order, a code repeats in the button", async () => {
  const seen = {};
  const ok = reply(200, {messages: [{id: "wamid.1"}]}, seen);
  assert.deepEqual(await P.sendPhoneMessage("whatsapp", msg, waEnv, ok), {ok: true, providerId: "wamid.1"});
  assert.equal(seen.url, "https://graph.facebook.com/v27.0/99/messages");
  let t = JSON.parse(seen.init.body).template;
  assert.equal(t.name, "inv");
  assert.deepEqual(t.components.map((c) => c.type), ["body"]);
  assert.deepEqual(t.components[0].parameters.map((x) => x.text), msg.params);
  await P.sendPhoneMessage("whatsapp", {...msg, kind: "code", params: ["123456"]}, waEnv, ok);
  t = JSON.parse(seen.init.body).template;
  assert.equal(t.name, "otp");
  assert.equal(t.components[1].parameters[0].text, "123456");
});

test("the fake provider never runs on production, and an unset channel is off", async () => {
  const prod = {GCLOUD_PROJECT: "practice-firebase-72df1", SMS_PROVIDER: "fake"};
  assert.equal((await P.sendPhoneMessage("sms", msg, prod)).reason, "not_configured");
  assert.equal((await P.sendPhoneMessage("whatsapp", msg, {})).reason, "not_configured");
});

test("fallback: the second channel is used when the first fails; a real refusal is reported", async () => {
  const r = await P.sendOnFirst(["whatsapp", "sms"], msg, smsEnv, reply(202, {data: {id: "m"}}));
  assert.equal(r.channel, "sms");
  assert.equal(r.result.ok, true);
  const f = await P.sendOnFirst(["whatsapp", "sms"], msg, smsEnv, reply(400, {code: "bad"}));
  assert.equal(f.result.reason, "rejected");
});
