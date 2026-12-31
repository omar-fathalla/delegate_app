const test = require("node:test");
const assert = require("node:assert");
const L = require("../lib/check_delegate_duplicate_logic");

test("normalizeIdDigits trims, strips spaces, and maps Arabic digits", () => {
  assert.strictEqual(L.normalizeIdDigits(" 291 0101 "), "2910101");
  assert.strictEqual(L.normalizeIdDigits("٢٩١٠١٠١"), "2910101");
});

// TAS-818: the Emirates ID as printed on the card (784-YYYY-NNNNNNN-C) must
// normalize to digits only, like login does (delegate_login_logic.ts).
test("normalizeIdDigits strips hyphens and Unicode dashes from an Emirates ID (TAS-818)", () => {
  assert.strictEqual(L.normalizeIdDigits("784-1990-1234567-1"), "784199012345671");
  assert.ok(L.isValidDelegateNationalId(L.normalizeIdDigits("784-1990-1234567-1")));
  assert.ok(L.isValidEmiratesId(L.normalizeIdDigits("784-1990-1234567-1")));
  // Arabic-Indic digits with dashes, and spaces with dashes.
  assert.strictEqual(L.normalizeIdDigits("٧٨٤-١٩٩٠-١٢٣٤٥٦٧-١"), "784199012345671");
  assert.strictEqual(L.normalizeIdDigits("۷۸۴-۱۹۹۰-۱۲۳۴۵۶۷-۱"), "784199012345671");
  assert.strictEqual(L.normalizeIdDigits(" 784 - 1990 - 1234567 - 1 "), "784199012345671");
  // Dashes from copy/paste: U+2010..U+2015 and the minus sign U+2212.
  for (const dash of ["\u2010", "\u2011", "\u2012", "\u2013", "\u2014", "\u2015", "\u2212"]) {
    assert.strictEqual(L.normalizeIdDigits(`784${dash}1990${dash}1234567${dash}1`), "784199012345671", dash);
  }
  // Invisible marks from a copy out of Arabic text (Bidi.ltr isolates, LRM/RLM, ZWSP).
  assert.strictEqual(L.normalizeIdDigits("\u2066784-1990-1234567-1\u2069"), "784199012345671");
  assert.strictEqual(L.normalizeIdDigits("\u200E784\u200B1990\u200F1234567\u202A1\u202C"), "784199012345671");
  // Egyptian ID unchanged; other characters are not stripped (still rejected).
  assert.strictEqual(L.normalizeIdDigits("29001010100011"), "29001010100011");
  assert.strictEqual(L.normalizeIdDigits("784.1990.1234567.1"), "784.1990.1234567.1");
  assert.ok(!L.isValidDelegateNationalId(L.normalizeIdDigits("785-1990-1234567-1")));
});

test("guard: phone normalization stays the same with the TAS-818 separators", () => {
  const expected = L.phoneQueryVariants("01012345678");
  assert.deepStrictEqual(L.phoneQueryVariants("010-1234-5678"), expected);
  assert.deepStrictEqual(L.phoneQueryVariants("010\u20131234\u20135678"), expected);
  assert.strictEqual(L.normalizeEgyptianPhone("+20 10-1234-5678"), "01012345678");
  assert.ok(L.isValidEgyptianPhone("010-1234-5678"));
});

test("no hits is not a duplicate", () => {
  assert.deepStrictEqual(L.decideDuplicate("c1", []), {duplicate: false});
  assert.deepStrictEqual(L.publicDuplicateResult({duplicate: false}), {duplicate: false});
});

test("a hit in the caller's company is same_company and never returns a company name", () => {
  const d = L.decideDuplicate("c1", [
    {companyUID: "c1", companyName: "Acme", field: "nationalId"},
  ]);
  assert.deepStrictEqual(d, {duplicate: true, reason: "same_company", field: "nationalId"});
  assert.deepStrictEqual(L.publicDuplicateResult(d),
    {duplicate: true, reason: "same_company", field: "nationalId"});
});

test("a hit in another company returns only that company's name", () => {
  const d = L.decideDuplicate("c1", [
    {companyUID: "c2", companyName: "شركة النور", field: "phoneNumber"},
  ]);
  assert.strictEqual(d.duplicate, true);
  assert.strictEqual(d.reason, "another_company");
  assert.strictEqual(d.companyName, "شركة النور");
  assert.deepStrictEqual(L.publicDuplicateResult(d), {
    duplicate: true,
    reason: "another_company",
    companyName: "شركة النور",
    field: "phoneNumber",
  });
});

test("same-company takes precedence over a cross-company hit", () => {
  const d = L.decideDuplicate("c1", [
    {companyUID: "c2", companyName: "Other", field: "nationalId"},
    {companyUID: "c1", companyName: "Mine", field: "nationalId"},
  ]);
  assert.strictEqual(d.reason, "same_company");
  assert.ok(!d.companyName);
});

test("open request and existing delegate status gates", () => {
  assert.ok(L.isOpenRequestStatus("pending"));
  assert.ok(L.isOpenRequestStatus("approved"));
  assert.ok(!L.isOpenRequestStatus("rejected"));
  assert.ok(!L.isOpenRequestStatus("cancelled"));
  assert.ok(L.isExistingDelegateStatus("active"));
  assert.ok(L.isExistingDelegateStatus("suspended"));
  assert.ok(!L.isExistingDelegateStatus("inactive"));
});

test("normalizeEgyptianPhone folds +20, 0020, dashes, and spaces to 01xxxxxxxxx", () => {
  assert.strictEqual(L.normalizeEgyptianPhone("+201000000022"), "01000000022");
  assert.strictEqual(L.normalizeEgyptianPhone("00201000000022"), "01000000022");
  assert.strictEqual(L.normalizeEgyptianPhone("010-0000-0022"), "01000000022");
  assert.strictEqual(L.normalizeEgyptianPhone("010 0000 0022"), "01000000022");
  assert.strictEqual(L.normalizeEgyptianPhone("201000000022"), "01000000022");
  assert.strictEqual(L.normalizeEgyptianPhone("01000000022"), "01000000022");
});

test("phoneQueryVariants include local, +20, and 20 forms", () => {
  const v = L.phoneQueryVariants("+201000000022");
  assert.ok(v.includes("01000000022"));
  assert.ok(v.includes("201000000022") || v.includes("+201000000022"));
});

test("action_required is an open request status", () => {
  assert.ok(L.isOpenRequestStatus("action_required"));
});

test("isSameDelegateRecord matches id, uid, and request pointers", () => {
  assert.ok(L.isSameDelegateRecord({uid: "d1"}, "x", "d1"));
  assert.ok(L.isSameDelegateRecord({}, "d1", "d1"));
  assert.ok(L.isSameDelegateRecord({existingDelegateUid: "d1"}, "req", "d1"));
  assert.ok(!L.isSameDelegateRecord({uid: "d2"}, "x", "d1"));
  assert.ok(!L.isSameDelegateRecord({uid: "d1"}, "d1", ""));
});

test("phoneQueryVariants match stored dashes and spaces (L-1)", () => {
  const v = L.phoneQueryVariants("01000000073");
  assert.ok(v.includes("010-0000-0073"), v.join(","));
  assert.ok(v.includes("0100 000 0073"), v.join(","));
});

test("phoneQueryVariants include +20 spaced form (L-1)", () => {
  const v = L.phoneQueryVariants("01000000044");
  assert.ok(v.includes("+20 100 000 0044"), v.join(","));
});

test("isValidEgyptianNationalId requires 14 digits", () => {
  assert.ok(L.isValidEgyptianNationalId("29901010101011"));
  assert.ok(!L.isValidEgyptianNationalId("123"));
  assert.ok(!L.isValidEgyptianNationalId("abc' OR 1=1"));
  assert.ok(L.isValidEgyptianNationalId(L.normalizeIdDigits("٢٩٩٠١٠١٠١٠١٠١١")));
});

test("isValidEgyptianPhone accepts normalized 01xxxxxxxxx and rejects junk", () => {
  assert.ok(L.isValidEgyptianPhone("01000000022"));
  assert.ok(L.isValidEgyptianPhone("+201000000022"));
  assert.ok(L.isValidEgyptianPhone("010-0000-0022"));
  assert.ok(!L.isValidEgyptianPhone("abc"));
  assert.ok(!L.isValidEgyptianPhone("12345"));
  assert.ok(!L.isValidEgyptianPhone(""));
});

test("duplicateHitFromDoc treats missing companyUID as a legacy other-company hit", () => {
  const hit = L.duplicateHitFromDoc({organizationUID: "o9", fullName: "قديم"}, "phoneNumber");
  assert.strictEqual(hit.companyUID, "__legacy__:o9");
  assert.strictEqual(hit.companyName, "شركة غير محددة");
  assert.strictEqual(hit.field, "phoneNumber");
  const named = L.duplicateHitFromDoc({companyUID: "c1", companyName: "شركة 1"}, "nationalId");
  assert.strictEqual(named.companyUID, "c1");
  assert.strictEqual(named.companyName, "شركة 1");
});

test("isValidEgyptianNationalId enforces ^[0-9]{14}$ (M-5)", () => {
  assert.ok(L.isValidEgyptianNationalId("29001010100011"));
  assert.ok(!L.isValidEgyptianNationalId("2900101010001a"));
  assert.ok(!L.isValidEgyptianNationalId("2900-101010012"));
  assert.ok(!L.isValidEgyptianNationalId("٢٩٠٠١٠١٠١٠٠٠١١"));
  assert.ok(!L.isValidEgyptianNationalId("2900101010001"));
});

test("isExcludableDelegateRecord only skips same-company hits (L-7)", () => {
  const own = {uid: "d1", companyUID: "c1"};
  const other = {uid: "d1", companyUID: "c2"};
  assert.ok(L.isExcludableDelegateRecord(own, "x", "d1", "c1"));
  assert.ok(!L.isExcludableDelegateRecord(other, "x", "d1", "c1"));
  assert.ok(!L.isExcludableDelegateRecord(own, "x", "d1", ""));
  assert.ok(!L.isExcludableDelegateRecord(own, "x", "d2", "c1"));
});

test("isValidDelegateNationalId accepts Egyptian and Emirates IDs (TAS-724)", () => {
  assert.ok(L.isValidDelegateNationalId("29001010100011"));
  assert.ok(L.isValidDelegateNationalId("784199012345671"));
  assert.ok(L.isValidEmiratesId(L.normalizeIdDigits("٧٨٤١٩٩٠١٢٣٤٥٦٧١")));
  assert.ok(!L.isValidDelegateNationalId("785199012345671"));
  assert.ok(!L.isValidEmiratesId("78419901234567"));
  assert.ok(!L.isValidDelegateNationalId("7841990123456712"));
  assert.ok(!L.isValidDelegateNationalId("784-1990-1234567-1"));
  assert.ok(!L.isValidEgyptianNationalId("784199012345671"));
});

// TAS-743: a deleted delegate's requests must stop holding the national ID.
test("requestHoldsIdentity: open new_delegate / update holds, delete_delegate and marked ones do not", () => {
  assert.ok(L.requestHoldsIdentity({status: "pending", requestType: "new_delegate"}));
  assert.ok(L.requestHoldsIdentity({status: "approved", requestType: "new_delegate"}));
  assert.ok(L.requestHoldsIdentity({status: "action_required", requestType: "update_national_id"}));
  assert.ok(!L.requestHoldsIdentity({status: "approved", requestType: "delete_delegate"}));
  assert.ok(!L.requestHoldsIdentity({status: "pending", requestType: "delete_delegate"}));
  assert.ok(!L.requestHoldsIdentity({status: "approved", requestType: "new_delegate", delegateDeletedAt: {seconds: 1}}));
  assert.ok(!L.requestHoldsIdentity({status: "rejected", requestType: "new_delegate"}));
  assert.ok(!L.requestHoldsIdentity({status: "cancelled", requestType: "new_delegate"}));
});

test("planRequestOnDelegateDeleted: cancel unpaid open, mark paid open and approved, skip the rest", () => {
  const P = L.planRequestOnDelegateDeleted;
  assert.strictEqual(P({status: "pending", requestType: "new_delegate", paymentStatus: "waived"}), "cancel");
  assert.strictEqual(P({status: "pending", requestType: "update_national_id", paymentStatus: "not_required"}), "cancel");
  assert.strictEqual(P({status: "action_required", requestType: "renewal"}), "cancel");
  assert.strictEqual(P({status: "pending", requestType: "new_delegate", paymentStatus: "paid"}), "mark");
  assert.strictEqual(P({status: "approved", requestType: "new_delegate", paymentStatus: "paid"}), "mark");
  assert.strictEqual(P({status: "approved", requestType: "delete_delegate"}), "skip");
  // TAS-750: a pending delete request of a deleted delegate is closed, never left open.
  assert.strictEqual(P({status: "pending", requestType: "delete_delegate"}), "cancel");
  assert.strictEqual(P({status: "action_required", requestType: "delete_delegate", paymentStatus: "paid"}), "cancel");
  assert.strictEqual(P({status: "rejected", requestType: "new_delegate"}), "skip");
  assert.strictEqual(P({status: "pending", requestType: "new_delegate", delegateDeletedAt: {seconds: 1}}), "skip");
});

// TAS-1143
test("isPlausibleNewNationalId refuses an ID typed backwards and impossible dates", () => {
  const now = new Date("2026-12-31T12:00:00Z");
  const ok = (id) => L.isPlausibleNewNationalId(id, now);
  for (const id of ["29001010100011", "30002290100011", "29602290100011", "30512310100011", "784199012345671"]) {
    assert.ok(ok(id), id);
  }
  const reversed = [..."29001010100011"].reverse().join("");
  for (const id of [
    reversed,
    "19001010100011", // century digit
    "49001010100011",
    "29002300100011", // 30 February
    "29502290100011", // 29 February, not a leap year
    "29004310100011", // 31 April
    "29000100100011", // month 0
    "29013100100011", // month 13
    "29001000100011", // day 0
    "32701010100011", // future
    "2900101010001",
    "785199012345671",
  ]) assert.ok(!ok(id), id);
  // Stored IDs keep the old, format-only check.
  assert.ok(L.isValidDelegateNationalId(reversed));
});

test("publicDuplicateResult says which value matched", () => {
  for (const field of ["nationalId", "phoneNumber"]) {
    const same = L.decideDuplicate("c1", [{companyUID: "c1", companyName: "One", field}]);
    assert.deepStrictEqual(L.publicDuplicateResult(same), {duplicate: true, reason: "same_company", field});
    const other = L.decideDuplicate("c1", [{companyUID: "c2", companyName: "Two", field}]);
    assert.deepStrictEqual(L.publicDuplicateResult(other),
      {duplicate: true, reason: "another_company", companyName: "Two", field});
  }
});

test("UAE mobiles match in every stored form, Egyptian ones are unchanged", () => {
  for (const raw of ["0501234567", "+971501234567", "00971501234567", "971 50 123 4567", "501234567"]) {
    assert.equal(L.normalizeEgyptianPhone(raw), "0501234567", raw);
    const v = L.phoneQueryVariants(raw);
    for (const form of ["0501234567", "501234567", "971501234567", "+971501234567", "00971501234567"]) {
      assert.ok(v.includes(form), `${raw} -> ${form}`);
    }
  }
  assert.equal(L.normalizeEgyptianPhone("+201012345678"), "01012345678");
  assert.ok(!L.isValidEgyptianPhone("0501234567"));
});
