// TAS-570: the read-only count of attendance logs with companyUID but no
// companyId. Pure logic + the production guard; no Firestore.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {
  classifyAttendanceCompany, monthOf, parseArgs, countLegacy,
} = require("../scripts/tas570-count-legacy-attendance");

test("classifies the company fields", () => {
  assert.equal(classifyAttendanceCompany({companyUID: "co"}), "legacy");
  assert.equal(classifyAttendanceCompany({companyUID: "co", companyId: " "}), "legacy");
  assert.equal(classifyAttendanceCompany({companyUID: "co", companyId: "co"}), "both");
  assert.equal(classifyAttendanceCompany({companyId: "co"}), "companyIdOnly");
  assert.equal(classifyAttendanceCompany({}), "none");
});

test("month of a timestamp", () => {
  assert.equal(monthOf({toDate: () => new Date("2026-11-03T10:00:00Z")}), "2026-11");
  assert.equal(monthOf(undefined), "(no timestamp)");
});

test("production needs the explicit allow flag; unknown projects are refused", () => {
  assert.throws(() => parseArgs(["--project", "practice-firebase-72df1"]), /allow-prod-project/);
  assert.equal(
      parseArgs(["--project", "practice-firebase-72df1",
        "--allow-prod-project=practice-firebase-72df1"]).project,
      "practice-firebase-72df1");
  assert.equal(parseArgs(["--project", "tashil-dev"]).project, "tashil-dev");
  assert.throws(() => parseArgs([]), /--project is required/);
  assert.throws(() => parseArgs(["--project", "other"]), /unknown project/);
  assert.throws(() => parseArgs(["--project", "tashil-dev", "--collection", "users"]), /Refusing collection/);
});

test("countLegacy pages and counts per chain and month, read-only", async () => {
  const ts = (iso) => ({toDate: () => new Date(iso)});
  const rows = [
    {companyUID: "co1", organizationId: "o1", timestamp: ts("2026-10-02T09:00:00Z")},
    {companyUID: "co1", organizationId: "o1", timestamp: ts("2026-10-05T09:00:00Z")},
    {companyUID: "co2", organizationUID: "o2", timestamp: ts("2026-11-01T09:00:00Z")},
    {companyUID: "co1", companyId: "co1", organizationId: "o1"},
    {companyId: "co1", organizationId: "o1"},
  ];
  const docs = rows.map((d, i) => ({id: `d${i}`, data: () => d}));
  const writes = [];
  const fakeQuery = (start) => ({
    select: () => fakeQuery(start),
    orderBy: () => fakeQuery(start),
    limit: (n) => ({
      startAfter: (doc) => fakeQuery(docs.indexOf(doc) + 1).limit(n),
      get: async () => {
        const page = docs.slice(start, start + n);
        return {empty: page.length === 0, size: page.length, docs: page};
      },
    }),
  });
  const db = {collection: () => fakeQuery(0), batch: () => writes.push("batch")};
  const out = await countLegacy(db, {collection: "attendance_logs", pageSize: 2});
  assert.deepEqual(out.totals, {scanned: 5, legacy: 3, both: 1, companyIdOnly: 1, none: 0});
  assert.deepEqual(out.legacyByChain, {o1: {"2026-10": 2}, o2: {"2026-11": 1}});
  assert.deepEqual(writes, []);
});
