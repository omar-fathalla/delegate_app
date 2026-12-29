const test = require("node:test");
const assert = require("node:assert/strict");
const B = require("../scripts/backfill-autolink-is-printed");
const {PROD_PROJECTS} = require("../scripts/p0-common");

test("TAS-1154 backfill: only auto-linked copies without the field", () => {
  assert.equal(B.needsFlag({autoLinked: true}), true);
  for (const d of [{}, {autoLinked: false}, {autoLinked: true, isPrinted: true}, {autoLinked: true, isPrinted: false}]) {
    assert.equal(B.needsFlag(d), false);
  }
});

test("TAS-1154 backfill: guards", () => {
  const safe = (...a) => B.assertSafe(B.parseArgs(a));
  const prod = [...PROD_PROJECTS][0];
  assert.equal(safe("--project", "tashil-dev"), "tashil-dev");
  assert.throws(() => safe());
  assert.throws(() => safe("--project", "other-project"));
  assert.throws(() => safe("--project", "tashil-dev", "--apply"));
  assert.throws(() => safe("--project", prod));
  assert.throws(() => safe("--project", prod, "--apply", "--rollback", "x"));
  assert.equal(safe("--project", prod, "--read-only-prod"), prod);
});

test("TAS-1154 backfill: --org limits the run to one chain", () => {
  const path = "organizations/orgA/companies/c1/delegates/d1";
  assert.equal(B.inOrg(path, ""), true);
  assert.equal(B.inOrg(path, "orgA"), true);
  assert.equal(B.inOrg(path, "org"), false);
  assert.equal(B.inOrg(path, "orgB"), false);
  assert.equal(B.parseArgs(["--org", "orgA"]).org, "orgA");
  for (const bad of [["--org"], ["--org", "--apply"], ["--org", "a/b"]]) {
    assert.throws(() => B.parseArgs(bad), /--org/);
  }
});

test("TAS-1158 backfill: --originals takes active originals only, and one chain only", () => {
  assert.equal(B.needsFlagOriginal({status: "active"}), true);
  for (const d of [{status: "pending"}, {status: "active", autoLinked: true},
    {status: "active", isPrinted: true}, {status: "active", isPrinted: false}]) {
    assert.equal(B.needsFlagOriginal(d), false);
  }
  const args = ["--project", "tashil-dev", "--originals"];
  assert.throws(() => B.assertSafe(B.parseArgs(args)), /--org/);
  assert.equal(B.assertSafe(B.parseArgs([...args, "--org", "orgA"])), "tashil-dev");
});
