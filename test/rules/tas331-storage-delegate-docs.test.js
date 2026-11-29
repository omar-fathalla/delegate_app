/**
 * TAS-331: delegate documents store Storage paths (profileImagePath,
 * documents[].documentPath, ...). Whoever reads the delegate doc in
 * Firestore should read the file by path; storage must never be wider.
 *
 * Same method as tas332-storage-read-parity.test.js: each principal reads
 * the Firestore doc and the object. KNOWN_GAP lists the readers storage.rules
 * cannot reach yet (documented in storage.rules and USER-ROLES-LOGIC.md 5.13;
 * the app falls back to the legacy URL while write_legacy_storage_urls is on).
 */
"use strict";
const {describe, test, before, after} = require("node:test");
const assert = require("node:assert/strict");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment} = require("./_rules_testing");
const {doc, setDoc, getDoc} = require("firebase/firestore");
const {ref, uploadBytes, getBytes} = require("firebase/storage");

function splitHost(envName, fallback) {
  const raw = process.env[envName] || fallback;
  const [host, port] = raw.split(":");
  return {host, port: Number(port)};
}

const bytes = Uint8Array.from(Buffer.from("tas331 fixture\n"));

const STAFF = {
  superA: {role: "super_admin"},
  techA: {role: "technical_support"},
  hrA: {role: "hr", companyUID: "coA", organizationUID: "o1"},
  supA: {role: "admin", companyUID: "coA", organizationUID: "o1"},
  accA: {role: "accountant", companyUID: "coA", organizationUID: "o1"},
  bmA: {role: "branches_marketing", companyUID: "coA", organizationUID: "o1"},
  mkA: {role: "marketing", companyUID: "coA", organizationUID: "o1"},
  mkA2: {role: "marketing", companyUID: "coA2", organizationUID: "o1"},
  orgAdm: {role: "organization_admin", companyUID: "", organizationUID: "o1"},
  hrA2: {role: "hr", companyUID: "coA2", organizationUID: "o1"},
  accA2: {role: "accountant", companyUID: "coA2", organizationUID: "o1"},
  hrB: {role: "hr", companyUID: "coB", organizationUID: "o2"},
};

const DELEGATES = {
  owner: {uid: "dlgT", claims: {delegateId: "dlgT", companyId: "coA", orgId: "o1"}},
  supCoA: {uid: "supD", claims: {delegateId: "supD", companyId: "coA", orgId: "o1"}},
  plainCoA: {uid: "plainD", claims: {delegateId: "plainD", companyId: "coA", orgId: "o1"}},
  supCoB: {uid: "supB", claims: {delegateId: "supB", companyId: "coB", orgId: "o2"}},
};

const PRINCIPALS = [...Object.keys(STAFF), ...Object.keys(DELEGATES)];

const FIELDS = {
  "delegates.profileImagePath / documents[].documentPath": {
    doc: "organizations/o1/companies/coA/delegates/dlgT",
    obj: "delegate_documents/dlgT/personalPhoto_1.jpg",
  },
  "delegate_requests.receiptImagePath": {
    doc: "delegate_requests/dlgT",
    obj: "delegate_subscription_receipts/dlgT/receipt.jpg",
  },
  // TAS-338: an old folder with no storage_upload_intents doc.
  "no intent: delegates.profileImagePath": {
    doc: "organizations/o1/companies/coA/delegates/dlgN",
    obj: "delegate_documents/dlgN/personalPhoto_1.jpg",
  },
  // TAS-338 review: a pending request's own folder (no delegate record yet).
  // The app reserves an intent for the request id before the upload.
  "pending request folder: delegate_requests national ID": {
    doc: "delegate_requests/reqP",
    obj: "delegate_documents/reqP/national_id_front.jpg",
  },
  // TAS-338: dlgT added to a second company; its intent still names coA.
  "second company: delegates.profileImagePath": {
    doc: "organizations/o1/companies/coA2/delegates/dlgT",
    // Same folder as the coA copy: Firestore read = either copy.
    alsoDoc: "organizations/o1/companies/coA/delegates/dlgT",
    obj: "delegate_documents/dlgT/personalPhoto_1.jpg",
  },
};

// Firestore allows, storage cannot tell yet (see storage.rules TAS-331).
// Firestore lets marketing read the whole chain, accountant / branches
// marketing their company; storage cannot tell the chain yet (TAS-447).
const KNOWN_GAP = new Set([
  "delegates.profileImagePath / documents[].documentPath|orgAdm",
  "delegates.profileImagePath / documents[].documentPath|mkA",
  "delegates.profileImagePath / documents[].documentPath|mkA2",
  "delegate_requests.receiptImagePath|orgAdm",
  "no intent: delegates.profileImagePath|hrA",
  "no intent: delegates.profileImagePath|supA",
  "no intent: delegates.profileImagePath|accA",
  "no intent: delegates.profileImagePath|bmA",
  "no intent: delegates.profileImagePath|mkA",
  "no intent: delegates.profileImagePath|mkA2",
  "no intent: delegates.profileImagePath|orgAdm",
  "second company: delegates.profileImagePath|hrA2",
  "second company: delegates.profileImagePath|accA2",
  "second company: delegates.profileImagePath|mkA",
  "second company: delegates.profileImagePath|mkA2",
  "second company: delegates.profileImagePath|orgAdm",
  "pending request folder: delegate_requests national ID|orgAdm",
]);

// Storage WIDER than Firestore, known since TAS-331 (Grok review of TAS-338):
// a request folder's intent names the request's company, so its accountant
// and branches marketing read a pending request's images. TAS-447 closes it.
// The test fails if a new widening shows up or a listed one is gone.
const KNOWN_WIDER = new Set([
  "pending request folder: delegate_requests national ID|accA",
  "pending request folder: delegate_requests national ID|bmA",
]);

describe("TAS-331 storage read parity for delegate document paths", () => {
  let env;
  const fsHost = splitHost("FIRESTORE_EMULATOR_HOST", "127.0.0.1:8080");
  const stHost = splitHost("FIREBASE_STORAGE_EMULATOR_HOST", "127.0.0.1:9199");
  const matrix = {};

  before(async () => {
    env = await initializeTestEnvironment({
      projectId: "demo-tas331-storage",
      firestore: {host: fsHost.host, port: fsHost.port,
        rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
      storage: {host: stHost.host, port: stHost.port,
        rules: readFileSync(resolve(__dirname, "../../storage.rules"), "utf8")},
    });
    await env.clearFirestore();
    await env.clearStorage();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      for (const [uid, data] of Object.entries(STAFF)) await setDoc(doc(db, `users/${uid}`), data);
      await setDoc(doc(db, "organizations/o1"), {name: "o1"});
      await setDoc(doc(db, "organizations/o2"), {name: "o2"});
      await setDoc(doc(db, "organizations/o1/companies/coA"), {name: "coA"});
      await setDoc(doc(db, "organizations/o1/companies/coA2"), {name: "coA2"});
      await setDoc(doc(db, "organizations/o2/companies/coB"), {name: "coB"});
      const base = {organizationUID: "o1", companyUID: "coA", status: "active"};
      await setDoc(doc(db, "organizations/o1/companies/coA/delegates/dlgT"),
        {...base, uid: "dlgT", position: "delegate", profileImagePath: FIELDS[Object.keys(FIELDS)[0]].obj});
      await setDoc(doc(db, "organizations/o1/companies/coA/delegates/supD"), {...base, uid: "supD", position: "supervisor"});
      await setDoc(doc(db, "organizations/o1/companies/coA/delegates/plainD"), {...base, uid: "plainD", position: "delegate"});
      await setDoc(doc(db, "organizations/o2/companies/coB/delegates/supB"),
        {organizationUID: "o2", companyUID: "coB", status: "active", uid: "supB", position: "supervisor"});
      await setDoc(doc(db, "delegate_requests/dlgT"), {organizationUID: "o1", companyUID: "coA",
        status: "pending", requestType: "new_delegate", supervisorUid: "supA", receiptImagePath: "x"});
      await setDoc(doc(db, "storage_upload_intents/dlgT"), {companyUID: "coA"});
      await setDoc(doc(db, "delegate_requests/reqP"), {organizationUID: "o1", companyUID: "coA",
        status: "pending", requestType: "new_delegate", supervisorUid: "someoneElse", orgCompanyCheck: "ok"});
      await setDoc(doc(db, "storage_upload_intents/reqP"), {companyUID: "coA"});
      await setDoc(doc(db, "organizations/o1/companies/coA/delegates/dlgN"),
        {...base, uid: "dlgN", position: "delegate", profileImagePath: "delegate_documents/dlgN/personalPhoto_1.jpg"});
      await setDoc(doc(db, "organizations/o1/companies/coA2/delegates/dlgT"),
        {...base, companyUID: "coA2", uid: "dlgT", position: "delegate",
          profileImagePath: "delegate_documents/dlgT/personalPhoto_1.jpg"});
      for (const o of new Set(Object.values(FIELDS).map((f) => f.obj))) await uploadBytes(ref(ctx.storage(), o), bytes);
    });
  });

  after(async () => {
    if (env) {
      // eslint-disable-next-line no-console
      console.log("\nTAS-331 matrix (F=Firestore read, S=Storage read):\n" +
        Object.entries(matrix).map(([field, row]) => `${field}\n  ${Object.entries(row)
          .map(([p, r]) => `${p}:${r.fs ? "F" : "-"}${r.st ? "S" : "-"}`).join(" ")}`).join("\n"));
      await env.cleanup();
    }
  });

  function ctxFor(name) {
    if (STAFF[name]) return env.authenticatedContext(name, {firebase: {sign_in_provider: "password"}});
    const d = DELEGATES[name];
    return env.authenticatedContext(d.uid, {firebase: {sign_in_provider: "custom"}, role: "delegate", ...d.claims});
  }

  async function allowed(p) {
    try {
      await p;
      return true;
    } catch (e) {
      return false;
    }
  }

  for (const [field, f] of Object.entries(FIELDS)) {
    test(`${field}: storage read == Firestore read (known gaps listed)`, async () => {
      matrix[field] = {};
      const gaps = [];
      const wider = [];
      const stale = [];
      for (const p of PRINCIPALS) {
        const ctx = ctxFor(p);
        const fs = await allowed(getDoc(doc(ctx.firestore(), f.doc)))
          || (f.alsoDoc ? await allowed(getDoc(doc(ctx.firestore(), f.alsoDoc))) : false);
        const st = await allowed(getBytes(ref(ctx.storage(), f.obj)));
        matrix[field][p] = {fs, st};
        if (fs && !st && !KNOWN_GAP.has(`${field}|${p}`)) gaps.push(p);
        // TAS-338: a listed gap that no longer exists must leave the list.
        if (KNOWN_GAP.has(`${field}|${p}`) && !(fs && !st)) stale.push(p);
        if (st && !fs && !KNOWN_WIDER.has(`${field}|${p}`)) wider.push(p);
        if (KNOWN_WIDER.has(`${field}|${p}`) && !(st && !fs)) stale.push(p);
      }
      assert.deepEqual(wider, [], `${field}: storage wider than Firestore for ${wider.join(", ")}`);
      assert.deepEqual(gaps, [], `${field}: Firestore allows but storage denies ${gaps.join(", ")}`);
      assert.deepEqual(stale, [], `${field}: KNOWN_GAP / KNOWN_WIDER entries that no longer hold: ${stale.join(", ")}`);
    });
  }

  // TAS-434 (user decision 2026-11-28): no "supervisor delegate". A delegate
  // whose own copy says position supervisor reads neither the colleague's doc
  // nor the colleague's files in its own company.
  test("TAS-434: a delegate with position supervisor cannot read a colleague's doc or folder", async () => {
    // (The request's supervisorUid is the company's staff supervisor supA.)
    const ctx = ctxFor("supCoA");
    const f = FIELDS["delegates.profileImagePath / documents[].documentPath"];
    assert.equal(await allowed(getDoc(doc(ctx.firestore(), f.doc))), false, f.doc);
    assert.equal(await allowed(getBytes(ref(ctx.storage(), f.obj))), false, f.obj);
  });

  test("a supervisor of another company cannot read the folder", async () => {
    const st = await allowed(getBytes(ref(ctxFor("supCoB").storage(), FIELDS[Object.keys(FIELDS)[0]].obj)));
    assert.equal(st, false);
  });
});
