/**
 * TAS-476: the TAS-22 staff guard runs before the device binding. A staff
 * account (password, no delegate claim) whose uid was planted as a delegate
 * doc id is refused with account_inactive and leaves no trace: no
 * deviceBindings doc, no boundDeviceId on the delegate doc, no new unbind
 * request, an approved request left approved, no supervisor details, and the
 * attempt counts as a failure. A real delegate still binds. Runs the real
 * delegateLoginV2 handler in-process against the Auth and Firestore
 * emulators (same setup as delegate-login.e2e.test.js). Fake data only.
 */
const {test, before, after} = require("node:test");
const assert = require("node:assert/strict");
const {deleteApp, getApps} = require("../../functions/node_modules/firebase-admin/lib/app");
const {getAuth} = require("../../functions/node_modules/firebase-admin/lib/auth");
const {getFirestore, Timestamp} = require("../../functions/node_modules/firebase-admin/lib/firestore");

let fnExports; let logic;
before(async () => {
  fnExports = require("../../functions/lib/index.js");
  logic = require("../../functions/lib/delegate_login_logic.js");
  const fs = getFirestore();
  await fs.doc("organizations/o476").set({name: "O476"});
  await fs.doc("organizations/o476/companies/c476").set({name: "C476"});
});
after(async () => {
  await Promise.all(getApps().map((a) => deleteApp(a)));
});

async function callLogin(payload) {
  try {
    const result = await fnExports.delegateLoginV2.run(payload, {rawRequest: {headers: {"x-forwarded-for": "127.0.0.4"}}});
    return {ok: true, result};
  } catch (e) {
    return {ok: false, code: e.code, details: e.details || {}};
  }
}

/** A delegate doc; with staff: true, a password Auth user with the same uid. */
async function seed(id, phone, nid, {staff = false, boundDeviceId} = {}) {
  const fs = getFirestore();
  const data = {
    phoneNumber: phone, nationalityID: nid, organizationUID: "o476", companyUID: "c476",
    status: "active", fullName: "Fake " + id, supervisorName: "Fake Supervisor 476",
  };
  if (boundDeviceId) data.boundDeviceId = boundDeviceId;
  await fs.doc(`organizations/o476/companies/c476/delegates/${id}`).set(data);
  if (staff) {
    await getAuth().createUser({uid: id, email: `${id}@fake.tashil.test`, password: "fake-pass-476"});
  }
}

async function failCount(phone, nid) {
  const v = logic.validateLoginInput(phone, nid);
  const snap = await getFirestore().collection("delegate_login_rate_limits").doc(logic.rateLimitDocId(v.phone)).get();
  return snap.exists ? (snap.get("failCount") || 0) : 0;
}

async function requestsFor(id) {
  const snap = await getFirestore().collection("device_unbind_requests").where("delegateUid", "==", id).get();
  return snap.docs.map((d) => ({id: d.id, ...d.data()}));
}

function assertRefused(r) {
  assert.equal(r.ok, false);
  assert.equal(r.code, "permission-denied");
  assert.equal(r.details.reason, "account_inactive");
  assert.equal(r.details.inactiveReason, undefined);
  assert.equal(r.details.supervisorPhone, undefined);
  assert.equal(r.details.supervisorName, undefined);
}

test("staff uid, first device: refused, no binding written, counted as a failure", async () => {
  const [id, phone, nid] = ["staff-476-new", "01047600001", "29004760000001"];
  await seed(id, phone, nid, {staff: true});
  const before = await failCount(phone, nid);
  assertRefused(await callLogin({phone, nationalId: nid, deviceId: "e2e-476-dev-A", deviceModel: "E2E"}));
  const fs = getFirestore();
  assert.equal((await fs.doc(`deviceBindings/${id}`).get()).exists, false);
  const doc = await fs.doc(`organizations/o476/companies/c476/delegates/${id}`).get();
  assert.equal(doc.get("boundDeviceId"), undefined);
  assert.equal(await failCount(phone, nid), before + 1);
  assert.deepEqual(await requestsFor(id), []);
});

test("staff uid bound to another device: refused, no unbind request, no details, failCount goes up", async () => {
  const [id, phone, nid] = ["staff-476-mismatch", "01047600002", "29004760000002"];
  await seed(id, phone, nid, {staff: true});
  await getFirestore().doc(`deviceBindings/${id}`).set({deviceId: "e2e-476-old-dev", delegateId: id});
  const before = await failCount(phone, nid);
  assertRefused(await callLogin({phone, nationalId: nid, deviceId: "e2e-476-dev-B", deviceModel: "E2E"}));
  assert.deepEqual(await requestsFor(id), []);
  const binding = await getFirestore().doc(`deviceBindings/${id}`).get();
  assert.equal(binding.get("deviceId"), "e2e-476-old-dev");
  // Before TAS-476 the mismatch path cleared the counter instead.
  assert.equal(await failCount(phone, nid), before + 1);
});

test("staff uid with an HR-approved unbind request: the request stays approved", async () => {
  const [id, phone, nid] = ["staff-476-approved", "01047600003", "29004760000003"];
  await seed(id, phone, nid, {staff: true, boundDeviceId: "e2e-476-legacy-dev"});
  const fs = getFirestore();
  await fs.doc("device_unbind_requests/req-476-approved").set({
    id: "req-476-approved", delegateUid: id, companyUID: "c476", organizationUID: "o476",
    status: "approved", createdAt: Timestamp.now(),
  });
  assertRefused(await callLogin({phone, nationalId: nid, deviceId: "e2e-476-dev-C", deviceModel: "E2E"}));
  const req = await fs.doc("device_unbind_requests/req-476-approved").get();
  assert.equal(req.get("status"), "approved");
  assert.equal(req.get("consumedAt"), undefined);
  assert.equal((await fs.doc(`deviceBindings/${id}`).get()).exists, false);
  assert.equal((await requestsFor(id)).length, 1);
});

test("real delegate (no staff account): still binds and gets a token", async () => {
  const [id, phone, nid] = ["del-476-real", "01047600004", "29004760000004"];
  await seed(id, phone, nid);
  const r = await callLogin({phone, nationalId: nid, deviceId: "e2e-476-dev-D", deviceModel: "E2E"});
  assert.equal(r.ok, true, JSON.stringify(r).slice(0, 200));
  assert.equal(typeof r.result.token, "string");
  const binding = await getFirestore().doc(`deviceBindings/${id}`).get();
  assert.equal(binding.get("deviceId"), "e2e-476-dev-D");
  assert.equal(await failCount(phone, nid), 0);
});
