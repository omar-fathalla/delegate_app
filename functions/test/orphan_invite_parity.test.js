// TAS-693: the orphan invite account rules are copied in the web repo
// (youssefathalla/tashil functions/src/orphan-invite-account.ts). Both repos
// run the cases in test/fixtures/orphan-invite-cases.json (this repo holds the
// source). The hash below fails when the cases change without anyone updating
// it here, as a reminder to copy the file to the web and update its constant.
const test = require("node:test");
const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const L = require("../lib/staff_accounts_logic");

const SECTIONS = ["isOrphanInviteAccount", "inviteWasClaimed", "memberDocPaths", "normalizedEmails"];
// Same value in the web's orphan-invite-parity.spec.ts while the cases match.
const CASES_SHA256 = "c77e959817c9fa2e359deb0fe8ee493a7befa9e9b3e7a12cb09787b8f48ac425";

const V = JSON.parse(fs.readFileSync(path.join(__dirname, "fixtures", "orphan-invite-cases.json"), "utf8"));

/** sha256 of the case sections only (metadata such as appSha is left out), CRLF-proof. */
function casesHash(v) {
  return crypto.createHash("sha256")
    .update(JSON.stringify(SECTIONS.map((k) => [k, v[k]]))).digest("hex");
}

test("TAS-693: the cases hash matches (update it here and in the web copy together)", () => {
  assert.equal(casesHash(V), CASES_SHA256);
});

test("TAS-693: every section has cases", () => {
  for (const k of SECTIONS) assert.ok(Array.isArray(V[k]) && V[k].length > 0, k);
});

test("TAS-693: isOrphanInviteAccount", () => {
  for (const c of V.isOrphanInviteAccount) {
    assert.equal(L.isOrphanInviteAccount(c.input), c.expected, c.name);
  }
});

// TAS-691 plans orphanRefusalReason (the first reason, or null for an orphan).
// Not on dev yet; once it exists, null must mean exactly "orphan".
test("TAS-693: orphanRefusalReason, when present, is null only for an orphan", (t) => {
  if (typeof L.orphanRefusalReason !== "function") {
    t.skip("orphanRefusalReason not in staff_accounts_logic yet (TAS-691)");
    return;
  }
  for (const c of V.isOrphanInviteAccount) {
    assert.equal(L.orphanRefusalReason(c.input) === null, c.expected, c.name);
  }
});

test("TAS-693: inviteWasClaimed", () => {
  for (const c of V.inviteWasClaimed) assert.equal(L.inviteWasClaimed(c.input), c.expected, c.name);
});

test("TAS-693: memberDocPaths, in order", () => {
  for (const c of V.memberDocPaths) assert.deepEqual(L.memberDocPaths(c.o, c.c, c.uid), c.expected, c.name);
});

test("TAS-693: normalizedEmails, normalized first then as typed", () => {
  for (const c of V.normalizedEmails) assert.deepEqual(L.normalizedEmails(c.raw), c.expected, c.name);
});

test("TAS-693: the hash ignores metadata and CRLF, and catches a changed case", () => {
  const raw = fs.readFileSync(path.join(__dirname, "fixtures", "orphan-invite-cases.json"), "utf8");
  const crlf = JSON.parse(raw.replace(/\n/g, "\r\n"));
  assert.equal(casesHash(crlf), casesHash(V));
  assert.equal(casesHash({...V, appSha: "abc1234", "//": "other"}), casesHash(V));
  const changed = JSON.parse(raw);
  changed.inviteWasClaimed[0].expected = !changed.inviteWasClaimed[0].expected;
  assert.notEqual(casesHash(changed), casesHash(V));
});
