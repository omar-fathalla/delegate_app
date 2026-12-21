#!/usr/bin/env node
/**
 * TAS-674: check the compact delegate claims and the rules fallback on
 * tashil-dev (never production) with fake data tagged seed-fake-tas674.
 *
 *   node scripts/dev/tas674-dev-verify.js seed     # fake chains + delegates (idempotent)
 *   node scripts/dev/tas674-dev-verify.js check    # login, refresh, writes, prints a summary
 *   node scripts/dev/tas674-dev-verify.js strip    # remove the claims of the no-claims fake (prod state)
 *
 * Delegates (DEV-FAKE-DATA.md):
 *   seedFakeTas674Multi1   in 39 fake chains, logs in with delegateLoginV2
 *   seedFakeTas674NoClm1   in 3 fake chains, an ID token with NO claims
 *   seedFakeTas674Strngr   no delegate doc (must be refused)
 * Needs ADC (gcloud auth application-default login). Prints no tokens.
 */
"use strict";
const path = require("path");
const {initializeApp} = require(path.resolve(__dirname, "../../functions/node_modules/firebase-admin/lib/app"));
const {getAuth} = require(path.resolve(__dirname, "../../functions/node_modules/firebase-admin/lib/auth"));
const {getFirestore} = require(path.resolve(__dirname, "../../functions/node_modules/firebase-admin/lib/firestore"));
const {execSync} = require("child_process");

const PROJECT = "tashil-dev";
const BUCKET = "tashil-dev.firebasestorage.app";
const CHAINS = 39;
const MULTI = "seedFakeTas674Multi1";
const NOCLM = "seedFakeTas674NoClm1";
const STRANGER = "seedFakeTas674Strngr";
const org = (i) => `seed-fake-tas674-o${String(i).padStart(2, "0")}`;
const co = (i) => `seed-fake-tas674-c${String(i).padStart(2, "0")}`;
const MULTI_ID = {phone: "01500006741", nationalId: "29001010167401"};
const NOCLM_ID = {phone: "01500006742", nationalId: "29001010167402"};

// createCustomToken signs with this SA (IAM signBlob) when ADC is a user.
initializeApp({projectId: PROJECT, serviceAccountId: "firebase-adminsdk-fbsvc@tashil-dev.iam.gserviceaccount.com"});
const db = getFirestore();

function apiKey() {
  const token = execSync("gcloud auth print-access-token", {encoding: "utf8"}).trim();
  const out = execSync(`curl -s -H "Authorization: Bearer ${token}" -H "x-goog-user-project: ${PROJECT}" ` +
    `https://identitytoolkit.googleapis.com/admin/v2/projects/${PROJECT}/config`, {encoding: "utf8"});
  return JSON.parse(out).client.apiKey;
}

async function post(url, body, headers = {}) {
  const res = await fetch(url, {method: "POST", headers: {"Content-Type": "application/json", ...headers},
    body: typeof body === "string" ? body : JSON.stringify(body)});
  const text = await res.text();
  let json = null;
  try { json = JSON.parse(text); } catch (_) { /* not json */ }
  return {status: res.status, json, text};
}

function claimsOf(idToken) {
  return JSON.parse(Buffer.from(idToken.split(".")[1], "base64url").toString("utf8"));
}

async function seed() {
  const fake = {fake: true, tag: "seed-fake-tas674"};
  for (let i = 0; i < CHAINS; i++) {
    await db.doc(`organizations/${org(i)}`).set({name: `سلسلة تجريبية TAS-674 رقم ${i}`, ...fake}, {merge: true});
    await db.doc(`organizations/${org(i)}/companies/${co(i)}`).set({
      name: `شركة تجريبية TAS-674 رقم ${i}`, organizationUID: org(i), ...fake}, {merge: true});
    await db.doc(`organizations/${org(i)}/companies/${co(i)}/delegates/${MULTI}`).set({
      uid: MULTI, fullName: "مندوب تجريبي متعدد السلاسل TAS-674", phoneNumber: MULTI_ID.phone,
      nationalityID: MULTI_ID.nationalId, status: "active", role: "delegate",
      organizationUID: org(i), companyUID: co(i), createdAt: new Date(Date.UTC(2026, 0, 1 + i)), ...fake,
    }, {merge: true});
    if (i < 3) {
      await db.doc(`organizations/${org(i)}/companies/${co(i)}/delegates/${NOCLM}`).set({
        uid: NOCLM, fullName: "مندوب تجريبي من غير claims TAS-674", phoneNumber: NOCLM_ID.phone,
        nationalityID: NOCLM_ID.nationalId, status: "active", role: "delegate",
        organizationUID: org(i), companyUID: co(i), createdAt: new Date(Date.UTC(2026, 0, 1 + i)), ...fake,
      }, {merge: true});
    }
  }
  for (const uid of [NOCLM, STRANGER]) {
    try { await getAuth().getUser(uid); } catch (_) { await getAuth().createUser({uid}); }
  }
  console.log(JSON.stringify({seeded: {chains: CHAINS, delegates: [MULTI, NOCLM], authOnly: [STRANGER]}}));
}

async function strip() {
  await getAuth().setCustomUserClaims(NOCLM, null);
  await getAuth().setCustomUserClaims(STRANGER, null);
  console.log(JSON.stringify({stripped: [NOCLM, STRANGER]}));
}

async function idTokenFor(key, customToken) {
  const s = await post(`https://identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=${key}`,
    {token: customToken, returnSecureToken: true});
  if (!s.json || !s.json.refreshToken) throw new Error(`signIn ${s.status}`);
  // Refresh: the ID token is re-minted from the claims stored on the user.
  const r = await post(`https://securetoken.googleapis.com/v1/token?key=${key}`,
    `grant_type=refresh_token&refresh_token=${encodeURIComponent(s.json.refreshToken)}`,
    {"Content-Type": "application/x-www-form-urlencoded"});
  if (!r.json || !r.json.id_token) throw new Error(`refresh ${r.status}`);
  return r.json.id_token;
}

const v = (x) => typeof x === "string" ? {stringValue: x} : {mapValue: {fields: Object.fromEntries(
  Object.entries(x).map(([k, val]) => [k, typeof val === "number" ? {doubleValue: val} : {stringValue: val}]))}};

async function writeCheckIn(idToken, uid, i, docId) {
  const name = `projects/${PROJECT}/databases/(default)/documents/attendance_logs/${docId}`;
  const fields = {
    delegateId: v(uid), userId: v(uid), companyId: v(co(i)), organizationId: v(org(i)),
    type: v("check_in"), location: v({latitude: 30.1, longitude: 31.2}), deviceInfo: v("tas674-dev-verify"),
    branchName: v("فرع تجريبي TAS-674"),
  };
  const r = await post(`https://firestore.googleapis.com/v1/projects/${PROJECT}/databases/(default)/documents:commit`, {
    writes: [{update: {name, fields}, currentDocument: {exists: false},
      updateTransforms: [{fieldPath: "timestamp", setToServerValue: "REQUEST_TIME"}]}],
  }, {Authorization: `Bearer ${idToken}`});
  return r.status;
}

async function writeCheckOut(idToken, uid, i, inId) {
  const base = `projects/${PROJECT}/databases/(default)/documents/attendance_logs`;
  const outId = `${inId}-out`;
  const r = await post(`https://firestore.googleapis.com/v1/projects/${PROJECT}/databases/(default)/documents:commit`, {
    writes: [
      {update: {name: `${base}/${outId}`, fields: {
        delegateId: v(uid), userId: v(uid), companyId: v(co(i)), organizationId: v(org(i)), type: v("check_out"),
        location: v({latitude: 30.1, longitude: 31.2}), relatedCheckInId: v(inId), branchName: v("فرع تجريبي TAS-674")}},
      currentDocument: {exists: false},
      updateTransforms: [{fieldPath: "timestamp", setToServerValue: "REQUEST_TIME"}]},
      {update: {name: `${base}/${inId}`, fields: {checkOutLocation: v({latitude: 30.1, longitude: 31.2}), checkOutDocId: v(outId)}},
        updateMask: {fieldPaths: ["checkOutLocation", "checkOutDocId"]},
        updateTransforms: [{fieldPath: "checkOutTime", setToServerValue: "REQUEST_TIME"}]},
    ],
  }, {Authorization: `Bearer ${idToken}`});
  return r.status;
}

async function upload(idToken, i, name) {
  const objectPath = `organizations/${org(i)}/companies/${co(i)}/permissions/seed-fake-tas674-perm/${name}`;
  const res = await fetch(`https://firebasestorage.googleapis.com/v0/b/${BUCKET}/o?name=${encodeURIComponent(objectPath)}`, {
    method: "POST", headers: {"Authorization": `Firebase ${idToken}`, "Content-Type": "image/jpeg"},
    body: Buffer.from("tas674 fake image\n"),
  });
  return res.status;
}

async function check() {
  const key = apiKey();
  const stamp = Date.now();
  const out = {};
  // 1) Login like the app (v1.14.2 sends phone + national ID + device id).
  const login = await post("https://us-central1-tashil-dev.cloudfunctions.net/delegateLoginV2",
    {data: {phone: MULTI_ID.phone, nationalId: MULTI_ID.nationalId, deviceId: "tas674-fake-device-0001"}});
  out.loginStatus = login.status;
  if (!login.json || !login.json.result) throw new Error(`login failed ${login.status} ${login.text.slice(0, 200)}`);
  const stored = (await getAuth().getUser(MULTI)).customClaims || {};
  out.storedClaims = {role: stored.role, delegateId: stored.delegateId === MULTI, orgId: stored.orgId,
    hasOrgIds: "orgIds" in stored, hasCompanyIds: "companyIds" in stored,
    bytes: Buffer.byteLength(JSON.stringify(stored))};
  const m = await db.doc(`delegate_memberships/${MULTI}`).get();
  out.membership = {exists: m.exists, orgIds: (m.get("orgIds") || []).length, companyIds: (m.get("companyIds") || []).length};
  const multiToken = await idTokenFor(key, login.json.result.token);
  const tc = claimsOf(multiToken);
  out.refreshedToken = {role: tc.role, orgId: tc.orgId, hasOrgIds: "orgIds" in tc};
  out.multiCheckIn20 = await writeCheckIn(multiToken, MULTI, 20, `seed-fake-tas674-in-m-${stamp}`);
  out.multiCheckOut20 = await writeCheckOut(multiToken, MULTI, 20, `seed-fake-tas674-in-m-${stamp}`);
  out.multiPhoto30 = await upload(multiToken, 30, `photo_${MULTI}_${stamp}.jpg`);
  out.multiPhoto0 = await upload(multiToken, 0, `photo_${MULTI}_${stamp}.jpg`);
  // 2) No claims at all (the prod state of 897 users).
  await getAuth().setCustomUserClaims(NOCLM, null);
  const noToken = await idTokenFor(key, await getAuth().createCustomToken(NOCLM));
  out.noClaimsToken = {role: claimsOf(noToken).role || null};
  out.noClaimsCheckIn2 = await writeCheckIn(noToken, NOCLM, 2, `seed-fake-tas674-in-n-${stamp}`);
  out.noClaimsCheckOut2 = await writeCheckOut(noToken, NOCLM, 2, `seed-fake-tas674-in-n-${stamp}`);
  out.noClaimsPhoto1 = await upload(noToken, 1, `photo_${NOCLM}_${stamp}.jpg`);
  out.noClaimsOtherChain20 = await writeCheckIn(noToken, NOCLM, 20, `seed-fake-tas674-in-n20-${stamp}`);
  // 3) A stranger with no delegate doc.
  await getAuth().setCustomUserClaims(STRANGER, null);
  const sToken = await idTokenFor(key, await getAuth().createCustomToken(STRANGER));
  out.strangerCheckIn = await writeCheckIn(sToken, STRANGER, 2, `seed-fake-tas674-in-s-${stamp}`);
  out.strangerPhoto = await upload(sToken, 1, `photo_${STRANGER}_${stamp}.jpg`);
  console.log(JSON.stringify(out, null, 1));
}

async function uploadPath(idToken, objectPath) {
  const res = await fetch(`https://firebasestorage.googleapis.com/v0/b/${BUCKET}/o?name=${encodeURIComponent(objectPath)}`, {
    method: "POST", headers: {"Authorization": `Firebase ${idToken}`, "Content-Type": "image/jpeg"},
    body: Buffer.from("tas674 fake image\n"),
  });
  return res.status;
}

async function readPath(idToken, objectPath) {
  const res = await fetch(`https://firebasestorage.googleapis.com/v0/b/${BUCKET}/o/${encodeURIComponent(objectPath)}?alt=media`, {
    headers: {"Authorization": `Firebase ${idToken}`},
  });
  return res.status;
}

// Storage-only probes for the compact-claims token (which rule part denies).
async function probe() {
  const key = apiKey();
  const stamp = Date.now();
  const login = await post("https://us-central1-tashil-dev.cloudfunctions.net/delegateLoginV2",
    {data: {phone: MULTI_ID.phone, nationalId: MULTI_ID.nationalId, deviceId: "tas674-fake-device-0001"}});
  const t = await idTokenFor(key, login.json.result.token);
  const out = {};
  const g = await fetch(`https://firestore.googleapis.com/v1/projects/${PROJECT}/databases/(default)/documents/delegate_memberships/${MULTI}`,
    {headers: {Authorization: `Bearer ${t}`}});
  out.membershipGet = g.status;
  out.leave30 = await uploadPath(t, `leave_attachments/${co(30)}/${MULTI}/leave_${stamp}.jpg`);
  out.leave0 = await uploadPath(t, `leave_attachments/${co(0)}/${MULTI}/leave_${stamp}.jpg`);
  out.perm30plain = await uploadPath(t, `organizations/${org(30)}/companies/${co(30)}/permissions/seed-fake-tas674-perm/photo_${stamp}.jpg`);
  // TAS-679: the new leave path names the chain (403 until the TAS-679
  // storage.rules are on tashil-dev, then 200 for both).
  out.leaveChain30 = await uploadPath(t, `organizations/${org(30)}/companies/${co(30)}/leave_attachments/${MULTI}/leave_${stamp}.jpg`);
  out.leaveChain0 = await uploadPath(t, `organizations/${org(0)}/companies/${co(0)}/leave_attachments/${MULTI}/leave_${stamp}.jpg`);
  // TAS-679 item 6: reading a permission photo in a non-primary company
  // goes through delegateTokenReadsCompany (delegate_memberships).
  if (out.perm30plain === 200) {
    out.permRead30 = await readPath(t, `organizations/${org(30)}/companies/${co(30)}/permissions/seed-fake-tas674-perm/photo_${stamp}.jpg`);
  }
  console.log(JSON.stringify(out));
}

const cmd = process.argv[2];
({seed, check, strip, probe}[cmd] || (async () => { console.error("usage: seed | check | strip"); process.exit(2); }))()
  .then(() => process.exit(0))
  .catch((e) => { console.error("FAIL:", e && e.message); process.exit(1); });
