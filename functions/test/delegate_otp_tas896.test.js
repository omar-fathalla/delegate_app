// TAS-896: the server links the login phone before the app's OTP step, and
// confirmDelegateOtp accepts only a phone sign-in made inside the login's
// OTP session.
const {describe, test} = require("node:test");
const assert = require("node:assert/strict");
const {ensureDelegatePhone, DelegatePhoneLinkError} = require("../lib/ensure_auth_user");
const {decideOtpSession, otpSessionOpen, parseOtpSession, OTP_SESSION_TTL_MS} =
  require("../lib/delegate_otp_session_logic");
const {normalizePhone, phoneToE164, validateLoginInput} = require("../lib/delegate_login_logic");

const PHONE = "+201500000003";

function fakeAuth(users) {
  const calls = [];
  const byUid = new Map(users.map((u) => [u.uid, {...u}]));
  const holderOf = (phone) => [...byUid.values()].find((u) => u.phoneNumber === phone);
  return {
    calls,
    byUid,
    async getUser(uid) {
      calls.push(["get", uid]);
      const u = byUid.get(uid);
      if (!u) throw {code: "auth/user-not-found"};
      return u;
    },
    async getUserByPhoneNumber(phone) {
      calls.push(["byPhone"]);
      const u = holderOf(phone);
      if (!u) throw {code: "auth/user-not-found"};
      return u;
    },
    async updateUser(uid, {phoneNumber}) {
      calls.push(["update", uid, phoneNumber]);
      const other = phoneNumber && holderOf(phoneNumber);
      if (other && other.uid !== uid) throw {code: "auth/phone-number-already-exists"};
      byUid.get(uid).phoneNumber = phoneNumber;
    },
  };
}

const reasonOf = (reason) => (error) => error instanceof DelegatePhoneLinkError && error.reason === reason;

describe("ensureDelegatePhone", () => {
  test("links the phone on a user without one", async () => {
    const a = fakeAuth([{uid: "dlg_1", customClaims: {role: "delegate"}}]);
    assert.equal(await ensureDelegatePhone(a, "dlg_1", ["d1"], PHONE), "linked");
    assert.equal(a.byUid.get("dlg_1").phoneNumber, PHONE);
  });
  test("same phone already there: no write", async () => {
    const a = fakeAuth([{uid: "dlg_1", phoneNumber: PHONE}]);
    assert.equal(await ensureDelegatePhone(a, "dlg_1", ["d1"], PHONE), "already");
    assert.deepEqual(a.calls.filter((c) => c[0] === "update"), []);
  });
  test("an old number is replaced by the login number", async () => {
    const a = fakeAuth([{uid: "dlg_1", phoneNumber: "+201000000001"}]);
    assert.equal(await ensureDelegatePhone(a, "dlg_1", ["d1"], PHONE), "linked");
    assert.equal(a.byUid.get("dlg_1").phoneNumber, PHONE);
  });
  test("the other account of the same delegate gives the number up (TAS-541)", async () => {
    const a = fakeAuth([
      {uid: "dlg_1", customClaims: {role: "delegate"}},
      {uid: "d1", phoneNumber: PHONE, customClaims: {role: "delegate"}},
    ]);
    assert.equal(await ensureDelegatePhone(a, "dlg_1", ["d1"], PHONE), "moved");
    assert.equal(a.byUid.get("d1").phoneNumber, null);
    assert.equal(a.byUid.get("dlg_1").phoneNumber, PHONE);
  });
  test("a staff account keeps the number and the login stops", async () => {
    const a = fakeAuth([
      {uid: "dlg_1", customClaims: {role: "delegate"}},
      {uid: "staff1", phoneNumber: PHONE, customClaims: {role: "hr"}},
    ]);
    await assert.rejects(ensureDelegatePhone(a, "dlg_1", ["d1"], PHONE), reasonOf("phone_linked_elsewhere"));
    assert.equal(a.byUid.get("staff1").phoneNumber, PHONE);
  });
  test("another delegate keeps the number", async () => {
    const a = fakeAuth([
      {uid: "dlg_1", customClaims: {role: "delegate"}},
      {uid: "dlg_2", phoneNumber: PHONE, customClaims: {role: "delegate"}},
    ]);
    await assert.rejects(ensureDelegatePhone(a, "dlg_1", ["d1"], PHONE), reasonOf("phone_linked_elsewhere"));
    assert.equal(a.byUid.get("dlg_2").phoneNumber, PHONE);
  });
  test("a sibling without delegate claims is not touched", async () => {
    const a = fakeAuth([
      {uid: "dlg_1", customClaims: {role: "delegate"}},
      {uid: "d1", phoneNumber: PHONE, customClaims: {role: "admin"}},
    ]);
    await assert.rejects(ensureDelegatePhone(a, "dlg_1", ["d1"], PHONE), reasonOf("phone_linked_elsewhere"));
  });
  test("any other failure stops the login (no silent best effort)", async () => {
    const a = fakeAuth([{uid: "dlg_1"}]);
    a.updateUser = async () => { throw {code: "auth/internal-error"}; };
    await assert.rejects(ensureDelegatePhone(a, "dlg_1", ["d1"], PHONE), reasonOf("otp_phone_unavailable"));
  });
  test("no number to link", async () => {
    const a = fakeAuth([{uid: "dlg_1"}]);
    await assert.rejects(ensureDelegatePhone(a, "dlg_1", ["d1"], ""), reasonOf("otp_phone_unavailable"));
  });
  test("a failed move puts the number back on the sibling", async () => {
    const a = fakeAuth([
      {uid: "dlg_1", customClaims: {role: "delegate"}},
      {uid: "d1", phoneNumber: PHONE, customClaims: {role: "delegate"}},
    ]);
    const real = a.updateUser.bind(a);
    a.updateUser = async (uid, p) => {
      if (uid === "dlg_1" && p.phoneNumber) { a.calls.push(["fail", uid]); throw {code: "auth/internal-error"}; }
      return real(uid, p);
    };
    await assert.rejects(ensureDelegatePhone(a, "dlg_1", ["d1"], PHONE), reasonOf("otp_phone_unavailable"));
    assert.equal(a.byUid.get("d1").phoneNumber, PHONE);
  });
});

describe("login phone to E.164 (same rules as the app's egyptianPhoneToE164)", () => {
  // The app sends the code to egyptianPhoneToE164(typed phone); the server
  // links phoneToE164(validateLoginInput(...).phone). Both normalize with
  // the same steps (normalizeEgyptianPhone / normalizePhone).
  const cases = [
    ["01500000003", "+201500000003"],
    ["1500000003", "+201500000003"],
    ["+201500000003", "+201500000003"],
    ["00201500000003", "+201500000003"],
    ["+2 01500000003", "+201500000003"],
    ["٠١٥٠٠٠٠٠٠٠٣", "+201500000003"],
    ["0501234567", "+971501234567"],
    ["+971501234567", "+971501234567"],
    ["00971501234567", "+971501234567"],
    ["971501234567", "+971501234567"],
  ];
  for (const [typed, e164] of cases) {
    test(`${typed} -> ${e164}`, () => {
      const v = validateLoginInput(typed, "29001011234567");
      assert.equal(v.ok, true);
      assert.equal(phoneToE164(v.phone), e164);
      assert.equal(phoneToE164(normalizePhone(typed)), e164);
    });
  }
});

describe("decideOtpSession", () => {
  const created = 1_800_000_000_000;
  const open = {createdAtMs: created, expiresAtMs: created + OTP_SESSION_TTL_MS, consumedAuthTime: null};
  const at = Math.floor(created / 1000) + 30;
  const now = created + 60_000;

  test("accepts a phone sign-in inside the open session", () => {
    assert.deepEqual(decideOtpSession({session: open, signInProvider: "phone", authTime: at, nowMs: now}),
      {ok: true, alreadyConsumed: false, authTime: at});
  });
  test("no session (direct phone sign-in outside the app login)", () => {
    assert.deepEqual(decideOtpSession({session: null, signInProvider: "phone", authTime: at, nowMs: now}),
      {ok: false, reason: "otp_session_missing"});
  });
  test("custom-token session (no phone proof)", () => {
    assert.deepEqual(decideOtpSession({session: open, signInProvider: "custom", authTime: at, nowMs: now}),
      {ok: false, reason: "stale_phone_auth"});
  });
  test("phone sign-in older than the session", () => {
    assert.deepEqual(decideOtpSession({session: open, signInProvider: "phone",
      authTime: Math.floor(created / 1000) - 1, nowMs: now}), {ok: false, reason: "stale_phone_auth"});
  });
  test("same second as the session start counts (auth_time is in seconds)", () => {
    const s = {...open, createdAtMs: created + 900};
    assert.equal(decideOtpSession({session: s, signInProvider: "phone",
      authTime: Math.floor(created / 1000), nowMs: now}).ok, true);
  });
  test("expired session", () => {
    assert.deepEqual(decideOtpSession({session: open, signInProvider: "phone", authTime: at,
      nowMs: open.expiresAtMs + 1}), {ok: false, reason: "otp_session_missing"});
  });
  test("a retry of the same phone sign-in after success is accepted once more", () => {
    const used = {...open, consumedAuthTime: at};
    assert.deepEqual(decideOtpSession({session: used, signInProvider: "phone", authTime: at, nowMs: now}),
      {ok: true, alreadyConsumed: true, authTime: at});
  });
  test("a new phone sign-in after the session was used is refused", () => {
    const used = {...open, consumedAuthTime: at};
    assert.deepEqual(decideOtpSession({session: used, signInProvider: "phone", authTime: at + 5, nowMs: now}),
      {ok: false, reason: "otp_session_missing"});
  });
  test("missing auth_time", () => {
    assert.equal(decideOtpSession({session: open, signInProvider: "phone", authTime: undefined, nowMs: now}).ok, false);
  });
});

describe("parseOtpSession / otpSessionOpen", () => {
  const ts = (ms) => ({toMillis: () => ms});
  test("reads Firestore timestamps", () => {
    assert.deepEqual(parseOtpSession({createdAt: ts(1000), expiresAt: ts(2000), consumedAuthTime: null}),
      {createdAtMs: 1000, expiresAtMs: 2000, consumedAuthTime: null});
  });
  test("malformed doc is no session", () => {
    assert.equal(parseOtpSession({createdAt: "x"}), null);
    assert.equal(parseOtpSession(undefined), null);
  });
  test("open only while not consumed and not expired", () => {
    const s = {createdAtMs: 0, expiresAtMs: 100, consumedAuthTime: null};
    assert.equal(otpSessionOpen(s, 50), true);
    assert.equal(otpSessionOpen(s, 101), false);
    assert.equal(otpSessionOpen({...s, consumedAuthTime: 1}, 50), false);
    assert.equal(otpSessionOpen(null, 50), false);
  });
});
