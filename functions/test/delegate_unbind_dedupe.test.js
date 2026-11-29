// TAS-507: one pending unbind request per (uid, device) from delegateLoginV2.
const test = require("node:test");
const assert = require("node:assert/strict");
const {loginUnbindRequestId, resolveUnbindRequests} = require("../lib/delegate_login_logic");

test("loginUnbindRequestId is stable per (uid, device) and safe as a doc id", () => {
  const a = loginUnbindRequestId("uid-1", "aid_abc/def");
  assert.equal(a, loginUnbindRequestId("uid-1", "aid_abc/def"));
  assert.notEqual(a, loginUnbindRequestId("uid-1", "aid_other"));
  assert.notEqual(a, loginUnbindRequestId("uid-2", "aid_abc/def"));
  assert.match(a, /^login_[0-9a-f]{40}$/);
});

const req = (id, status, createdAtMs = 1) => ({id, status, createdAtMs});

test("no requests at all: create the fixed-id doc", () => {
  const r = resolveUnbindRequests({queried: [], fixed: null});
  assert.equal(r.approved, null);
  assert.equal(r.pending, null);
  assert.equal(r.write, "create_fixed");
});

test("an old random-id pending request is found and updated, no new doc", () => {
  const r = resolveUnbindRequests({queried: [req("legacy-random", "pending", 5)], fixed: null});
  assert.equal(r.pending.id, "legacy-random");
  assert.equal(r.write, "update");
});

test("the fixed doc is pending (the query failed or missed it): update it", () => {
  const r = resolveUnbindRequests({queried: [], fixed: req("login_x", "pending", 7)});
  assert.equal(r.pending.id, "login_x");
  assert.equal(r.write, "update");
});

test("the fixed doc is approved: it is used even when the query returned nothing", () => {
  const r = resolveUnbindRequests({queried: [], fixed: req("login_x", "approved")});
  assert.equal(r.approved.id, "login_x");
});

test("an approved request from the query wins over the fixed doc", () => {
  const r = resolveUnbindRequests({queried: [req("admin-reset", "approved")], fixed: req("login_x", "pending")});
  assert.equal(r.approved.id, "admin-reset");
});

test("a closed fixed doc keeps its history: the next request gets a new random doc", () => {
  for (const status of ["completed", "rejected"]) {
    const r = resolveUnbindRequests({queried: [], fixed: req("login_x", status)});
    assert.equal(r.pending, null);
    assert.equal(r.write, "create_random");
  }
});

test("closed requests the query might still return are ignored", () => {
  const r = resolveUnbindRequests({queried: [req("old", "completed"), req("old2", "rejected")], fixed: null});
  assert.equal(r.approved, null);
  assert.equal(r.pending, null);
  assert.equal(r.write, "create_fixed");
});
