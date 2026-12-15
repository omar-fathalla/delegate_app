// TAS-541: migrate-delegate-dlg-uid.js plan and argument guards.
const test = require("node:test");
const assert = require("node:assert/strict");
const M = require("../scripts/migrate-delegate-dlg-uid");

const base = {docExists: true, legacyBinding: {deviceId: "aid_1"}, dlgBindingExists: false,
  legacyUser: {disabled: false, claims: {role: "delegate"}}, dlgUser: null};

test("copies the binding and creates the dlg_ user, legacy stays enabled", () => {
  assert.deepEqual(M.planDelegate(base, {}).actions, ["copy_binding", "create_dlg_user"]);
});

test("never overwrites an existing dlg_ binding or user (second run is a no-op)", () => {
  const p = M.planDelegate({...base, dlgBindingExists: true, dlgUser: {disabled: false, role: "delegate"}}, {});
  assert.deepEqual(p.actions, []);
  assert.equal(p.skip, "");
});

test("missing delegate is skipped", () => {
  assert.equal(M.planDelegate({...base, docExists: false}, {}).skip, "delegate_not_found");
});

test("--disable-legacy is refused without --min-version-enforced", () => {
  assert.throws(() => M.parseArgs(["--project", "tashil-dev", "--ids=a", "--disable-legacy"]), /min-version-enforced/);
  const a = M.parseArgs(["--project", "tashil-dev", "--ids=a", "--disable-legacy", "--min-version-enforced"]);
  assert.deepEqual(M.planDelegate(base, a).actions, ["copy_binding", "create_dlg_user", "disable_legacy"]);
});

test("--apply needs --ids and --backup", () => {
  assert.throws(() => M.parseArgs(["--project", "tashil-dev", "--apply"]), /--ids/);
  assert.throws(() => M.parseArgs(["--project", "tashil-dev", "--ids=a", "--apply"]), /--backup/);
});

test("backup claims drop phones", () => {
  assert.deepEqual(M.safeClaims({role: "delegate", phones: ["x"], delegateId: "d1"}), {role: "delegate", delegateId: "d1"});
});

test("a dlg_ user left without the delegate role gets the claims again", () => {
  const p = M.planDelegate({...base, dlgBindingExists: true, dlgUser: {disabled: false, role: ""}}, {});
  assert.deepEqual(p.actions, ["set_claims"]);
});
