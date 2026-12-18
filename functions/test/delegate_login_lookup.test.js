// TAS-486: a failed delegate lookup stops the login (fail closed) instead of
// deciding on a partial list.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const path = require("path");
const {
  DelegateLookupFailedError,
  delegateLookupPlan,
  runDelegateLookups,
} = require("../lib/delegate_login_logic");

const PHONE = "01055554444";
const NID = "29005554443322";
const plan = delegateLookupPlan([PHONE, "1055554444", PHONE, ""], NID);

function fetcher({failField, failOnPage = 1, pages = {}} = {}) {
  const calls = [];
  const fetchPage = async (field, value, after) => {
    const page = after === undefined ? 1 : after.page + 1;
    calls.push({field, value, page});
    if (field === failField && page === failOnPage) {
      const err = new Error(`no index for ${PHONE} / ${NID}`);
      err.code = 9;
      throw err;
    }
    const size = (pages[field] && pages[field][page - 1]) || 0;
    return Array.from({length: size}, (_, i) => ({field, page, i}));
  };
  return {calls, fetchPage};
}

test("plan covers both phone fields per variant and all six national ID fields", () => {
  assert.deepEqual(plan.map((p) => p.field), [
    "phoneNumber", "phoneNumber", "phone", "phone",
    "nationalityID", "nationalId", "nationalID", "nationalityId", "national_id", "idNumber",
  ]);
  assert.ok(plan.slice(4).every((p) => p.value === NID));
});

test("all lookups succeed: results from every field, pages followed", async () => {
  const {calls, fetchPage} = fetcher({pages: {phoneNumber: [2, 1], national_id: [1]}});
  const out = await runDelegateLookups(plan, fetchPage, 2, () => {});
  assert.equal(out.length, 2 + 1 + 2 + 1 + 1);
  assert.equal(calls.filter((c) => c.field === "phoneNumber" && c.page === 2).length, 2);
});

for (const [name, opts] of [
  ["one national ID query fails", {failField: "national_id"}],
  ["a phone query fails", {failField: "phone"}],
  ["the second page of a national ID query fails", {failField: "nationalityID", failOnPage: 2, pages: {nationalityID: [2]}}],
]) {
  test(`${name}: throws, returns nothing partial, logs code only`, async () => {
    const logs = [];
    const {calls, fetchPage} = fetcher({...opts, pages: {phoneNumber: [1], ...(opts.pages || {})}});
    await assert.rejects(
      runDelegateLookups(plan, fetchPage, 2, (...args) => logs.push(args)),
      (err) => {
        assert.ok(err instanceof DelegateLookupFailedError);
        assert.equal(err.field, opts.failField);
        assert.deepEqual(err.detail, {code: "failed-precondition", reason: "missing index or failed precondition"});
        assert.doesNotMatch(err.message, new RegExp(`${PHONE}|${NID}`));
        return true;
      },
    );
    assert.equal(logs.length, 1);
    assert.equal(logs[0][0], "delegateLoginV2 query failed");
    const logged = JSON.stringify(logs[0]);
    assert.doesNotMatch(logged, new RegExp(`${PHONE}|${NID}|1055554444`));
    // Stops at the failing query; later fields are not asked.
    assert.equal(calls[calls.length - 1].field, opts.failField);
  });
}

test("delegateLoginV2 looks up candidates before any writeFailure and has no swallowing catch", () => {
  const src = fs.readFileSync(path.join(__dirname, "../src/delegate_login.ts"), "utf8");
  const find = src.indexOf("await matchDelegatePerson(");
  const firstFailure = src.indexOf("await writeFailure(phoneKey)");
  assert.ok(find > 0 && firstFailure > find);
  // TAS-807: the lookup moved to the shared person match.
  const match = fs.readFileSync(path.join(__dirname, "../src/delegate_person_match.ts"), "utf8");
  assert.match(match, /runDelegateLookups</);
  assert.doesNotMatch(match, /async function paginatedDelegatesEqual/);
  assert.doesNotMatch(src, /async function paginatedDelegatesEqual/);
  assert.match(src, /reason: "unavailable"/);
});
