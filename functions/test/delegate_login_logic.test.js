const test = require("node:test");
const assert = require("node:assert/strict");
const logic = require("../lib/delegate_login_logic");

test("normalizePhone accepts the formats stored on existing delegates", () => {
  assert.equal(logic.normalizePhone("+20 123 456 7890"), "01234567890");
  assert.equal(logic.normalizePhone("00201234567890"), "01234567890");
  assert.equal(logic.normalizePhone("1234567890"), "01234567890");
  assert.equal(logic.normalizePhone("٠١٢٣٤٥٦٧٨٩٠"), "01234567890");
  assert.equal(logic.normalizePhone("۰۱۲۳۴۵۶۷۸۹۰"), "01234567890");
  assert.equal(logic.normalizePhone("01234567890"), "01234567890");
});

test("phoneQueryVariants covers local, country, and international forms", () => {
  const variants = logic.phoneQueryVariants("01234567890");
  assert.ok(variants.includes("01234567890"));
  assert.ok(variants.includes("+201234567890"));
  assert.ok(variants.includes("201234567890"));
  assert.ok(variants.includes("00201234567890"));
  assert.ok(variants.includes("1234567890"));
});

test("validateLoginInput requires both fields and rejects short secrets", () => {
  assert.deepEqual(logic.validateLoginInput("", "12345678901234"), {
    ok: false,
    reason: "missing_phone",
  });
  assert.deepEqual(logic.validateLoginInput("01234567890", "  "), {
    ok: false,
    reason: "missing_national_id",
  });
  assert.equal(logic.validateLoginInput("01234567890", "123").ok, false);
  const ok = logic.validateLoginInput("+201234567890", "٢٩٧١٢٢٠٠٢٠١٩٨١");
  assert.equal(ok.ok, true);
  assert.equal(ok.phone, "01234567890");
  assert.equal(ok.nationalId, "29712200201981");
});

test("nationalIdsMatch ignores spaces and Arabic digits", () => {
  assert.equal(logic.nationalIdsMatch("2971 2200 201981", "٢٩٧١٢٢٠٠٢٠١٩٨١"), true);
  assert.equal(logic.nationalIdsMatch("29712200201981", "29712200201982"), false);
  assert.equal(logic.nationalIdsMatch("", "29712200201981"), false);
  assert.equal(logic.nationalIdsMatch("123", "1234"), false);
});

test("status gate rejects pending and blocked and allows legacy empty status", () => {
  assert.equal(logic.isLoginDenied("pending"), true);
  assert.equal(logic.isLoginDenied("Blocked"), true);
  assert.equal(logic.isLoginDenied("suspended"), true);
  assert.equal(logic.isLoginDenied("rejected"), true);
  assert.equal(logic.isLoginDenied("inactive"), true);
  assert.equal(logic.isLoginDenied("approved"), false);
  assert.equal(logic.isLoginDenied("active"), false);
  assert.equal(logic.isLoginDenied(""), false);
  assert.equal(logic.isLoginDenied(null), false);
  assert.equal(logic.isLoginDenied("enabled"), false);
});

test("evaluateCandidates never treats a national-id miss as success", () => {
  const base = {
    id: "doc-a",
    status: "active",
    companyId: "c1",
    orgId: "o1",
    createdAtMillis: 10,
    nationalIdMatches: false,
  };
  assert.equal(logic.evaluateCandidates([]).outcome, "not_found");
  assert.equal(logic.evaluateCandidates([base]).outcome, "wrong_national_id");
  assert.equal(
    logic.evaluateCandidates([{ ...base, nationalIdMatches: true, status: "pending" }]).outcome,
    "inactive",
  );
});

test("evaluateCandidates blocks globally when same national id is suspended on a different phone", () => {
  const decision = logic.evaluateCandidates([
    {
      id: "active-b",
      status: "active",
      companyId: "c2",
      orgId: "o2",
      createdAtMillis: 2,
      nationalIdMatches: true,
      phoneMatchesLogin: true,
    },
    {
      id: "suspended-a",
      status: "suspended",
      companyId: "c1",
      orgId: "o1",
      createdAtMillis: 1,
      nationalIdMatches: true,
      phoneMatchesLogin: false,
    },
  ]);
  assert.equal(decision.outcome, "inactive");
});

test("evaluateCandidates blocks globally when subscription_expired is enforced on another phone", () => {
  const decision = logic.evaluateCandidates([
    {
      id: "active-b",
      status: "active",
      companyId: "c2",
      orgId: "o2",
      createdAtMillis: 2,
      nationalIdMatches: true,
      phoneMatchesLogin: true,
    },
    {
      id: "expired-a",
      status: "suspended",
      statusReason: "subscription_expired",
      holds: { subscription_expired: { at: "2026-01-01" } },
      companyId: "c1",
      orgId: "o1",
      createdAtMillis: 1,
      nationalIdMatches: true,
      phoneMatchesLogin: false,
    },
  ]);
  assert.equal(decision.outcome, "inactive");
});

test("evaluateCandidates does not sign in without a phone match even when national id matches elsewhere", () => {
  const decision = logic.evaluateCandidates([
    {
      id: "other-phone",
      status: "active",
      companyId: "c1",
      orgId: "o1",
      createdAtMillis: 1,
      nationalIdMatches: true,
      phoneMatchesLogin: false,
    },
  ]);
  // TAS-682: an active profile on another phone says the phone is wrong.
  assert.equal(decision.outcome, "wrong_phone");
});

test("evaluateCandidates blocks login when any matched profile is suspended in another company", () => {
  const base = {
    companyId: "c1",
    orgId: "o1",
    createdAtMillis: 10,
    nationalIdMatches: true,
  };
  const decision = logic.evaluateCandidates([
    { ...base, id: "active-a", status: "active" },
    { ...base, id: "suspended-b", status: "suspended", companyId: "c2", orgId: "o2" },
  ]);
  assert.equal(decision.outcome, "inactive");
});

test("evaluateCandidates ignores shadow subscription_expired holds when status is still active", () => {
  const decision = logic.evaluateCandidates([
    {
      id: "active-a",
      status: "active",
      companyId: "c1",
      orgId: "o1",
      createdAtMillis: 1,
      nationalIdMatches: true,
    },
    {
      id: "shadow-b",
      status: "active",
      statusReason: "subscription_expired",
      holds: { subscription_expired: { at: "2026-01-01" } },
      companyId: "c2",
      orgId: "o2",
      createdAtMillis: 2,
      nationalIdMatches: true,
    },
  ]);
  assert.equal(decision.outcome, "ok");
  assert.deepEqual(decision.ids, ["active-a", "shadow-b"]);
});

test("chunkQueryValues splits in-query phone variants", () => {
  const values = Array.from({ length: 23 }, (_, index) => `010${String(index).padStart(8, "0")}`);
  const chunks = logic.chunkQueryValues(values, 10);
  assert.equal(chunks.length, 3);
  assert.equal(chunks[0].length, 10);
  assert.equal(chunks[2].length, 3);
});
test("evaluateCandidates keeps every allowed profile and picks a stable primary", () => {
  const decision = logic.evaluateCandidates([
    {
      id: "b",
      status: "pending",
      companyId: "c2",
      orgId: "o2",
      createdAtMillis: 1,
      nationalIdMatches: true,
    },
    {
      id: "z",
      status: "active",
      companyId: "c2",
      orgId: "o2",
      createdAtMillis: 50,
      nationalIdMatches: true,
    },
    {
      id: "a",
      status: "approved",
      companyId: "c1",
      orgId: "o1",
      createdAtMillis: 50,
      nationalIdMatches: true,
    },
  ]);
  assert.equal(decision.outcome, "ok");
  assert.equal(decision.primary.id, "a");
  assert.deepEqual(decision.ids, ["a", "z"]);
});

test("custom claims carry role and ids and never a national id", () => {
  const primary = {
    id: "delegate-doc",
    status: "active",
    companyId: "company-1",
    orgId: "org-1",
    createdAtMillis: 1,
    nationalIdMatches: true,
  };
  const other = { ...primary, id: "delegate-doc-2", companyId: "company-2", orgId: "org-2" };
  const claims = logic.buildCustomClaimsForProfiles(
    [primary, other],
    primary,
    ["delegate-doc", "delegate-doc-2"],
  );
  assert.equal(claims.role, "delegate");
  assert.equal(claims.delegateId, "delegate-doc");
  assert.equal(claims.companyId, "company-1");
  assert.equal(claims.orgId, "org-1");
  assert.deepEqual(claims.companyIds, ["company-1", "company-2"]);
  assert.deepEqual(claims.orgIds, ["org-1", "org-2"]);
  assert.equal(Object.prototype.hasOwnProperty.call(claims, "nationalId"), false);
  assert.equal(Object.prototype.hasOwnProperty.call(claims, "nationalityID"), false);
  assert.equal(Object.prototype.hasOwnProperty.call(claims, "phones"), false);
  assert.equal(logic.stableDelegateAuthUid("delegate-doc"), "delegate-doc");
});

test("custom claims include the bound device id", () => {
  const claims = logic.buildCustomClaims({
    id: "delegate-doc",
    status: "active",
    companyId: "company-1",
    orgId: "org-1",
    createdAtMillis: 1,
    nationalIdMatches: true,
  }, ["delegate-doc"], "install-device-1");
  assert.equal(claims.deviceId, "install-device-1");
});

test("decideDeviceBinding binds a legacy delegate and rebinds only after approval", () => {
  assert.deepEqual(logic.decideDeviceBinding({
    storedDeviceId: "",
    requestedDeviceId: "phone-a",
    approvedRequestId: null,
    pendingRequestId: null,
  }), { action: "bind", deviceId: "phone-a", consumeRequestId: null });

  assert.deepEqual(logic.decideDeviceBinding({
    storedDeviceId: "phone-a",
    requestedDeviceId: "phone-a",
    approvedRequestId: "req-1",
    pendingRequestId: null,
  }), { action: "allow", deviceId: "phone-a" });

  assert.deepEqual(logic.decideDeviceBinding({
    storedDeviceId: "phone-a",
    requestedDeviceId: "phone-b",
    approvedRequestId: null,
    pendingRequestId: "pending-1",
  }), {
    action: "mismatch",
    boundDeviceId: "phone-a",
    pendingRequestId: "pending-1",
  });

  assert.deepEqual(logic.decideDeviceBinding({
    storedDeviceId: "phone-a",
    requestedDeviceId: "phone-b",
    approvedRequestId: "req-1",
    pendingRequestId: "pending-1",
  }), { action: "bind", deviceId: "phone-b", consumeRequestId: "req-1" });
});

test("validateDeviceId requires a stable install id", () => {
  assert.equal(logic.validateDeviceId("").ok, false);
  assert.equal(logic.validateDeviceId("abc").reason, "invalid_device");
  assert.equal(logic.validateDeviceId("install-device-1").deviceId, "install-device-1");
});

test("custom claims include phone variants and never the national id", () => {
  const claims = logic.buildCustomClaims({
    id: "delegate-doc",
    status: "active",
    companyId: "company-1",
    orgId: "org-1",
    phone: "01234567890",
    createdAtMillis: 1,
    nationalIdMatches: true,
  }, ["delegate-doc"]);
  assert.ok(claims.phones.includes("01234567890"));
  assert.ok(claims.phones.includes("+201234567890"));
  assert.equal(Object.prototype.hasOwnProperty.call(claims, "nationalId"), false);
});

test("rate limit locks on the fifth failure and does not extend an active lock", () => {
  let state = null;
  const start = 1_000_000;
  for (let i = 0; i < 4; i++) {
    state = logic.recordFailedAttempt(state, start + i);
    assert.equal(state.locked, false);
  }
  state = logic.recordFailedAttempt(state, start + 4);
  assert.equal(state.locked, true);
  const lockedUntil = state.lockedUntilMs;
  const again = logic.recordFailedAttempt(state, start + 10);
  assert.equal(again.locked, true);
  assert.equal(again.lockedUntilMs, lockedUntil);

  const cleared = logic.clearedRateLimit(start + 20);
  assert.equal(cleared.failCount, 0);
  assert.equal(cleared.lockedUntilMs, 0);
});

test("extracts national id and phone aliases without preferring unrelated fields", () => {
  assert.equal(
    logic.extractNationalId({ nationalId: "111", nationalityID: "222" }),
    "222",
  );
  assert.equal(logic.extractPhone({ phone: "01000000000" }), "01000000000");
  const path = logic.idsFromDelegatePath(
    "organizations/org9/companies/co9/delegates/d9",
  );
  assert.deepEqual(path, { orgId: "org9", companyId: "co9" });
});

// TAS-22: staff accounts planted as a delegate doc id are refused.
const {isStaffAccountRecord} = require("../lib/delegate_login_logic");
test("isStaffAccountRecord: staff claim, password account or staff users role", () => {
  assert.equal(isStaffAccountRecord({claimRole: "super-admin", hasPassword: false, userDocRole: ""}), true);
  assert.equal(isStaffAccountRecord({claimRole: undefined, hasPassword: true, userDocRole: ""}), true);
  assert.equal(isStaffAccountRecord({claimRole: undefined, hasPassword: false, userDocRole: "company-admin"}), true);
  assert.equal(isStaffAccountRecord({claimRole: "delegate", hasPassword: true, userDocRole: "delegate"}), false);
  assert.equal(isStaffAccountRecord({claimRole: undefined, hasPassword: false, userDocRole: ""}), false);
  assert.equal(isStaffAccountRecord({claimRole: undefined, hasPassword: false, userDocRole: " Delegate "}), false);
});

test("TAS-373: a delegate waiting for its ID review gets its own refusal reason", () => {
  const base = {id: "doc-a", status: "pending", companyId: "c1", orgId: "o1", createdAtMillis: 10, nationalIdMatches: true};
  const idReview = logic.evaluateCandidates([{...base, statusReason: "supervisor_id_reupload"}]);
  assert.equal(idReview.outcome, "inactive");
  assert.equal(idReview.idReview, true);
  const plain = logic.evaluateCandidates([base]);
  assert.equal(plain.outcome, "inactive");
  assert.equal(plain.idReview, undefined);
});

// TAS-450: details.inactiveReason next to account_inactive.
test("TAS-450: inactiveReasonForCandidate reads holds, then the legacy statusReason", () => {
  const r = (c) => logic.inactiveReasonForCandidate({id: "d", companyId: "c", orgId: "o", createdAtMillis: 1, nationalIdMatches: true, ...c});
  assert.equal(r({status: "suspended", holds: {subscription_expired: {at: "x"}}}), "subscription_expired");
  assert.equal(r({status: "suspended", holds: {billing_cycle_reset: {at: "x"}, admin_suspend: {at: "y"}}}), "admin_suspend");
  assert.equal(r({status: "suspended", statusReason: "billing_cycle_reset"}), "billing_cycle_reset");
  assert.equal(r({status: "suspended", statusReason: "subscription-expired"}), "subscription_expired");
  assert.equal(r({status: "suspended", statusReason: "suspend"}), "admin_suspend");
  assert.equal(r({status: "suspended"}), "admin_suspend");
  assert.equal(r({status: "rejected", statusReason: "bad photo"}), "rejected");
  assert.equal(r({status: "pending"}), "pending_review");
  for (const status of ["blocked", "inactive", "disabled", "banned"]) {
    assert.equal(r({status}), "other");
  }
});

test("TAS-450: evaluateCandidates returns the highest-priority reason across profiles", () => {
  const base = {companyId: "c1", orgId: "o1", createdAtMillis: 10, nationalIdMatches: true};
  const pendingAndRejected = logic.evaluateCandidates([
    {...base, id: "a", status: "pending"},
    {...base, id: "b", status: "rejected"},
  ]);
  assert.equal(pendingAndRejected.outcome, "inactive");
  assert.equal(pendingAndRejected.inactiveReason, "rejected");

  const globalBlock = logic.evaluateCandidates([
    {...base, id: "a", status: "active", phoneMatchesLogin: true},
    {...base, id: "b", status: "suspended", holds: {subscription_expired: {at: "x"}}, phoneMatchesLogin: false},
    {...base, id: "c", status: "suspended", statusReason: "billing_cycle_reset"},
  ]);
  assert.equal(globalBlock.outcome, "inactive");
  // Review: only the same-phone profile (c, billing) explains the refusal.
  assert.equal(globalBlock.inactiveReason, "billing_cycle_reset");

  const otherPhoneOnly = logic.evaluateCandidates([
    {...base, id: "a", status: "active", phoneMatchesLogin: true},
    {...base, id: "b", status: "suspended", holds: {admin_suspend: {at: "x"}}, phoneMatchesLogin: false},
  ]);
  assert.equal(otherPhoneOnly.outcome, "inactive");
  assert.equal(otherPhoneOnly.inactiveReason, "other");

  // A shadow hold that differs from statusReason: the hold wins (as in the app).
  const shadow = logic.inactiveReasonForCandidate({
    ...base, id: "s", status: "suspended", statusReason: "subscription_expired",
    holds: {billing_cycle_reset: {at: "x"}},
  });
  assert.equal(shadow, "billing_cycle_reset");

  const blocked = logic.evaluateCandidates([{...base, id: "a", status: "blocked"}]);
  assert.equal(blocked.inactiveReason, "other");
});

test("TAS-450: a profile on another phone gives no reason, and wrong_national_id has none", () => {
  const base = {companyId: "c1", orgId: "o1", createdAtMillis: 10, nationalIdMatches: true};
  const otherPhone = logic.evaluateCandidates([
    {...base, id: "a", status: "rejected", phoneMatchesLogin: false},
  ]);
  assert.equal(otherPhone.outcome, "inactive");
  assert.equal(otherPhone.inactiveReason, "other");

  const bad = logic.evaluateCandidates([{...base, id: "a", status: "suspended", nationalIdMatches: false}]);
  assert.deepEqual(bad, {outcome: "wrong_national_id"});
});

test("TAS-450: shadow holds on an active profile still sign in (no reason)", () => {
  const decision = logic.evaluateCandidates([{
    id: "a", status: "active", holds: {subscription_expired: {at: "x"}},
    companyId: "c1", orgId: "o1", createdAtMillis: 1, nationalIdMatches: true,
  }]);
  assert.equal(decision.outcome, "ok");
  assert.equal(decision.inactiveReason, undefined);
});

test("describeQueryError keeps the code and never the message (TAS-466)", () => {
  const phone = "01234567890";
  const nationalId = "29001011234567";
  const indexMissing = Object.assign(
    new Error(`9 FAILED_PRECONDITION: query on ${nationalId} / ${phone} requires an index`),
    { code: 9 },
  );
  const out = logic.describeQueryError(indexMissing);
  assert.deepEqual(out, { code: "failed-precondition", reason: "missing index or failed precondition" });
  const logged = JSON.stringify(out);
  assert.ok(!logged.includes(phone));
  assert.ok(!logged.includes(nationalId));

  assert.equal(logic.describeQueryError({ code: "permission-denied" }).code, "permission-denied");
  assert.equal(logic.describeQueryError({ code: "UNAVAILABLE" }).code, "unavailable");
  assert.equal(logic.describeQueryError({ code: 42 }).code, "grpc-42");
  assert.deepEqual(logic.describeQueryError(new Error(`bad ${phone}`)), { code: "none", reason: "unexpected error" });
  // A code that is not a plain status name is not echoed either.
  const odd = logic.describeQueryError({ code: `x ${nationalId}` });
  assert.equal(odd.code, "unrecognized");
  assert.ok(!JSON.stringify(odd).includes(nationalId));
  assert.equal(logic.describeQueryError(null).code, "none");
  assert.equal(logic.describeQueryError("boom").code, "none");
  assert.equal(logic.describeQueryError(undefined).code, "none");
});

// TAS-541: dlg_ uid scheme and delegate id collisions.
{
  const L = require("../lib/delegate_login_logic");
  const t = require("node:test");
  const a = require("node:assert/strict");
  t.test("TAS-541: uidScheme only 'dlg' (any case) switches; anything else is legacy", () => {
    a.equal(L.requestedUidScheme("dlg"), "dlg");
    a.equal(L.requestedUidScheme(" DLG "), "dlg");
    for (const v of [undefined, null, "", "v2", 1, {}]) a.equal(L.requestedUidScheme(v), "");
  });
  t.test("TAS-541: dlg_ uid is 68 chars, stable, never the doc id; legacy unchanged", () => {
    const u = L.delegateAuthUid("abc", "dlg");
    a.match(u, /^dlg_[0-9a-f]{64}$/);
    a.equal(u, L.delegateAuthUid("abc", "dlg"));
    a.notEqual(u, L.delegateAuthUid("abd", "dlg"));
    a.equal(L.delegateAuthUid("abc", ""), "abc");
    a.deepEqual(L.delegateAuthUids("abc"), ["abc", u]);
  });
  t.test("TAS-541: same person = same national ID, or same phone when the doc has none", () => {
    const login = {phone: L.normalizePhone("01011112222"), nationalId: "29001011234567"};
    a.equal(L.isSamePersonDoc({nationalityID: "٢٩٠٠١٠١١٢٣٤٥٦٧"}, login), true);
    a.equal(L.isSamePersonDoc({nationalityID: "29009999999999", phoneNumber: "01011112222"}, login), false);
    a.equal(L.isSamePersonDoc({mobile: "+201011112222"}, login), true);
    a.equal(L.isSamePersonDoc({}, login), false);
  });
  t.test("TAS-541: colliding ids: other path, other person, not deleted", () => {
    const login = {phone: L.normalizePhone("01011112222"), nationalId: "29001011234567"};
    const others = [
      {id: "x", path: "a/x", data: {nationalityID: "29001011234567"}},
      {id: "x", path: "b/x", data: {nationalityID: "29009999999999"}},
      {id: "y", path: "b/y", data: {nationalityID: "29009999999999", status: "deleted"}},
      {id: "z", path: "own/z", data: {nationalityID: "29009999999999"}},
      {id: "q", path: "b/q", data: {nationalityID: "29009999999999"}},
    ];
    a.deepEqual(L.collidingDelegateIds(["x", "y", "z"], others, new Set(["own/z"]), login), ["x"]);
  });
}

// TAS-674: claims always fit Firebase's 1000-byte limit.
function chainProfiles(n) {
  const out = [];
  for (let i = 0; i < n; i++) {
    out.push({id: "AbCdEfGhIjKlMnOpQrSt", status: "active", companyId: `Company${String(i).padStart(14, "0")}`,
      orgId: `Organization${String(i).padStart(9, "0")}`, createdAtMillis: i, nationalIdMatches: true,
      phone: "01234567890"});
  }
  return out;
}

test("TAS-674: a 39-chain delegate gets compact claims under the limit", () => {
  const profiles = chainProfiles(39);
  const primary = profiles[0];
  const full = logic.buildCustomClaimsForProfiles(profiles, primary, [primary.id], "install-device-1");
  assert.ok(logic.claimsByteSize(full) > 1000, "the old claims overflowed");
  const fitted = logic.buildCompactDelegateClaims(profiles, primary, [primary.id], "install-device-1", true);
  assert.ok(fitted.bytes <= logic.DELEGATE_CLAIMS_MAX_BYTES);
  assert.deepEqual(fitted.dropped, ["orgIds", "companyIds"]);
  const c = fitted.claims;
  assert.equal(c.role, "delegate");
  assert.equal(c.delegateId, primary.id);
  assert.equal(c.orgId, primary.orgId);
  assert.equal(c.companyId, primary.companyId);
  assert.equal(c.deviceId, "install-device-1");
  assert.equal(c.otp_required, true);
  assert.equal(c.otp_verified, false);
  assert.deepEqual(c.delegateIds, [primary.id]);
  assert.ok(Array.isArray(c.phones) && c.phones.length > 0);
});

test("TAS-674: a few chains keep the lists", () => {
  const profiles = chainProfiles(3);
  const fitted = logic.buildCompactDelegateClaims(profiles, profiles[0], [profiles[0].id], undefined, false);
  assert.deepEqual(fitted.dropped, []);
  assert.equal(fitted.claims.orgIds.length, 3);
  assert.equal(fitted.claims.companyIds.length, 3);
  assert.equal(Object.prototype.hasOwnProperty.call(fitted.claims, "otp_required"), false);
});

test("TAS-674: fitDelegateClaims drops delegateIds and phones only when still too big", () => {
  const ids = Array.from({length: 60}, (_, i) => `delegate-${String(i).padStart(12, "0")}`);
  const fitted = logic.fitDelegateClaims({role: "delegate", delegateId: ids[0], orgId: "o", companyId: "c",
    delegateIds: ids, phones: ["01234567890"]});
  assert.deepEqual(fitted.dropped, ["delegateIds"]);
  assert.equal(fitted.claims.role, "delegate");
  assert.deepEqual(fitted.claims.phones, ["01234567890"]);
});

test("TAS-674: the membership doc lists every chain, company and id", () => {
  const profiles = chainProfiles(39);
  const m = logic.buildDelegateMembership(profiles, [profiles[0].id, profiles[0].id, ""]);
  assert.equal(m.orgIds.length, 39);
  assert.equal(m.companyIds.length, 39);
  assert.deepEqual(m.delegateIds, [profiles[0].id]);
});
