// TAS-682: the sign-in decision table in evaluateCandidates (first row that
// applies wins), and the credential-failure details that say which field is
// wrong without any profile or supervisor data.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const logic = require("../lib/delegate_login_logic");

const PHONE = "01012345678";
const NID = "29001011234567";
const OTHER_NID = "29112129876543";

function cand(over) {
  return {
    id: "d1",
    status: "active",
    companyId: "c1",
    orgId: "o1",
    createdAtMillis: 1,
    hasIdentity: true,
    nationalIdMatches: true,
    phoneMatchesLogin: true,
    ...over,
  };
}

test("row 1: no candidate is not_found", () => {
  assert.deepEqual(logic.evaluateCandidates([]), {outcome: "not_found"});
});

test("row 2: a live profile on the login phone with another national ID is wrong_national_id", () => {
  assert.deepEqual(
    logic.evaluateCandidates([cand({nationalIdMatches: false})]),
    {outcome: "wrong_national_id"},
  );
  // Pending / suspended on the login phone still count as live and real.
  for (const status of ["pending", "suspended", "rejected"]) {
    assert.equal(
      logic.evaluateCandidates([cand({status, nationalIdMatches: false})]).outcome,
      "wrong_national_id",
      status,
    );
  }
});

test("row 2: the phone wins when the national ID belongs to another profile on another phone", () => {
  const decision = logic.evaluateCandidates([
    cand({id: "phone-owner", nationalIdMatches: false}),
    cand({id: "nid-owner", phoneMatchesLogin: false, companyId: "c2"}),
  ]);
  assert.deepEqual(decision, {outcome: "wrong_national_id"});
  // Same when the national-ID profile is suspended: nothing about it leaks.
  const suspended = logic.evaluateCandidates([
    cand({id: "phone-owner", nationalIdMatches: false}),
    cand({id: "nid-owner", status: "suspended", phoneMatchesLogin: false}),
  ]);
  assert.deepEqual(suspended, {outcome: "wrong_national_id"});
});

test("row 2 does not apply when a profile on the login phone has the right national ID (shared phone)", () => {
  const decision = logic.evaluateCandidates([
    cand({id: "wrong-id-same-phone", nationalIdMatches: false, createdAtMillis: 2}),
    cand({id: "right", createdAtMillis: 1}),
  ]);
  assert.equal(decision.outcome, "ok");
  assert.deepEqual(decision.ids, ["right"]);
});

test("row 3: a phone only on deleted or ghost profiles, no national-ID match, is not_found", () => {
  assert.deepEqual(
    logic.evaluateCandidates([cand({status: "deleted", nationalIdMatches: false})]),
    {outcome: "not_found"},
  );
  assert.deepEqual(
    logic.evaluateCandidates([cand({hasIdentity: false, nationalIdMatches: false})]),
    {outcome: "not_found"},
  );
  assert.deepEqual(
    logic.evaluateCandidates([
      cand({id: "a", status: "deleted", nationalIdMatches: false}),
      cand({id: "b", hasIdentity: false, nationalIdMatches: false}),
    ]),
    {outcome: "not_found"},
  );
});

test("row 4: a national ID only on ghosts is profile_missing", () => {
  assert.deepEqual(
    logic.evaluateCandidates([cand({hasIdentity: false})]),
    {outcome: "profile_missing"},
  );
  assert.deepEqual(
    logic.evaluateCandidates([cand({hasIdentity: false, phoneMatchesLogin: false})]),
    {outcome: "profile_missing"},
  );
});

test("row 5: a suspended profile on another phone blocks with no reason (suspended wins)", () => {
  const decision = logic.evaluateCandidates([
    cand({id: "s", status: "suspended", phoneMatchesLogin: false}),
  ]);
  assert.equal(decision.outcome, "inactive");
  assert.equal(decision.inactiveReason, "other");
  // Suspended elsewhere beats an active profile elsewhere (not wrong_phone).
  const both = logic.evaluateCandidates([
    cand({id: "s", status: "suspended", phoneMatchesLogin: false}),
    cand({id: "a", phoneMatchesLogin: false, companyId: "c2"}),
  ]);
  assert.equal(both.outcome, "inactive");
});

test("row 6: a national ID only on deleted profiles is deleted", () => {
  assert.deepEqual(
    logic.evaluateCandidates([cand({status: "deleted", phoneMatchesLogin: false})]),
    {outcome: "deleted"},
  );
  assert.deepEqual(
    logic.evaluateCandidates([cand({status: "deleted"})]),
    {outcome: "deleted"},
  );
});

test("row 7: an active profile on another phone is wrong_phone (the DEL-1812 case)", () => {
  assert.deepEqual(
    logic.evaluateCandidates([cand({phoneMatchesLogin: false})]),
    {outcome: "wrong_phone"},
  );
  // Legacy empty status counts as active.
  assert.deepEqual(
    logic.evaluateCandidates([cand({status: "", phoneMatchesLogin: false})]),
    {outcome: "wrong_phone"},
  );
  // A deleted profile on the login phone does not change it.
  assert.deepEqual(
    logic.evaluateCandidates([
      cand({id: "old", status: "deleted", nationalIdMatches: false}),
      cand({id: "live", phoneMatchesLogin: false}),
    ]),
    {outcome: "wrong_phone"},
  );
});

test("row 7 does not apply when a profile on the login phone has the national ID (its own reason wins)", () => {
  // Active in company A on another phone, ID under review in company B on
  // the login phone: the phone is right, so the review notice shows.
  const review = logic.evaluateCandidates([
    cand({id: "a", phoneMatchesLogin: false}),
    cand({id: "b", status: "pending", statusReason: "supervisor_id_reupload", companyId: "c2"}),
  ]);
  assert.equal(review.outcome, "inactive");
  assert.equal(review.idReview, true);
  const pending = logic.evaluateCandidates([
    cand({id: "a", phoneMatchesLogin: false}),
    cand({id: "b", status: "pending", companyId: "c2"}),
  ]);
  assert.equal(pending.outcome, "inactive");
  assert.equal(pending.inactiveReason, "pending_review");
});

test("row 8: only pending / rejected on another phone stays inactive with reason other", () => {
  for (const status of ["pending", "rejected"]) {
    const decision = logic.evaluateCandidates([cand({status, phoneMatchesLogin: false})]);
    assert.equal(decision.outcome, "inactive", status);
    assert.equal(decision.inactiveReason, "other", status);
  }
});

test("row 9: inactive on the login phone and ok are unchanged", () => {
  const pending = logic.evaluateCandidates([cand({status: "pending"})]);
  assert.equal(pending.outcome, "inactive");
  assert.equal(pending.inactiveReason, "pending_review");
  const ok = logic.evaluateCandidates([cand({})]);
  assert.equal(ok.outcome, "ok");
  assert.equal(ok.primary.id, "d1");
});

test("stored phone formats map to the same login phone (no false wrong_phone)", () => {
  const login = {phone: PHONE, nationalId: NID};
  for (const stored of ["01012345678", "+201012345678", "00201012345678", "1012345678", "٠١٠١٢٣٤٥٦٧٨"]) {
    const c = logic.candidateFromDelegateDoc(
      "organizations/o1/companies/c1/delegates/d1",
      "d1",
      {phoneNumber: stored, nationalityID: NID, fullName: "X", status: "active"},
      login,
    );
    assert.ok(c, stored);
    assert.equal(c.phoneMatchesLogin, true, stored);
    assert.equal(logic.evaluateCandidates([c]).outcome, "ok", stored);
  }
  const elsewhere = logic.candidateFromDelegateDoc(
    "organizations/o1/companies/c1/delegates/d1",
    "d1",
    {phoneNumber: "01099999999", nationalityID: NID, fullName: "X", status: "active"},
    login,
  );
  assert.equal(logic.evaluateCandidates([elsewhere]).outcome, "wrong_phone");
  const wrongId = logic.candidateFromDelegateDoc(
    "organizations/o1/companies/c1/delegates/d1",
    "d1",
    {phoneNumber: "+20 101 234 5678", nationalityID: OTHER_NID, fullName: "X", status: "active"},
    login,
  );
  assert.equal(logic.evaluateCandidates([wrongId]).outcome, "wrong_national_id");
});

test("badCredentialsDetails carries only the reason and the field", () => {
  assert.deepEqual(logic.badCredentialsDetails("wrong_phone"), {reason: "bad_credentials", field: "phone"});
  assert.deepEqual(
    logic.badCredentialsDetails("wrong_national_id"),
    {reason: "bad_credentials", field: "national_id"},
  );
  assert.deepEqual(logic.badCredentialsDetails("not_found"), {reason: "bad_credentials"});
  for (const outcome of ["wrong_phone", "wrong_national_id", "not_found"]) {
    const keys = Object.keys(logic.badCredentialsDetails(outcome));
    for (const k of keys) assert.ok(["reason", "field"].includes(k), `${outcome}: ${k}`);
  }
});

test("the decisions for wrong_phone / wrong_national_id hold no profile or supervisor data", () => {
  const rich = {supervisorName: "S", supervisorPhone: "01000000000", fullName: "N", phone: "0109"};
  const wp = logic.evaluateCandidates([cand({...rich, phoneMatchesLogin: false})]);
  const wn = logic.evaluateCandidates([cand({...rich, nationalIdMatches: false})]);
  assert.deepEqual(Object.keys(wp), ["outcome"]);
  assert.deepEqual(Object.keys(wn), ["outcome"]);
});

test("nationalIdRateLimitDocId normalizes the national ID and never equals the phone key", () => {
  assert.equal(
    logic.nationalIdRateLimitDocId("2900 1011 234567"),
    logic.nationalIdRateLimitDocId("٢٩٠٠١٠١١٢٣٤٥٦٧"),
  );
  assert.notEqual(logic.nationalIdRateLimitDocId(NID), logic.rateLimitDocId(NID));
  assert.match(logic.nationalIdRateLimitDocId(NID), /^[0-9a-f]{64}$/);
  assert.ok(!logic.nationalIdRateLimitDocId(NID).includes(NID));
});

// TAS-833: status refusals count on the national ID lock only when the typed
// phone is on no profile with that national ID.
test("TAS-833: isNationalIdOnlyAttempt", () => {
  // Owner on the right phone (deleted / suspended / ghost on this phone).
  assert.equal(logic.isNationalIdOnlyAttempt([cand({status: "deleted"})]), false);
  // Suspended copy on another phone, active one on the login phone: owner.
  assert.equal(logic.isNationalIdOnlyAttempt([
    cand({id: "a"}),
    cand({id: "s", status: "suspended", phoneMatchesLogin: false}),
  ]), false);
  // National ID found only on other phones: a probe.
  assert.equal(logic.isNationalIdOnlyAttempt([cand({status: "deleted", phoneMatchesLogin: false})]), true);
  assert.equal(logic.isNationalIdOnlyAttempt([
    cand({id: "s", status: "suspended", phoneMatchesLogin: false}),
    cand({id: "x", nationalIdMatches: false, phoneMatchesLogin: true}),
  ]), true);
});
