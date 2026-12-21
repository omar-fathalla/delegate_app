/**
 * End-to-end delegate login on the emulators (auth + firestore), project
 * demo-tashil-e2e. The real delegateLoginV2 handler from functions/lib runs
 * in-process via its v1 callable .run() (the functions emulator's admin proxy
 * drops admin.firestore.FieldValue, an emulator-only artifact), against the
 * Auth and Firestore emulators. Proves P0 does not change delegate login:
 *   delegateLoginV2 (phone + national ID) -> signInWithCustomToken ->
 *   the real 1.14.3 collectionGroup('delegates').where(phoneNumber, whereIn, variants) query
 *   -> direct get of own doc. Fake data only.
 */
const {test, before, after} = require("node:test");
const assert = require("node:assert/strict");
// Same firebase-admin instance the function uses.
// The client SDK below takes the plain names, so the admin calls keep a prefix.
const {deleteApp: adminDeleteApp, getApps: adminApps} = require("../../functions/node_modules/firebase-admin/lib/app");
const {getAuth: adminAuth} = require("../../functions/node_modules/firebase-admin/lib/auth");
const {FieldValue, getFirestore: adminDb, Query: AdminQuery} = require("../../functions/node_modules/firebase-admin/lib/firestore");
const {initializeApp, deleteApp} = require("firebase/app");
const {getAuth, connectAuthEmulator, signInWithCustomToken, signInAnonymously, signOut} = require("firebase/auth");
const {getFirestore, connectFirestoreEmulator, collectionGroup, query, where, getDocs, doc, getDoc, updateDoc} = require("firebase/firestore");

const PROJECT = process.env.GCLOUD_PROJECT || "demo-tashil-e2e";
const PHONE = "01011112222";
const NID = "29001011234567";

// Verbatim port of 1.14.3 (abb1cb1) egyptianPhoneVariants.
function egyptianPhoneVariants(p) {
  const v = new Set([p]);
  if (p.startsWith("0") && p.length === 11) {
    const w = p.substring(1);
    v.add(w); v.add("20" + w); v.add("+20" + w); v.add("0020" + w); v.add("+2" + p); v.add("002" + p);
  }
  return [...v];
}

let app; let auth; let db; let fnExports;
before(async () => {
  // functions/lib/index.js calls initializeApp() with the emulator env.
  fnExports = require("../../functions/lib/index.js");
  const fs = adminDb();
  await fs.doc("organizations/o1").set({name: "O1"});
  await fs.doc("organizations/o1/companies/c1").set({name: "C1"});
  await fs.doc("organizations/o1/companies/c1/delegates/e2e-del").set({
    phoneNumber: PHONE, nationalityID: NID, organizationUID: "o1", companyUID: "c1",
    status: "active", fullName: "E2E Fake Delegate",
  });
  await fs.doc("organizations/o1/companies/c1/delegates/e2e-other").set({
    phoneNumber: "01099990000", nationalityID: "29001019999999", organizationUID: "o1", companyUID: "c1", status: "active",
  });
  app = initializeApp({projectId: PROJECT, apiKey: "fake-api-key"}, "e2e");
  auth = getAuth(app);
  connectAuthEmulator(auth, "http://" + process.env.FIREBASE_AUTH_EMULATOR_HOST.replace(/^localhost:/, "127.0.0.1:"), {disableWarnings: true});
  db = getFirestore(app);
  const [h0, p] = process.env.FIRESTORE_EMULATOR_HOST.split(":");
  const h = h0 === "localhost" ? "127.0.0.1" : h0;
  connectFirestoreEmulator(db, h, Number(p));
});
after(async () => {
  await signOut(auth).catch(() => {});
  await deleteApp(app);
  await Promise.all(adminApps().map((a) => adminDeleteApp(a)));
});

async function callLogin(payload, ip = "127.0.0.1") {
  try {
    const result = await fnExports.delegateLoginV2.run(payload, {rawRequest: {headers: {"x-forwarded-for": ip}}});
    return {status: 200, body: {result}};
  } catch (e) {
    return {status: 400, body: {error: {
      status: e.code,
      reason: e.details && e.details.reason,
      inactiveReason: e.details && e.details.inactiveReason,
      details: e.details,
    }}};
  }
}

test("anonymous client cannot read delegates (1.14.1 path is closed)", async () => {
  await signInAnonymously(auth);
  await assert.rejects(getDocs(query(collectionGroup(db, "delegates"), where("phoneNumber", "in", egyptianPhoneVariants(PHONE)))));
  await signOut(auth);
});

test("delegateLoginV2 -> custom token -> 1.14.3 self-read query and own doc get", async () => {
  const r = await callLogin({phone: PHONE, nationalId: NID, deviceId: "e2e-device-0001", deviceModel: "E2E"});
  assert.equal(r.status, 200, JSON.stringify(r.body).slice(0, 200));
  assert.ok(r.body.result && typeof r.body.result.token === "string");
  assert.deepEqual(r.body.result.delegateIds, ["e2e-del"]);
  const cred = await signInWithCustomToken(auth, r.body.result.token);
  const tok = await cred.user.getIdTokenResult();
  assert.equal(tok.claims.role, "delegate");
  // TAS-1030: the custom token carries no developer claims; the ID token
  // reads the stored ones (so a later setCustomUserClaims reaches it).
  const payload = JSON.parse(Buffer.from(r.body.result.token.split(".")[1], "base64url").toString("utf8"));
  assert.equal(payload.claims, undefined, "no developer claims in the custom token");
  assert.deepEqual(tok.claims.delegateIds, ["e2e-del"]);
  assert.ok(Array.isArray(tok.claims.phones) && tok.claims.phones.length > 0);

  const snap = await getDocs(query(collectionGroup(db, "delegates"), where("phoneNumber", "in", egyptianPhoneVariants(PHONE))));
  assert.equal(snap.size, 1);
  assert.equal(snap.docs[0].id, "e2e-del");
  const own = await getDoc(doc(db, "organizations/o1/companies/c1/delegates/e2e-del"));
  assert.ok(own.exists());
  // Not someone else's, and not the login fields.
  await assert.rejects(getDocs(query(collectionGroup(db, "delegates"), where("phoneNumber", "in", ["01099990000"]))));
  await assert.rejects(updateDoc(doc(db, "organizations/o1/companies/c1/delegates/e2e-del"), {nationalityID: "1"}));
  await signOut(auth);
});

test("TAS-1036: a session token minted, then the uid revoked, still signs in and refreshes", async () => {
  const r = await callLogin({phone: PHONE, nationalId: NID, deviceId: "e2e-device-0001", deviceModel: "E2E"});
  assert.equal(r.status, 200, JSON.stringify(r.body).slice(0, 200));
  const first = await signInWithCustomToken(auth, r.body.result.token);
  const uid = first.user.uid;
  const oldIdToken = await first.user.getIdToken();
  // Same order as confirmDelegatePhoneChange: mint, revoke, then the app signs in.
  // Real old sessions are older than the revoke; tokensValidAfterTime has
  // second precision, so start the revoke in the next second.
  await new Promise((r) => setTimeout(r, 1050 - (Date.now() % 1000)));
  const sessionToken = await admin.auth().createCustomToken(uid);
  await admin.auth().revokeRefreshTokens(uid);
  // The old session is revoked (Grok note 3). The Auth emulator does not
  // refuse its refresh, so check the revoke the way the server sees it.
  await assert.rejects(admin.auth().verifyIdToken(oldIdToken, true), (e) => e.code === "auth/id-token-revoked");
  await new Promise((r) => setTimeout(r, 1050 - (Date.now() % 1000)));
  const cred = await signInWithCustomToken(auth, sessionToken);
  const tok = await cred.user.getIdTokenResult(true);
  assert.equal(tok.claims.role, "delegate");
  // The new session is not revoked.
  await admin.auth().verifyIdToken(tok.token, true);
  const snap = await getDocs(query(collectionGroup(db, "delegates"), where("phoneNumber", "in", egyptianPhoneVariants(PHONE))));
  assert.equal(snap.size, 1);
  await signOut(auth);
});

test("TAS-450: a pending delegate gets inactiveReason pending_review; wrong ID gets none", async () => {
  const fs = adminDb();
  const phone = "01044443333";
  const nid = "29004443332211";
  await fs.doc("organizations/o7/companies/c7").set({name: "C7"});
  await fs.doc("organizations/o7/companies/c7/delegates/e2e-pending-450").set({
    phoneNumber: phone,
    nationalityID: nid,
    organizationUID: "o7",
    companyUID: "c7",
    status: "pending",
    fullName: "Pending 450",
  });
  const pending = await callLogin({phone, nationalId: nid, deviceId: "e2e-device-450", deviceModel: "E2E"});
  assert.equal(pending.body.error && pending.body.error.reason, "account_inactive");
  assert.equal(pending.body.error.inactiveReason, "pending_review");

  const wrong = await callLogin({phone, nationalId: "29009999999999", deviceId: "e2e-device-450", deviceModel: "E2E"});
  assert.equal(wrong.body.error && wrong.body.error.reason, "bad_credentials");
  assert.equal(wrong.body.error.inactiveReason, undefined);
  // TAS-682: the phone is registered, so the national ID is the wrong field.
  assert.equal(wrong.body.error.details.field, "national_id");
});

test("TAS-682: wrong phone / wrong national ID say which field, with no profile data, and the national-ID lock", async () => {
  const fs = adminDb();
  const ip = "10.68.2.1"; // own IP window, so the file stays under the 40-call limit
  const phone = "01068206820";
  const nid = "29006826820682";
  await fs.doc("organizations/o682/companies/c682").set({name: "C682"});
  await fs.doc("organizations/o682/companies/c682/delegates/e2e-682").set({
    phoneNumber: "+201068206820", // stored in another format: still the same phone
    nationalityID: nid,
    organizationUID: "o682",
    companyUID: "c682",
    status: "active",
    fullName: "Fake 682",
    supervisorName: "Fake Supervisor",
    supervisorPhone: "01000006820",
  });
  const call = (p, n) => callLogin({phone: p, nationalId: n, deviceId: "e2e-device-682", deviceModel: "E2E"}, ip);

  const wrongPhone = await call("01068200001", nid);
  assert.equal(wrongPhone.body.error.status, "unauthenticated");
  assert.deepEqual(wrongPhone.body.error.details, {reason: "bad_credentials", field: "phone"});

  const wrongNid = await call(phone, "29006820000000");
  assert.deepEqual(wrongNid.body.error.details, {reason: "bad_credentials", field: "national_id"});

  const unknown = await call("01068200002", "29006820000001");
  assert.deepEqual(unknown.body.error.details, {reason: "bad_credentials"});

  // Changing the phone on every try still counts on the national ID: after
  // 5 failures (1 above + 4 here) a failed try answers rate_limited.
  for (let i = 3; i <= 6; i++) await call(`0106820000${i}`, nid);
  const locked = await call("01068200009", nid);
  assert.equal(locked.body.error.status, "resource-exhausted");
  assert.equal(locked.body.error.reason, "rate_limited");
  assert.ok(locked.body.error.details.retryAfterSeconds > 0);
  assert.equal(locked.body.error.details.field, undefined);

  // The lock never blocks a login where both match, and that login clears it.
  const ok = await call(phone, nid);
  assert.equal(ok.status, 200, JSON.stringify(ok.body).slice(0, 200));
  const after = await call("01068200008", nid);
  assert.deepEqual(after.body.error.details, {reason: "bad_credentials", field: "phone"});
});

test("TAS-833: deleted / suspended answers on another phone count on the national-ID lock", async () => {
  const fs = adminDb();
  const ip = "10.83.3.1"; // own IP window
  const nidDel = "29008338330833";
  const nidSus = "29008338330834";
  await fs.doc("organizations/o833/companies/c833").set({name: "C833"});
  await fs.doc("organizations/o833/companies/c833/delegates/e2e-833-del").set({
    phoneNumber: "01083300001", nationalityID: nidDel, organizationUID: "o833", companyUID: "c833",
    status: "deleted", fullName: "Fake 833 deleted",
  });
  await fs.doc("organizations/o833/companies/c833/delegates/e2e-833-sus").set({
    phoneNumber: "01083300002", nationalityID: nidSus, organizationUID: "o833", companyUID: "c833",
    status: "suspended", statusReason: "admin_suspend", fullName: "Fake 833 suspended",
  });
  const call = (p, n) => callLogin({phone: p, nationalId: n, deviceId: "e2e-device-833", deviceModel: "E2E"}, ip);

  // The owner on the right phone keeps its answer (it counts on its phone
  // only, as before).
  for (let i = 0; i < 2; i++) {
    const own = await call("01083300001", nidDel);
    assert.equal(own.body.error.reason, "account_deleted");
  }
  // Another phone each time: 5 status answers, then rate_limited.
  for (let i = 1; i <= 5; i++) {
    const r = await call(`0108331000${i}`, nidDel);
    assert.equal(r.body.error.reason, "account_deleted", `try ${i}`);
  }
  const locked = await call("01083310009", nidDel);
  assert.equal(locked.body.error.status, "resource-exhausted");
  assert.equal(locked.body.error.reason, "rate_limited");
  // The owner still gets the real answer while the lock is on.
  assert.equal((await call("01083300001", nidDel)).body.error.reason, "account_deleted");

  for (let i = 1; i <= 5; i++) await call(`0108332000${i}`, nidSus);
  const lockedSus = await call("01083320009", nidSus);
  assert.equal(lockedSus.body.error.reason, "rate_limited");
});

test("TAS-457: a delegate on a new device gets the company supervisor's phone", async () => {
  const fs = adminDb();
  const phone = "01022221111";
  const nid = "29002221110099";
  await fs.doc("organizations/o8/companies/c8").set({name: "C8"});
  await fs.doc("organizations/o8/companies/c8/delegates/e2e-457").set({
    phoneNumber: phone,
    nationalityID: nid,
    organizationUID: "o8",
    companyUID: "c8",
    status: "active",
    fullName: "Delegate 457",
  });
  await fs.doc("users/e2e-457-hr").set({role: "company-hr", companyId: "c8", phone: "01099990000", fullName: "HR 457", createdAt: 200});
  await fs.doc("users/e2e-457-sup").set({role: "companySupervisor", companyUID: "c8", phoneNumber: "01088880000", fullName: "Sup 457", createdAt: 100});
  await fs.doc("users/e2e-457-chain").set({role: "organization_admin", companyUID: "c8", phoneNumber: "01077770000", createdAt: 1});
  await fs.doc("users/e2e-457-other").set({role: "supervisor", companyUID: "c9", phoneNumber: "01066660000", createdAt: 1});
  // Grok review: 60 delegates in users for the same company must not hide
  // the supervisor behind the lookup limit.
  const batch = fs.batch();
  for (let i = 0; i < 60; i++) {
    batch.set(fs.doc(`users/e2e-457-del-${String(i).padStart(2, "0")}`), {
      role: "delegate", companyUID: "c8", phoneNumber: `0105555${String(i).padStart(4, "0")}`, createdAt: 0,
    });
  }
  await batch.commit();

  const first = await callLogin({phone, nationalId: nid, deviceId: "e2e-457-device-A", deviceModel: "E2E"});
  assert.equal(first.status, 200, JSON.stringify(first.body));
  const second = await callLogin({phone, nationalId: nid, deviceId: "e2e-457-device-B", deviceModel: "E2E"});
  assert.equal(second.body.error && second.body.error.reason, "device_mismatch");
  assert.equal(second.body.error.details.supervisorPhone, "01088880000");
  assert.equal(second.body.error.details.supervisorName, "Sup 457");
});

test("wrong national ID is refused by delegateLoginV2", async () => {
  const r = await callLogin({phone: "01099990000", nationalId: "29001010000000", deviceId: "e2e-device-0002"});
  assert.notEqual(r.status, 200);
});

test("cross-company suspended profile blocks delegateLoginV2 for entire identity", async () => {
  const fs = adminDb();
  const crossPhone = "01077776666";
  const crossNid = "29007776655443";
  await fs.doc("organizations/o1/companies/c2").set({name: "C2"});
  await fs.doc("organizations/o1/companies/c2/delegates/e2e-cross-active").set({
    phoneNumber: crossPhone,
    nationalityID: crossNid,
    organizationUID: "o1",
    companyUID: "c2",
    status: "active",
    fullName: "Cross Active",
  });
  await fs.doc("organizations/o2/companies/c9").set({name: "C9"});
  await fs.doc("organizations/o2/companies/c9/delegates/e2e-cross-suspended").set({
    phoneNumber: crossPhone,
    nationalityID: crossNid,
    organizationUID: "o2",
    companyUID: "c9",
    status: "suspended",
    statusReason: "admin_suspend",
    fullName: "Cross Suspended",
  });

  const r = await callLogin({
    phone: crossPhone,
    nationalId: crossNid,
    deviceId: "e2e-device-cross-1",
    deviceModel: "E2E",
  });
  assert.notEqual(r.status, 200, JSON.stringify(r.body));
  assert.equal(r.body.error && r.body.error.reason, "account_inactive");
  // TAS-450: the reason travels next to account_inactive.
  assert.equal(r.body.error.inactiveReason, "admin_suspend");
});

test("suspended profile on another phone with same national id blocks login", async () => {
  const fs = adminDb();
  const loginPhone = "01055554444";
  const suspendedPhone = "01033332222";
  const sharedNid = "29005554443322";
  await fs.doc("organizations/o3/companies/c3").set({name: "C3"});
  await fs.doc("organizations/o3/companies/c3/delegates/e2e-diffphone-active").set({
    phoneNumber: loginPhone,
    nationalityID: sharedNid,
    organizationUID: "o3",
    companyUID: "c3",
    status: "active",
    fullName: "Company B Active",
  });
  await fs.doc("organizations/o4/companies/c4").set({name: "C4"});
  await fs.doc("organizations/o4/companies/c4/delegates/e2e-diffphone-suspended").set({
    phone: suspendedPhone,
    nationalityID: sharedNid,
    organizationUID: "o4",
    companyUID: "c4",
    status: "suspended",
    statusReason: "admin_suspend",
    fullName: "Company A Suspended",
  });

  const r = await callLogin({
    phone: loginPhone,
    nationalId: sharedNid,
    deviceId: "e2e-device-diffphone-1",
    deviceModel: "E2E",
  });
  assert.notEqual(r.status, 200, JSON.stringify(r.body));
  assert.equal(r.body.error && r.body.error.reason, "account_inactive");
});

test("subscription_expired on another phone with same national id blocks login", async () => {
  const fs = adminDb();
  const loginPhone = "01088887777";
  const expiredPhone = "01066665555";
  const sharedNid = "29008887776655";
  await fs.doc("organizations/o5/companies/c5").set({name: "C5"});
  await fs.doc("organizations/o5/companies/c5/delegates/e2e-expdiff-active").set({
    phoneNumber: loginPhone,
    nationalityID: sharedNid,
    organizationUID: "o5",
    companyUID: "c5",
    status: "active",
    fullName: "Company B Active",
  });
  await fs.doc("organizations/o6/companies/c6").set({name: "C6"});
  await fs.doc("organizations/o6/companies/c6/delegates/e2e-expdiff-expired").set({
    phoneNumber: expiredPhone,
    nationalityID: sharedNid,
    organizationUID: "o6",
    companyUID: "c6",
    status: "suspended",
    statusReason: "subscription_expired",
    holds: { subscription_expired: { at: "2026-01-01T00:00:00.000Z" } },
    fullName: "Company A Expired",
  });

  const r = await callLogin({
    phone: loginPhone,
    nationalId: sharedNid,
    deviceId: "e2e-device-expdiff-1",
    deviceModel: "E2E",
  });
  assert.notEqual(r.status, 200, JSON.stringify(r.body));
  assert.equal(r.body.error && r.body.error.reason, "account_inactive");
  // TAS-450 review: the expired profile is on another phone, so no reason.
  assert.equal(r.body.error.inactiveReason, "other");
});

// TAS-486: if one lookup query fails (missing index, Firestore unavailable),
// login stops with internal + reason "unavailable" instead of deciding on a
// partial list, and it does not count as a wrong attempt.
async function withFailingLookup(field, fn) {
  const Query = AdminQuery;
  const original = Query.prototype.get;
  Query.prototype.get = function patchedGet(...args) {
    const filters = (this._queryOptions && this._queryOptions.filters) || [];
    if (filters.some((f) => f.field && f.field.formattedName === field)) {
      const err = new Error("9 FAILED_PRECONDITION: The query requires an index.");
      err.code = 9;
      return Promise.reject(err);
    }
    return original.apply(this, args);
  };
  try {
    return await fn();
  } finally {
    Query.prototype.get = original;
  }
}

test("TAS-486: a failed national ID lookup refuses login (fail closed), no attempt counted", async () => {
  const fs = adminDb();
  const loginPhone = "01066665555";
  const suspendedPhone = "01022221111";
  const sharedNid = "29006665554433";
  await fs.doc("organizations/o5/companies/c5").set({name: "C5"});
  await fs.doc("organizations/o5/companies/c5/delegates/e2e-486-active").set({
    phoneNumber: loginPhone, nationalityID: sharedNid, organizationUID: "o5", companyUID: "c5",
    status: "active", fullName: "486 Active",
  });
  await fs.doc("organizations/o6/companies/c6").set({name: "C6"});
  // Only reachable through the national_id lookup (other phone, other field).
  await fs.doc("organizations/o6/companies/c6/delegates/e2e-486-suspended").set({
    phone: suspendedPhone, national_id: sharedNid, organizationUID: "o6", companyUID: "c6",
    status: "suspended", statusReason: "admin_suspend", fullName: "486 Suspended",
  });
  const rateDocs = async () => (await fs.collection("delegate_login_rate_limits").get())
    .docs.map((d) => JSON.stringify([d.id, d.data()])).sort();
  const before = await rateDocs();

  const failed = await withFailingLookup("national_id", () => callLogin({
    phone: loginPhone, nationalId: sharedNid, deviceId: "e2e-device-486", deviceModel: "E2E",
  }));
  assert.notEqual(failed.status, 200, JSON.stringify(failed.body));
  assert.equal(failed.body.error.status, "internal");
  assert.equal(failed.body.error.reason, "unavailable");
  assert.deepEqual(await rateDocs(), before);

  const phoneFailed = await withFailingLookup("phoneNumber", () => callLogin({
    phone: loginPhone, nationalId: sharedNid, deviceId: "e2e-device-486", deviceModel: "E2E",
  }));
  assert.equal(phoneFailed.body.error && phoneFailed.body.error.reason, "unavailable");
  assert.deepEqual(await rateDocs(), before);

  // With every lookup working, the suspended profile is found and blocks.
  const normal = await callLogin({
    phone: loginPhone, nationalId: sharedNid, deviceId: "e2e-device-486", deviceModel: "E2E",
  });
  assert.equal(normal.body.error && normal.body.error.reason, "account_inactive");
});

// TAS-507: one pending unbind request per (uid, device), written in the
// binding transaction; open requests are found past old closed ones.
const {loginUnbindRequestId, stableDelegateAuthUid} = require("../../functions/lib/delegate_login_logic");

async function seed507(id, phone, nid, org) {
  const fs = adminDb();
  await fs.doc(`organizations/${org}/companies/c1/delegates/${id}`).set({
    phoneNumber: phone, nationalityID: nid, organizationUID: org, companyUID: "c1",
    status: "active", fullName: `Delegate ${id}`,
  });
  const first = await callLogin({phone, nationalId: nid, deviceId: `${id}-A`, deviceModel: "E2E"});
  assert.equal(first.status, 200, JSON.stringify(first.body));
}

async function openRequests(delegateUid) {
  const snap = await adminDb().collection("device_unbind_requests")
    .where("delegateUid", "==", delegateUid).get();
  return snap.docs.filter((d) => ["pending", "approved"].includes(d.data().status));
}

test("TAS-507: an approved request behind 25 closed ones is found and consumed", async () => {
  const fs = adminDb();
  await seed507("e2e-507a", "01050700001", "29005070000011", "o507a");
  const batch = fs.batch();
  for (let i = 0; i < 25; i++) {
    batch.set(fs.collection("device_unbind_requests").doc(), {delegateUid: "e2e-507a", status: "completed", createdAt: i});
  }
  const approvedRef = fs.collection("device_unbind_requests").doc();
  // TAS-520: approved for the device that logs in.
  batch.set(approvedRef, {delegateUid: "e2e-507a", status: "approved", requestedDeviceId: "e2e-507a-B", createdAt: 99});
  await batch.commit();
  const r = await callLogin({phone: "01050700001", nationalId: "29005070000011", deviceId: "e2e-507a-B", deviceModel: "E2E"});
  assert.equal(r.status, 200, JSON.stringify(r.body));
  assert.equal((await approvedRef.get()).data().status, "completed");
});

test("TAS-507: two logins at once from a new phone make one pending request (fixed id)", async () => {
  await seed507("e2e-507b", "01050700002", "29005070000022", "o507b");
  const payload = {phone: "01050700002", nationalId: "29005070000022", deviceId: "e2e-507b-B", deviceModel: "E2E"};
  const [one, two] = await Promise.all([callLogin(payload), callLogin(payload)]);
  assert.equal(one.body.error && one.body.error.reason, "device_mismatch");
  assert.equal(two.body.error && two.body.error.reason, "device_mismatch");
  const open = await openRequests("e2e-507b");
  assert.equal(open.length, 1);
  assert.equal(open[0].id, loginUnbindRequestId(stableDelegateAuthUid("e2e-507b"), "e2e-507b-B"));
  assert.equal(open[0].data().status, "pending");
  assert.equal(open[0].data().id, open[0].id);
});

test("TAS-507: an old random-id pending request for the same phone is found and updated, no new one", async () => {
  const fs = adminDb();
  await seed507("e2e-507c", "01050700003", "29005070000033", "o507c");
  const legacy = fs.collection("device_unbind_requests").doc();
  await legacy.set({id: legacy.id, delegateUid: "e2e-507c", status: "pending", requestedDeviceId: "e2e-507c-B",
    requestedDeviceModel: "old", createdAt: 1});
  const r = await callLogin({phone: "01050700003", nationalId: "29005070000033", deviceId: "e2e-507c-B", deviceModel: "E2E"});
  assert.equal(r.body.error && r.body.error.reason, "device_mismatch");
  const open = await openRequests("e2e-507c");
  assert.deepEqual(open.map((d) => d.id), [legacy.id]);
  assert.equal(open[0].data().requestedDeviceId, "e2e-507c-B");
  assert.equal(open[0].data().requestedDeviceModel, "E2E");
});

test("TAS-507: the request query fails: login still answers, no duplicate, an approved fixed doc still binds", async () => {
  const fs = adminDb();
  await seed507("e2e-507d", "01050700004", "29005070000044", "o507d");
  const payload = {phone: "01050700004", nationalId: "29005070000044", deviceId: "e2e-507d-B", deviceModel: "E2E"};
  const first = await withFailingLookup("delegateUid", () => callLogin(payload));
  const second = await withFailingLookup("delegateUid", () => callLogin(payload));
  assert.equal(first.body.error && first.body.error.reason, "device_mismatch");
  assert.equal(second.body.error && second.body.error.reason, "device_mismatch");
  assert.equal((await openRequests("e2e-507d")).length, 1);
  const fixedRef = fs.collection("device_unbind_requests")
    .doc(loginUnbindRequestId(stableDelegateAuthUid("e2e-507d"), "e2e-507d-B"));
  await fixedRef.update({status: "approved"});
  const bound = await withFailingLookup("delegateUid", () => callLogin(payload));
  assert.equal(bound.status, 200, JSON.stringify(bound.body));
  assert.equal((await fixedRef.get()).data().status, "completed");
});

test("TAS-507: a closed fixed doc keeps its history; the next request is a new doc", async () => {
  const fs = adminDb();
  await seed507("e2e-507e", "01050700005", "29005070000055", "o507e");
  const payload = {phone: "01050700005", nationalId: "29005070000055", deviceId: "e2e-507e-B", deviceModel: "E2E"};
  await callLogin(payload);
  const fixedRef = fs.collection("device_unbind_requests")
    .doc(loginUnbindRequestId(stableDelegateAuthUid("e2e-507e"), "e2e-507e-B"));
  await fixedRef.update({status: "rejected"});
  const again = await callLogin(payload);
  assert.equal(again.body.error && again.body.error.reason, "device_mismatch");
  assert.equal((await fixedRef.get()).data().status, "rejected");
  const open = await openRequests("e2e-507e");
  assert.equal(open.length, 1);
  assert.notEqual(open[0].id, fixedRef.id);
  assert.equal(open[0].data().id, open[0].id);
});

// TAS-520: an approved request is consumed only by the device it is for (or
// by any device after an admin reset); another device's pending request is
// never rewritten.
async function seed520(id, phone, nid, org) {
  await seed507(id, phone, nid, org);
  return stableDelegateAuthUid(id);
}

test("TAS-520: a login from B leaves A's pending request alone and gets its own", async () => {
  const fs = adminDb();
  const uid = await seed520("e2e-520a", "01052000001", "29005200000011", "o520a");
  const base = {phone: "01052000001", nationalId: "29005200000011", deviceModel: "E2E"};
  await callLogin({...base, deviceId: "e2e-520a-C", deviceModel: "Phone C"});
  const rB = await callLogin({...base, deviceId: "e2e-520a-B", deviceModel: "Phone B"});
  assert.equal(rB.body.error && rB.body.error.reason, "device_mismatch");
  const cDoc = (await fs.collection("device_unbind_requests").doc(loginUnbindRequestId(uid, "e2e-520a-C")).get()).data();
  assert.equal(cDoc.requestedDeviceId, "e2e-520a-C");
  assert.equal(cDoc.requestedDeviceModel, "Phone C");
  const open = await openRequests("e2e-520a");
  assert.deepEqual(open.map((d) => d.data().requestedDeviceId).sort(), ["e2e-520a-B", "e2e-520a-C"]);
});

test("TAS-520: no deviceBindings after an approval: B is refused, the approved device binds", async () => {
  const fs = adminDb();
  const uid = await seed520("e2e-520b", "01052000002", "29005200000022", "o520b");
  const delegateRef = fs.doc("organizations/o520b/companies/c1/delegates/e2e-520b");
  // What approveUnbindRequest leaves for an old delegate: no binding doc, no mirror.
  await fs.collection("deviceBindings").doc(uid).delete();
  await delegateRef.update({boundDeviceId: FieldValue.delete()});
  const approved = fs.collection("device_unbind_requests").doc();
  await approved.set({id: approved.id, delegateUid: "e2e-520b", status: "approved",
    requestedDeviceId: "e2e-520b-A2", reason: "طلب تغيير الجهاز من تسجيل الدخول", createdAt: 1});
  const base = {phone: "01052000002", nationalId: "29005200000022", deviceModel: "E2E"};
  const fromB = await callLogin({...base, deviceId: "e2e-520b-B"});
  assert.equal(fromB.body.error && fromB.body.error.reason, "device_mismatch");
  assert.equal((await approved.get()).data().status, "approved");
  assert.equal((await fs.collection("deviceBindings").doc(uid).get()).exists, false);
  const fromA2 = await callLogin({...base, deviceId: "e2e-520b-A2"});
  assert.equal(fromA2.status, 200, JSON.stringify(fromA2.body));
  assert.equal((await approved.get()).data().status, "completed");
  assert.equal((await fs.collection("deviceBindings").doc(uid).get()).data().deviceId, "e2e-520b-A2");
});

test("TAS-520: an admin reset lets any device bind; a plain approved request with no device does not", async () => {
  const fs = adminDb();
  await seed520("e2e-520c", "01052000003", "29005200000033", "o520c");
  const base = {phone: "01052000003", nationalId: "29005200000033", deviceModel: "E2E"};
  const empty = fs.collection("device_unbind_requests").doc();
  await empty.set({id: empty.id, delegateUid: "e2e-520c", status: "approved", requestedDeviceId: "",
    reason: "سبب تاني", createdAt: 1});
  const refused = await callLogin({...base, deviceId: "e2e-520c-B"});
  assert.equal(refused.body.error && refused.body.error.reason, "device_mismatch");
  assert.equal((await empty.get()).data().status, "approved");
  const reset = fs.collection("device_unbind_requests").doc();
  await reset.set({id: reset.id, delegateUid: "e2e-520c", status: "approved", requestedDeviceId: "",
    reason: "فك الربط من الإدارة", createdAt: 2});
  const bound = await callLogin({...base, deviceId: "e2e-520c-B"});
  assert.equal(bound.status, 200, JSON.stringify(bound.body));
  assert.equal((await reset.get()).data().status, "completed");
});

// TAS-545: a bind that consumes a request closes every other approved request
// (another device's, an admin reset) and this device's pending ones, read
// again in the transaction; another device's pending request stays.
async function withAfterLookup(field, effect, fn) {
  const Query = AdminQuery;
  const original = Query.prototype.get;
  Query.prototype.get = async function patchedGet(...args) {
    const result = await original.apply(this, args);
    const filters = (this._queryOptions && this._queryOptions.filters) || [];
    if (filters.some((f) => f.field && f.field.formattedName === field)) await effect();
    return result;
  };
  try {
    return await fn();
  } finally {
    Query.prototype.get = original;
  }
}

async function unbindDoc(fields) {
  const ref = adminDb().collection("device_unbind_requests").doc();
  await ref.set({id: ref.id, createdAt: 1, ...fields});
  return ref;
}

const statusOf = async (ref) => (await ref.get()).data().status;

// Every call comes from 127.0.0.1: start each TAS-545 test with a fresh
// per-IP window (TAS-29, 40 calls), so the suite does not hit the limit.
async function resetLoginIpWindow() {
  const snap = await adminDb().collection("delegate_login_ip_limits").get();
  await Promise.all(snap.docs.map((d) => d.ref.delete()));
}

test("TAS-545 (a): B binds with an admin reset; A's old approval is closed and A is refused later", async () => {
  await resetLoginIpWindow();
  const uid = await seed520("e2e-545a", "01054500001", "29005450000011", "o545a");
  const base = {phone: "01054500001", nationalId: "29005450000011", deviceModel: "E2E"};
  const forA = await unbindDoc({delegateUid: "e2e-545a", status: "approved", requestedDeviceId: "e2e-545a-A2",
    reason: "طلب تغيير الجهاز من تسجيل الدخول", notifyByServer: true});
  const reset = await unbindDoc({delegateUid: "e2e-545a", status: "approved", requestedDeviceId: "",
    reason: "فك الربط من الإدارة", createdAt: 2});
  const fromB = await callLogin({...base, deviceId: "e2e-545a-B"});
  assert.equal(fromB.status, 200, JSON.stringify(fromB.body));
  assert.equal(await statusOf(reset), "completed");
  const closed = (await forA.get()).data();
  assert.equal(closed.status, "cancelled");
  assert.equal(closed.cancelledReason, "superseded_by_bind");
  assert.equal(closed.supersededBy, reset.id);
  assert.ok(closed.cancelledAt);
  const fromA2 = await callLogin({...base, deviceId: "e2e-545a-A2"});
  assert.equal(fromA2.body.error && fromA2.body.error.reason, "device_mismatch");
  assert.equal((await adminDb().collection("deviceBindings").doc(uid).get()).data().deviceId, "e2e-545a-B");
  const open = await openRequests("e2e-545a");
  assert.deepEqual(open.map((d) => [d.data().status, d.data().requestedDeviceId]), [["pending", "e2e-545a-A2"]]);
  // (d) the login writes no notification for the cancelled request.
  const notes = await adminDb().collection("notifications").where("delegateUid", "==", "e2e-545a").get();
  assert.equal(notes.size, 0);
});

test("TAS-545 (b): approved for A2 plus an admin reset; A2 binds, then C is refused", async () => {
  await resetLoginIpWindow();
  await seed520("e2e-545b", "01054500002", "29005450000022", "o545b");
  const base = {phone: "01054500002", nationalId: "29005450000022", deviceModel: "E2E"};
  const forA2 = await unbindDoc({delegateUid: "e2e-545b", status: "approved", requestedDeviceId: "e2e-545b-A2",
    reason: "طلب تغيير الجهاز من تسجيل الدخول"});
  const reset = await unbindDoc({delegateUid: "e2e-545b", status: "approved", requestedDeviceId: "",
    reason: "فك الربط من الإدارة", createdAt: 2});
  const fromA2 = await callLogin({...base, deviceId: "e2e-545b-A2"});
  assert.equal(fromA2.status, 200, JSON.stringify(fromA2.body));
  assert.equal(await statusOf(forA2), "completed");
  assert.equal(await statusOf(reset), "cancelled");
  const fromC = await callLogin({...base, deviceId: "e2e-545b-C"});
  assert.equal(fromC.body.error && fromC.body.error.reason, "device_mismatch");
});

test("TAS-545: B binds with a reset; B's own pending request closes, C's pending request stays", async () => {
  await resetLoginIpWindow();
  const uid = await seed520("e2e-545p", "01054500003", "29005450000033", "o545p");
  const base = {phone: "01054500003", nationalId: "29005450000033", deviceModel: "E2E"};
  await callLogin({...base, deviceId: "e2e-545p-B"});
  await callLogin({...base, deviceId: "e2e-545p-C"});
  const bFixed = adminDb().collection("device_unbind_requests").doc(loginUnbindRequestId(uid, "e2e-545p-B"));
  const cFixed = adminDb().collection("device_unbind_requests").doc(loginUnbindRequestId(uid, "e2e-545p-C"));
  assert.equal(await statusOf(bFixed), "pending");
  const reset = await unbindDoc({delegateUid: "e2e-545p", status: "approved", requestedDeviceId: "",
    reason: "فك الربط من الإدارة"});
  const fromB = await callLogin({...base, deviceId: "e2e-545p-B"});
  assert.equal(fromB.status, 200, JSON.stringify(fromB.body));
  assert.equal(await statusOf(reset), "completed");
  assert.equal(await statusOf(bFixed), "cancelled");
  assert.equal(await statusOf(cFixed), "pending");
});

test("TAS-545 (c): a request rejected or completed between the query and the transaction is not cancelled", async () => {
  await resetLoginIpWindow();
  await seed520("e2e-545c", "01054500004", "29005450000044", "o545c");
  const base = {phone: "01054500004", nationalId: "29005450000044", deviceModel: "E2E"};
  const forA2 = await unbindDoc({delegateUid: "e2e-545c", status: "approved", requestedDeviceId: "e2e-545c-A2",
    reason: "طلب تغيير الجهاز من تسجيل الدخول"});
  const bPending = await unbindDoc({delegateUid: "e2e-545c", status: "pending", requestedDeviceId: "e2e-545c-B",
    reason: "طلب تغيير الجهاز من تسجيل الدخول"});
  const reset = await unbindDoc({delegateUid: "e2e-545c", status: "approved", requestedDeviceId: "",
    reason: "فك الربط من الإدارة", createdAt: 2});
  const fromB = await withAfterLookup("delegateUid", async () => {
    await forA2.update({status: "completed"});
    await bPending.update({status: "rejected"});
  }, () => callLogin({...base, deviceId: "e2e-545c-B"}));
  assert.equal(fromB.status, 200, JSON.stringify(fromB.body));
  assert.equal(await statusOf(reset), "completed");
  assert.equal(await statusOf(forA2), "completed");
  assert.equal(await statusOf(bPending), "rejected");
});

test("TAS-545 (e): a reset cancelled after the query and before the transaction is not consumed", async () => {
  await resetLoginIpWindow();
  const uid = await seed520("e2e-545e", "01054500005", "29005450000055", "o545e");
  const base = {phone: "01054500005", nationalId: "29005450000055", deviceModel: "E2E"};
  const reset = await unbindDoc({delegateUid: "e2e-545e", status: "approved", requestedDeviceId: "",
    reason: "فك الربط من الإدارة"});
  const fromC = await withAfterLookup("delegateUid", () => reset.update({status: "cancelled"}),
    () => callLogin({...base, deviceId: "e2e-545e-C"}));
  assert.equal(fromC.body.error && fromC.body.error.reason, "device_mismatch");
  assert.equal(await statusOf(reset), "cancelled");
  assert.equal((await adminDb().collection("deviceBindings").doc(uid).get()).data().deviceId, "e2e-545e-A");
});

// TAS-807: a forced sign-out reaches every chain of the person; the next
// sign-in clears requireReLogin on every flagged copy, only after the token
// exists, and leaves another person's copy alone. Fake data only.
test("TAS-807: force logout in chain A reaches chain B; the login clears both, never before the token", async () => {
  await resetLoginIpWindow();
  const fs = adminDb();
  const phone = "01080700001";
  const nid = "29008070000011";
  const A = "organizations/o807a/companies/c807a/delegates/e2e-807";
  const B = "organizations/o807b/companies/c807b/delegates/e2e-807";
  const OTHER = "organizations/o807b/companies/c807b/delegates/e2e-807-other";
  const base = {phoneNumber: phone, nationalityID: nid, uid: "e2e-807", status: "active", fullName: "E2E Fake 807"};
  // TAS-875: an old id_card_changed code on A must not survive the admin sign-out.
  await fs.doc(A).set({...base, organizationUID: "o807a", companyUID: "c807a", forceLogoutCode: "id_card_changed"});
  await fs.doc(B).set({...base, organizationUID: "o807b", companyUID: "c807b"});
  await fs.doc(OTHER).set({phoneNumber: phone, nationalityID: "29108070000099", uid: "e2e-807-other",
    status: "active", fullName: "E2E Fake 807 other", requireReLogin: true});
  await fs.doc("users/e2e-807-super").set({role: "super_admin", fake: true});
  await fs.doc("users/e2e-807-hr").set({role: "hr", fake: true});

  const run = (uid) => fnExports.forceLogoutDelegatePerson.run(
    {orgId: "o807a", compId: "c807a", delegateId: "e2e-807"},
    {auth: {uid, token: {firebase: {sign_in_provider: "password"}}}},
  );
  await assert.rejects(run("e2e-807-hr"), (e) => e.code === "permission-denied");
  assert.deepEqual(await run("e2e-807-super"), {updated: 2, skipped: 0, matched: true});
  for (const p of [A, B]) {
    const d = (await fs.doc(p).get()).data();
    assert.equal(d.requireReLogin, true, p);
    assert.ok(d.forceLogoutAt && typeof d.forceLogoutAt.toMillis === "function", p);
    assert.equal(d.forceLogoutCode, undefined, p);
  }
  // TAS-875: a code written later (ID card change) is cleared by the sign-in.
  await fs.doc(B).update({forceLogoutCode: "id_card_changed"});
  const audit = await fs.collection("security_audit_logs").where("delegateUid", "==", "e2e-807").get();
  assert.equal(audit.size, 1);
  assert.equal(audit.docs[0].get("delegatePhone"), undefined);

  // A failed token clears nothing.
  const auth = adminAuth();
  const mint = auth.createCustomToken;
  auth.createCustomToken = async () => {
    throw Object.assign(new Error("token failed"), {code: "auth/internal-error"});
  };
  let failed;
  try {
    failed = await callLogin({phone, nationalId: nid, deviceId: "e2e-807-device", deviceModel: "E2E"});
  } finally {
    auth.createCustomToken = mint;
  }
  assert.equal(failed.status, 400);
  for (const p of [A, B]) assert.equal((await fs.doc(p).get()).get("requireReLogin"), true, p);

  const ok = await callLogin({phone, nationalId: nid, deviceId: "e2e-807-device", deviceModel: "E2E"});
  assert.equal(ok.status, 200, JSON.stringify(ok.body));
  for (const p of [A, B]) {
    const d = (await fs.doc(p).get()).data();
    assert.equal(d.requireReLogin, false, p);
    assert.ok(d.reLoginCompletedAt, p);
    assert.ok(d.forceLogoutAt, "the stamp stays: the app decides by it");
    assert.equal(d.forceLogoutCode, undefined, p);
  }
  assert.equal((await fs.doc(OTHER).get()).get("requireReLogin"), true);
});
