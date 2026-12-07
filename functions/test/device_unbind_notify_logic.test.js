// TAS-367: one supervisor notification per new device-change request.
const test = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/device_unbind_notify_logic");
const D = require("../lib/delegate_login_logic");

test("pending request -> supervisor broadcast with a fixed id", () => {
  const n = L.unbindRequestNotification("r1", {status: "pending", companyUID: "c1", organizationUID: "o1",
    delegateName: "Fake Delegate", delegateUid: "d1", requestedDeviceModel: "SM-M315F"});
  assert.equal(n.id, "unbind_request_r1");
  assert.equal(n.doc.delegateUid, "supervisor_c1");
  assert.equal(n.doc.type, "device_unbind_request");
  assert.match(n.doc.body, /Fake Delegate/);
  assert.match(n.doc.body, /SM-M315F/);
});

test("no company or not pending -> nothing", () => {
  assert.equal(L.unbindRequestNotification("r2", {status: "pending"}), null);
  assert.equal(L.unbindRequestNotification("r3", {status: "approved", companyUID: "c1"}), null);
});

test("mismatch details: supervisor and request age only when known", () => {
  const full = D.deviceMismatchDetails({supervisorName: "Sup", supervisorPhone: "0100"}, 123);
  assert.deepEqual(full, {reason: "device_mismatch", requestStatus: "pending",
    supervisorName: "Sup", supervisorPhone: "0100", requestCreatedAtMs: 123});
  assert.deepEqual(D.deviceMismatchDetails({}, null), {reason: "device_mismatch", requestStatus: "pending"});
});

// TAS-738: a delegate in several chains / companies: every one sees the request.
test("unbindScopeKeys: one key per chain and company, sorted, no repeats", () => {
  assert.deepEqual(
    L.unbindScopeKeys(["o2", "o1", "o2", "", null, "o3"], ["c1", "", "c2", "c1", 7]),
    ["co:c1", "co:c2", "org:o1", "org:o2", "org:o3"]);
  assert.deepEqual(L.unbindScopeKeys([], []), []);
});

test("readScopeKeys keeps strings only", () => {
  assert.deepEqual(L.readScopeKeys({scopeKeys: ["org:o1", "", 3, "co:c1"]}), ["org:o1", "co:c1"]);
  assert.deepEqual(L.readScopeKeys({scopeKeys: "org:o1"}), []);
  assert.deepEqual(L.readScopeKeys(null), []);
});

test("pending request -> one notification per company, own company keeps the old id", () => {
  const ns = L.unbindRequestNotifications("r1", {status: "pending", companyUID: "c1", organizationUID: "o1",
    delegateName: "Fake Delegate", delegateUid: "d1"}, ["co:c2", "co:c1", "org:o1", "org:o2"]);
  assert.deepEqual(ns.map((n) => n.id), ["unbind_request_r1", "unbind_request_r1_c2"]);
  assert.deepEqual(ns.map((n) => n.doc.delegateUid), ["supervisor_c1", "supervisor_c2"]);
  assert.equal(ns[1].doc.companyUID, "c2");
});

test("request without its own company still tells the other companies", () => {
  const ns = L.unbindRequestNotifications("r2", {status: "pending", organizationUID: "o1"}, ["co:c9", "org:o1"]);
  assert.deepEqual(ns.map((n) => n.id), ["unbind_request_r2_c9"]);
  assert.deepEqual(L.unbindRequestNotifications("r3", {status: "approved", companyUID: "c1"}, ["co:c2"]), []);
});
