const {describe, test} = require("node:test");
const assert = require("node:assert/strict");
const {
  planRecord, wouldReverify, previousOf, newReport, tally, parseArgs,
} = require("../scripts/backfill-attendance-company-id");

describe("TAS-828 attendance companyId backfill", () => {
  test("companyUID only: companyId gets the raw value", () => {
    assert.deepEqual(planRecord({companyUID: "co1"}), {status: "backfill", patch: {companyId: "co1"}});
    assert.deepEqual(planRecord({companyUID: "co1", companyId: ""}), {status: "backfill", patch: {companyId: "co1"}});
  });

  test("a log that already has companyId is never touched", () => {
    assert.equal(planRecord({companyUID: "co1", companyId: "co1"}).status, "same");
    assert.equal(planRecord({companyId: "co1"}).status, "has_company_id");
  });

  test("mismatch, non-string and spaced values go to the report only", () => {
    assert.equal(planRecord({companyUID: "co1", companyId: "co2"}).status, "mismatch");
    assert.equal(planRecord({companyUID: 12}).status, "non_string");
    assert.equal(planRecord({companyUID: " co1 "}).status, "untrimmed");
    assert.equal(planRecord({companyUID: "  "}).status, "untrimmed");
    assert.equal(planRecord({}).status, "no_company");
    for (const d of [{companyUID: "a", companyId: "b"}, {companyUID: 12}, {companyUID: " a"}]) {
      assert.equal(planRecord(d).patch, undefined);
    }
  });

  test("the dry run counts logs the verify trigger would re-check", () => {
    assert.equal(wouldReverify({}), true);
    assert.equal(wouldReverify({verifiedFor: "1,2|o|b"}), false);
    const r = newReport({});
    const ts = {toDate: () => new Date("2026-10-05T08:00:00Z")};
    tally(r, "a", {companyUID: "co", organizationId: "org_dev_test", timestamp: ts}, planRecord({companyUID: "co"}), 5);
    tally(r, "b", {companyUID: "co", verifiedFor: "x", organizationId: "org_dev_test", timestamp: ts},
        planRecord({companyUID: "co"}), 5);
    tally(r, "c", {companyUID: "x", companyId: "y"}, planRecord({companyUID: "x", companyId: "y"}), 5);
    assert.equal(r.counts.backfill, 2);
    assert.equal(r.wouldReverify, 1);
    assert.deepEqual(r.backfillByOrgMonth, {"org_dev_test 2026-10": 2});
    assert.deepEqual(r.examples.mismatch, ["c"]);
  });

  test("the backup keeps the old companyId and verdict fields", () => {
    assert.deepEqual(previousOf({companyUID: "co"}), {companyId: null});
    assert.deepEqual(previousOf({companyId: "", verifiedInsideBranch: false, verifiedFor: "s"}),
        {companyId: "", verifiedInsideBranch: false, verifiedFor: "s"});
  });

  test("production needs the written go and --expect; writes need a backup", () => {
    assert.throws(() => parseArgs([]), /--project/);
    assert.throws(() => parseArgs(["--project", "other"]), /unknown project/);
    assert.equal(parseArgs(["--project", "practice-firebase-72df1"]).apply, false);
    assert.throws(() => parseArgs(["--project", "practice-firebase-72df1", "--apply", "--backup", "/tmp/x"]),
        /allow-prod-project/);
    assert.throws(() => parseArgs(["--project", "practice-firebase-72df1", "--apply", "--backup", "/tmp/x",
      "--allow-prod-project=practice-firebase-72df1"]), /--expect/);
    assert.throws(() => parseArgs(["--project", "tashil-dev", "--apply"]), /--backup/);
    assert.equal(parseArgs(["--project", "tashil-dev", "--apply", "--backup", "/tmp/x"]).apply, true);
  });
});
