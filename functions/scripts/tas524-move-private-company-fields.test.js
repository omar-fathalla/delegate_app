// TAS-524: the move plan for one company doc (no Firestore).
//   node --test functions/scripts/tas524-move-private-company-fields.test.js
"use strict";
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {PRIVATE_FIELDS, planMove} = require("./tas524-move-private-company-fields");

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
