/**
 * TAS-501: identity check and backfill classification for delegatePublicId
 * (pure).
 */
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {sameDelegateIdentity} = require("../lib/delegate_login_logic");
const {filterCopiesByIdentity, classifyBackfillGroup} = require("../lib/delegate_public_id_logic");

const P = (org, id) => `organizations/${org}/companies/CO/delegates/${id}`;
const NID = "29001010150101";
const NID2 = "29001010150102";

test("sameDelegateIdentity: national ID, else phone, else no data", () => {
  assert.equal(sameDelegateIdentity({nationalityID: NID}, {nationalId: NID}), "same");
  assert.equal(sameDelegateIdentity({nationalityID: NID}, {nationalityID: NID2}), "different");
  // national ID on one side only: the phone decides
  assert.equal(sameDelegateIdentity({nationalityID: NID, phoneNumber: "01011111111"},
      {phoneNumber: "+201011111111"}), "same");
  assert.equal(sameDelegateIdentity({nationalityID: NID, phoneNumber: "01011111111"},
      {phoneNumber: "01022222222"}), "different");
  assert.equal(sameDelegateIdentity({nationalityID: NID}, {fullName: "x"}), "no_data");
  assert.equal(sameDelegateIdentity({}, {}), "no_data");
});

test("filter: explicit uid copies are references; loose copies must match them or users/{uid}", () => {
  const ref = {path: P("A", "u"), data: {uid: "u", fullName: "x", nationalityID: NID}};
  const same = {path: P("B", "u"), data: {fullName: "x", nationalityID: NID}};
  const other = {path: P("C", "u"), data: {fullName: "y", nationalityID: NID2}};
  const blank = {path: P("D", "u"), data: {fullName: "z"}};
  const foreign = {path: P("E", "u"), data: {uid: "someone", fullName: "w", nationalityID: NID}};
  const stub = {path: P("F", "u"), data: {boundDeviceId: "dev"}};
  const r = filterCopiesByIdentity("u", [ref, same, other, blank, foreign, stub], null);
  assert.deepEqual(r.copies.map((c) => c.path), [P("A", "u"), P("B", "u")]);
  assert.deepEqual(r.collisions, [
    {path: P("E", "u"), reason: "different"},
    {path: P("C", "u"), reason: "different"},
    {path: P("D", "u"), reason: "no_data"},
  ]);
  // users/{uid} is a reference too
  const viaUser = filterCopiesByIdentity("u", [same], {path: "users/u", data: {nationalityID: NID}});
  assert.deepEqual(viaUser.copies.map((c) => c.path), [P("B", "u")]);
});

test("filter: no reference: loose copies must all match the first", () => {
  const a = {path: P("A", "k"), data: {fullName: "x", nationalityID: NID}};
  const b = {path: P("B", "k"), data: {fullName: "x", nationalityID: NID}};
  const c = {path: P("C", "k"), data: {fullName: "y", nationalityID: NID2}};
  assert.equal(filterCopiesByIdentity("k", [a, b], null).copies.length, 2);
  const r = filterCopiesByIdentity("k", [a, c], null);
  assert.equal(r.copies.length, 0);
  assert.deepEqual(r.collisions.map((x) => x.reason), ["different", "different"]);
  assert.equal(filterCopiesByIdentity("k", [a], null).copies.length, 1, "alone: nothing to compare");
});

test("classify: collision, then multi code (users included), then missing", () => {
  const act = {fullName: "x", status: "active", nationalityID: NID};
  assert.equal(classifyBackfillGroup("u", [
    {path: P("A", "u"), data: {...act, uid: "u"}},
    {path: P("B", "u"), data: {fullName: "y", nationalityID: NID2, status: "active"}},
  ], null).kind, "collision");
  // a missing copy plus two different codes: multi_code, never "missing"
  assert.equal(classifyBackfillGroup("u", [
    {path: P("A", "u"), data: {...act, uid: "u", delegatePublicId: "DEL-0001"}},
    {path: P("B", "u"), data: {...act, uid: "u", delegatePublicId: "DEL-0002"}},
    {path: P("C", "u"), data: {...act, uid: "u"}},
  ], null).kind, "multi_code");
  assert.equal(classifyBackfillGroup("u", [
    {path: P("A", "u"), data: {...act, uid: "u", delegatePublicId: "DEL-0001"}},
  ], {path: "users/u", data: {delegatePublicId: "DEL-0009"}}).kind, "multi_code");
  const miss = classifyBackfillGroup("u", [
    {path: P("A", "u"), data: {...act, uid: "u", delegatePublicId: "DEL-0001"}},
    {path: P("B", "u"), data: {...act}},
  ], null);
  assert.equal(miss.kind, "missing");
  assert.deepEqual(miss.plan, {canonical: "DEL-0001", allocate: false, paths: [P("B", "u")]});
  const fresh = classifyBackfillGroup("n", [{path: P("A", "n"), data: {...act, uid: "n", status: "Active "}}], null);
  assert.equal(fresh.kind, "missing");
  assert.equal(fresh.plan.allocate, true);
  assert.equal(classifyBackfillGroup("p", [{path: P("A", "p"), data: {...act, uid: "p", status: "pending"}}], null).kind,
      "ok");
});
