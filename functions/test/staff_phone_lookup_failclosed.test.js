// TAS-507: staffPhoneLookup fails closed when a users query fails.
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {findStaffDocs} = require("../lib/staff_phone_lookup_logic");

function fetcher(rows, failOn = []) {
  const calls = [];
  const fn = async (field, variants) => {
    calls.push({field, variants});
    if (failOn.includes(field)) {
      const error = new Error("FAILED_PRECONDITION: missing index");
      error.code = 9;
      throw error;
    }
    return rows[field] || [];
  };
  fn.calls = calls;
  return fn;
}

test("findStaffDocs queries phoneNumber and phone and merges without duplicates", async () => {
  const fetch = fetcher({
    phoneNumber: [{id: "delegate-user"}, {id: "shared"}],
    phone: [{id: "shared"}, {id: "staff-under-phone"}],
  });
  const docs = await findStaffDocs(["01500000001"], fetch);
  assert.deepEqual(docs.map((d) => d.id), ["delegate-user", "shared", "staff-under-phone"]);
  assert.deepEqual(fetch.calls.map((c) => c.field).sort(), ["phone", "phoneNumber"]);
});

test("findStaffDocs with no variants runs no query", async () => {
  const fetch = fetcher({});
  assert.deepEqual(await findStaffDocs([], fetch), []);
  assert.equal(fetch.calls.length, 0);
});

for (const failOn of [["phoneNumber"], ["phone"], ["phoneNumber", "phone"]]) {
  test(`findStaffDocs rejects when ${failOn.join(" and ")} fails (no partial result)`, async () => {
    const fetch = fetcher({phoneNumber: [{id: "a"}], phone: [{id: "b"}]}, failOn);
    await assert.rejects(findStaffDocs(["01500000001"], fetch), (error) => error.code === 9);
  });
}

test("staffPhoneLookup source: a failed query throws before writeFailure and maps to unavailable", () => {
  const src = fs.readFileSync(path.join(__dirname, "../src/staff_phone_lookup.ts"), "utf8");
  const queryUsers = src.slice(src.indexOf("async function queryUsers("), src.indexOf("async function enforceIpWindow"));
  assert.match(queryUsers, /describeQueryError\(error\)/);
  assert.match(queryUsers, /throw error;/);
  assert.doesNotMatch(queryUsers, /return \[\];/);
  const handler = src.slice(src.indexOf("async function handleStaffPhoneLookup("), src.indexOf("async function findStaff("));
  assert.ok(handler.indexOf("await findStaff(") < handler.indexOf("await writeFailure("));
  const callable = src.slice(src.indexOf("export const staffPhoneLookup"), src.indexOf("async function handleStaffPhoneLookup("));
  assert.match(callable, /"internal"[\s\S]*reason: "unavailable"/);
});
