/**
 * TAS-860: pure helpers onDelegateLinkDeleted uses to close the requests it
 * finds by the deleted copy's national ID / phone (the app no longer deletes
 * them itself).
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const {requestIdentityTerms} = require("../lib/check_delegate_duplicate_query");
const {
  identityMatchSkipReason,
  requestCreatedAtMs,
  requestOwnerUid,
} = require("../lib/check_delegate_duplicate_logic");

const NID = "29001010108601";

test("identity terms: both national ID fields, every phone variant, normalized and de-duplicated", () => {
  const terms = requestIdentityTerms({
    nationalIds: [NID, ` ${NID} `, Number("29001010108602"), "٢٩٠٠١٠١٠١٠٨٦٠٣"],
    phones: ["01500086001", "+201500086001"],
  });
  const nid = terms.filter((t) => t.kind === "nationalId");
  assert.deepEqual(nid.map((t) => `${t.field}=${t.value}`), [
    `nationalId=${NID}`, `nationalityID=${NID}`,
    "nationalId=29001010108602", "nationalityID=29001010108602",
    "nationalId=29001010108603", "nationalityID=29001010108603",
  ]);
  const phones = terms.filter((t) => t.kind === "phoneNumber").map((t) => t.value);
  assert.ok(phones.includes("01500086001"));
  assert.ok(phones.includes("+201500086001"));
  assert.ok(phones.includes("00201500086001"));
  assert.equal(new Set(phones).size, phones.length, "no duplicate phone query");
  assert.ok(terms.every((t) => t.field === "phoneNumber" || t.kind === "nationalId"));
});

test("identity terms: a value of separators only (or empty / not a string) is dropped, never queried as ''", () => {
  const terms = requestIdentityTerms({
    nationalIds: ["-", "​", "", "   ", null, undefined, {}, NaN],
    phones: ["-", "", "‎", null, 0],
  });
  assert.deepEqual(terms, []);
});

test("request owner: delegateUid, then existingDelegateUid, then the doc id of a new_delegate", () => {
  assert.equal(requestOwnerUid({delegateUid: "a", existingDelegateUid: "b"}, "doc"), "a");
  assert.equal(requestOwnerUid({existingDelegateUid: "b"}, "doc"), "b");
  assert.equal(requestOwnerUid({requestType: "new_delegate"}, "doc"), "doc");
  assert.equal(requestOwnerUid({}, "doc"), "doc", "no requestType = new_delegate (TAS-780)");
  assert.equal(requestOwnerUid({requestType: "update_phone"}, "doc"), "");
});

test("createdAt: Timestamp, ISO string, missing", () => {
  assert.equal(requestCreatedAtMs({toMillis: () => 1234}), 1234);
  assert.equal(requestCreatedAtMs({_seconds: 2}), 2000);
  assert.equal(requestCreatedAtMs("2026-12-13T10:00:00.000Z"), Date.parse("2026-12-13T10:00:00.000Z"));
  assert.equal(requestCreatedAtMs(undefined), null);
  assert.equal(requestCreatedAtMs("not a date"), null);
});

const DELETED_AT = Date.parse("2026-12-13T12:00:00.000Z");
const decide = (data, over = {}) => identityMatchSkipReason({
  data, docId: "req-x", delegateId: "dX", deletedAtMs: DELETED_AT,
  matchedByNationalId: true, deletedNationalIds: [NID], ...over,
});

test("identity match: a request about nobody, made before the delete, is closed", () => {
  assert.equal(decide({requestType: "update_phone", nationalId: NID}), null);
  assert.equal(decide({requestType: "update_phone", createdAt: "2026-12-13T11:00:00.000Z"}), null);
  assert.equal(decide({requestType: "update_phone", createdAt: {toMillis: () => DELETED_AT - 1}}), null);
});

test("identity match: the deleted delegate's own request is closed", () => {
  assert.equal(decide({requestType: "update_phone", existingDelegateUid: "dX"}), null);
  assert.equal(decide({requestType: "new_delegate"}, {docId: "dX"}), null);
});

test("identity match: another owner is skipped always, with or without a copy", () => {
  assert.equal(decide({requestType: "new_delegate", nationalId: NID}, {docId: "dY"}), "other_owner");
  assert.equal(decide({nationalId: NID}, {docId: "dY"}), "other_owner");
  assert.equal(decide({requestType: "update_phone", existingDelegateUid: "dY"}), "other_owner");
  assert.equal(decide({requestType: "update_phone", delegateUid: "dY"}), "other_owner");
});

test("identity match: renewal requests (company requests) are never touched", () => {
  assert.equal(decide({requestType: "renewal", nationalId: "", phoneNumber: ""}), "renewal");
});

test("identity match: made after the delete (Timestamp or ISO) is skipped", () => {
  assert.equal(decide({requestType: "update_phone", createdAt: "2026-12-13T12:00:01.000Z"}), "created_after_delete");
  assert.equal(decide({requestType: "update_phone", createdAt: {toMillis: () => DELETED_AT + 5}}), "created_after_delete");
});

test("identity match: phone only, with another national ID on the request, is skipped", () => {
  const phoneOnly = {matchedByNationalId: false};
  assert.equal(decide({requestType: "update_phone", nationalId: "29001010108699"}, phoneOnly), "other_national_id");
  assert.equal(decide({requestType: "update_phone", nationalId: NID}, phoneOnly), null);
  assert.equal(decide({requestType: "update_phone"}, phoneOnly), null, "no national ID on the request");
});

test("createdAt: an ISO string with no zone offset (app local time) counts as unknown, not later", () => {
  assert.equal(requestCreatedAtMs("2026-12-13T13:00:00.000"), null);
  assert.equal(requestCreatedAtMs("2026-12-13T13:00:00.000+02:00"), Date.parse("2026-12-13T11:00:00.000Z"));
  assert.equal(decide({requestType: "update_phone", createdAt: "2026-12-13T13:00:00.000"}), null,
    "11:00Z written as Cairo local time is before a 12:00Z delete");
});
