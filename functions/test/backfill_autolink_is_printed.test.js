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
