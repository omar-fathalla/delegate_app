// TAS-524: the move plan for one company doc (no Firestore).
//   node --test functions/scripts/tas524-move-private-company-fields.test.js
"use strict";
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {PRIVATE_FIELDS, planMove, tallyPlan, classifyUpdateError, assertBackupOutsideRepo} =
  require("./tas524-move-private-company-fields");

const old = {
  name: "Fake Co",
  documentUrls: {commercialRegister: "u1", taxCard: "u2"},
  commercialRegisterNumber: "CR-1",
  taxCardNumber: "TX-1",
  phone: "01000000099",
  email: "fake-co@tashil-dev.test",
};

test("the five fields", () => {
  assert.deepEqual(PRIVATE_FIELDS,
    ["documentUrls", "commercialRegisterNumber", "taxCardNumber", "phone", "email"]);
});

test("first run copies every value and removes the five fields", () => {
  const p = planMove(old, undefined);
  assert.deepEqual(p.toRemove, PRIVATE_FIELDS);
  assert.deepEqual(Object.keys(p.toCopy), PRIVATE_FIELDS);
  assert.deepEqual(p.conflicts, []);
  assert.equal(p.toCopy.name, undefined);
});

test("a second run (fields gone) does nothing", () => {
  const p = planMove({name: "Fake Co"}, {...old});
  assert.deepEqual(p.toRemove, []);
  assert.deepEqual(p.toCopy, {});
});

test("after a half-done run: same values are not copied again", () => {
  const p = planMove(old, {phone: "01000000099", taxCardNumber: "TX-1"});
  assert.deepEqual(Object.keys(p.toCopy).sort(),
    ["commercialRegisterNumber", "documentUrls", "email"]);
  assert.deepEqual(p.conflicts, []);
});

test("a different private value: both kept, field stays, reported", () => {
  const p = planMove(old, {phone: "01000000000"});
  assert.equal(p.toCopy.phone, undefined);
  assert.deepEqual(p.conflicts, ["phone"]);
  assert.ok(!p.toRemove.includes("phone"));
  assert.equal(p.toRemove.length, 4);
});

test("empty values are removed but not copied", () => {
  const p = planMove({phone: "", email: null, documentUrls: {}}, undefined);
  assert.deepEqual(p.toRemove, ["documentUrls", "phone", "email"]);
  assert.deepEqual(p.toCopy, {});
  assert.deepEqual(p.fields, []);
});

test("only FAILED_PRECONDITION is a retry; other errors are failures (Grok review)", () => {
  assert.deepEqual(classifyUpdateError({code: 9}), {kind: "retried"});
  assert.deepEqual(classifyUpdateError({code: "failed-precondition"}), {kind: "retried"});
  assert.deepEqual(classifyUpdateError({code: 5}), {kind: "failed", code: "5"});
  assert.deepEqual(classifyUpdateError({code: 7}), {kind: "failed", code: "7"});
  assert.deepEqual(classifyUpdateError(new Error("x")), {kind: "failed", code: "unknown"});
});

test("the backup must be outside the repo (Grok review)", () => {
  assert.throws(() => assertBackupOutsideRepo("/repo/tas524-backup.json", "/repo"), /outside/);
  assert.throws(() => assertBackupOutsideRepo("/repo/functions/b.json", "/repo"), /outside/);
  assert.doesNotThrow(() => assertBackupOutsideRepo("/home/me/tas524-backup.json", "/repo"));
  assert.doesNotThrow(() => assertBackupOutsideRepo("/repo-other/b.json", "/repo"));
});

test("a doc whose fields all conflict is still counted (Grok review, 7 Dec)", () => {
  const other = {
    documentUrls: {commercialRegister: "x1", taxCard: "x2"},
    commercialRegisterNumber: "CR-9",
    taxCardNumber: "TX-9",
    phone: "01000000000",
    email: "other@tashil-dev.test",
  };
  const p = planMove(old, other);
  assert.deepEqual(p.toRemove, []);
  assert.deepEqual(p.conflicts, PRIVATE_FIELDS);
  assert.deepEqual(tallyPlan(p), {withAny: true, conflict: true});
});

test("a doc with nothing left is not counted", () => {
  assert.deepEqual(tallyPlan(planMove({name: "Fake Co"}, {...old})),
    {withAny: false, conflict: false});
  assert.deepEqual(tallyPlan(planMove({name: "Fake Co", phone: ""}, undefined)),
    {withAny: false, conflict: false});
});
