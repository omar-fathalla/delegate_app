// TAS-535: read-only count of delegates sent back to pending by a document
// re-upload before TAS-373. Pure logic, the guard, and the scan on a fake store.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const s = require("../scripts/tas535-count-pending-after-reupload");

const T = (iso) => ({toMillis: () => new Date(iso).getTime()});

test("classifier: pending + earlier activation + a later document", () => {
  const base = {status: "pending", approvedRequestId: "r1", reviewedAt: T("2026-10-01T00:00:00Z")};
  assert.equal(s.classifyPendingAfterReupload({...base,
    documents: [{documentKey: "criminalRecord", uploadedAt: T("2026-10-05T00:00:00Z")}]}).match, true);
  // document before the activation: not a re-upload
  assert.equal(s.classifyPendingAfterReupload({...base,
    documents: [{documentKey: "idCard", uploadedAt: T("2026-09-05T00:00:00Z")}]}).match, false);
  // never activated: a new delegate waiting for review
  assert.equal(s.classifyPendingAfterReupload({status: "pending",
    documents: [{documentKey: "idCard", uploadedAt: T("2026-10-05T00:00:00Z")}]}).match, false);
  // active: not stuck
  assert.equal(s.classifyPendingAfterReupload({...base, status: "active",
    documents: [{documentKey: "idCard", uploadedAt: T("2026-10-05T00:00:00Z")}]}).match, false);
  // approvedRequestId only, no activation time: any upload counts
  const r = s.classifyPendingAfterReupload({status: " Pending", approvedRequestId: "r1",
    documents: [{documentKey: "idCard", uploadedAt: "2026-10-05T00:00:00Z"}]});
  assert.deepEqual(r, {match: true, marked: false, docKeys: ["idCard"]});
  // the TAS-373 marker
  assert.equal(s.classifyPendingAfterReupload({...base, statusReason: "supervisor_id_reupload",
    documents: [{documentKey: "idCard", uploadedAt: {_seconds: 1791000000}}]}).marked, true);
});

test("read-only: --apply is refused; production needs the allow flag", () => {
  assert.throws(() => s.parseArgs(["--project", "tashil-dev", "--apply"]), /read-only/);
  assert.throws(() => s.parseArgs(["--project", "practice-firebase-72df1"]), /Refusing project/);
  assert.equal(s.parseArgs(["--project", "practice-firebase-72df1",
    "--allow-prod-project=practice-firebase-72df1"]).isProd, true);
  assert.equal(s.parseArgs(["--project", "tashil-dev"]).isProd, false);
  assert.throws(() => s.parseArgs(["--project", "tashil-dev", "--out", "x"]), /Unknown option/);
});

test("scan counts matches, splits marked/unmarked, skips non-nested copies", async () => {
  const rows = {
    "organizations/o/companies/c/delegates/a": {status: "pending", approvedRequestId: "r",
      documents: [{documentKey: "idCard", uploadedAt: T("2026-10-05T00:00:00Z")}]},
    "organizations/o/companies/c/delegates/b": {status: "pending", approvedRequestId: "r",
      statusReason: "supervisor_id_reupload",
      documents: [{documentKey: "idCard", uploadedAt: T("2026-10-05T00:00:00Z")}]},
    "organizations/o/companies/c/delegates/n": {status: "pending"},
    "companies/c/delegates/a": {status: "pending", approvedRequestId: "r",
      documents: [{documentKey: "idCard", uploadedAt: T("2026-10-05T00:00:00Z")}]},
  };
  let writes = 0;
  const make = (o) => ({
    orderBy: () => make(o),
    limit: (n) => make({...o, limit: n}),
    startAfter: (d) => make({...o, after: d.ref.path}),
    get: async () => {
      let list = Object.keys(rows).sort();
      if (o.after) list = list.filter((p) => p > o.after);
      list = list.slice(0, o.limit);
      const docs = list.map((p) => ({ref: {path: p}, data: () => rows[p]}));
      return {docs, size: docs.length};
    },
  });
  const db = {
    collectionGroup: () => make({}),
    batch: () => {
      writes++;
    },
  };
  const r = await s.countPendingAfterReupload(db, {pageSize: 2});
  assert.equal(r.scanned, 3);
  assert.equal(r.pending, 3);
  assert.equal(r.match, 2);
  assert.equal(r.marked, 1);
  assert.deepEqual(r.unmarked, ["organizations/o/companies/c/delegates/a"]);
  assert.deepEqual(r.byDocKey, {idCard: 2});
  assert.equal(writes, 0);
});
