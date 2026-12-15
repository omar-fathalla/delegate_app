/**
 * TAS-1020: pure checks of deleteDelegateFromAllChains (input, who may call,
 * notification text, which requests go) and of the reconcile's re-read before
 * writing (keepLiveWrites).
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/delete_delegate_all_chains_logic");
const A = require("../lib/company_chain_autolink_logic");

test("input: ids without '/', reason required and trimmed", () => {
  const ok = L.parseDeleteAllChainsInput({
    organizationUID: " o1 ", companyUID: "c1", delegateId: "d1", reason: "  سبب  ",
  });
  assert.deepEqual(ok, {ok: true, value: {organizationUID: "o1", companyUID: "c1", delegateId: "d1", reason: "سبب"}});
  assert.equal(L.parseDeleteAllChainsInput({organizationUID: "o1", companyUID: "c1", delegateId: "d1"}).reason,
    "reason_required");
  assert.equal(L.parseDeleteAllChainsInput({organizationUID: "o1", companyUID: "c/1", delegateId: "d1", reason: "x"})
    .reason, "invalid_ids");
  assert.equal(L.parseDeleteAllChainsInput(null).reason, "invalid_ids");
  assert.equal(L.parseDeleteAllChainsInput({organizationUID: "o", companyUID: "c", delegateId: "d",
    reason: "x".repeat(900)}).value.reason.length, 500);
});

test("caller: super admin, technical support, or the admin of this chain only", () => {
  assert.equal(L.deleteAllChainsCaller({role: "super-admin"}, "o1").kind, "super_admin");
  assert.equal(L.deleteAllChainsCaller({role: "technical_support"}, "o1").kind, "tech_support");
  assert.deepEqual(L.deleteAllChainsCaller({role: "organization-admin", orgId: "o1"}, "o1"),
    {kind: "org_admin", org: "o1"});
  assert.equal(L.deleteAllChainsCaller({role: "organization-admin", orgId: "o2"}, "o1"), null);
  assert.equal(L.deleteAllChainsCaller({role: "organization-admin"}, "o1"), null);
  for (const role of ["supervisor", "company-admin", "hr", "delegate", "admin", ""]) {
    assert.equal(L.deleteAllChainsCaller({role, orgId: "o1", companyId: "c1"}, "o1"), null, role);
  }
});

test("notification text and organization name match the web's old batch", () => {
  assert.equal(L.deletedDelegateMessage("أحمد", "DEL-12", "ترك الشغل"),
    "تم حذف المندوب أحمد (DEL-12) بواسطة إدارة المنظمة. سبب الحذف: ترك الشغل");
  assert.equal(L.notificationOrgName(" Chain A ", "x"), "chain a");
  assert.equal(L.notificationOrgName("", " Admin "), "Admin");
  assert.equal(L.notificationOrgName(undefined, undefined), "إدارة المنظمة");
});

test("requests: every request but an approved delete request goes", () => {
  assert.equal(L.requestToDelete({actionType: "delete", status: "approved"}), false);
  assert.equal(L.requestToDelete({actionType: "delete", status: "pending"}), true);
  assert.equal(L.requestToDelete({actionType: "update", status: "approved"}), true);
  assert.equal(L.requestToDelete({}), true);
  assert.equal(L.requestDeleteBudget(3), 495);
  assert.equal(L.requestDeleteBudget(600), 0);
});

test("reconcile re-read: no write at all for a delegate deleted from every chain", () => {
  const p = (u, o) => `organizations/${o}/companies/co/delegates/${u}`;
  const creates = [{uid: "gone"}, {uid: "kept"}];
  const merges = [
    {uid: "gone", kind: "copy", ref: {path: p("gone", "A")}},
    {uid: "gone", kind: "user", ref: {path: "users/gone"}},
    {uid: "kept", kind: "copy", ref: {path: p("kept", "A")}},
    // one copy of "kept" deleted meanwhile: no merge there (it would come back as a stub)
    {uid: "kept", kind: "copy", ref: {path: p("kept", "B")}},
    {uid: "kept", kind: "user", ref: {path: "users/kept"}},
  ];
  const out = A.keepLiveWrites({
    creates, merges, livePaths: new Set([p("kept", "A")]), chainIds: ["A", "B", "C"], copyPath: p,
  });
  assert.deepEqual(out.creates.map((c) => c.uid), ["kept"]);
  assert.deepEqual(out.merges.map((m) => m.ref.path), [p("kept", "A"), "users/kept"]);
  assert.deepEqual(out.goneUids, ["gone"]);
});

test("reconcile re-read: nothing deleted, every write kept", () => {
  const p = (u, o) => `organizations/${o}/companies/co/delegates/${u}`;
  const creates = [{uid: "u"}];
  const merges = [{uid: "u", kind: "copy", ref: {path: p("u", "A")}}];
  const out = A.keepLiveWrites({creates, merges, livePaths: new Set([p("u", "A")]), chainIds: ["A", "B"], copyPath: p});
  assert.equal(out.creates.length, 1);
  assert.equal(out.merges.length, 1);
  assert.deepEqual(out.goneUids, []);
});
