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
const {ref, uploadBytes, getBytes, deleteObject} = require("firebase/storage");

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
  orgAdmB: {role: "organization_admin", companyUID: "", organizationUID: "o2"},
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
    // dlgT also has a copy in coA2 (below): one folder, either copy reads it.
    alsoDoc: "organizations/o1/companies/coA2/delegates/dlgT",
    obj: "delegate_documents/dlgT/personalPhoto_1.jpg",
  },
  "delegate_requests.receiptImagePath": {
    doc: "delegate_requests/dlgT",
    obj: "delegate_subscription_receipts/dlgT/receipt.jpg",
  },
  // TAS-338 review: a pending request's own folder (no delegate record yet).
  // The app reserves an intent for the request id before the upload.
  "pending request folder: delegate_requests national ID": {
    doc: "delegate_requests/reqP",
    obj: "delegate_documents/reqP/national_id_front.jpg",
  },
  // TAS-447: a delegate's own folder whose intent only syncDelegateFolderReaders
  // wrote (read lists, no write companyUID), e.g. a self-uploaded photo.
  "reader-only intent: delegates.profileImagePath": {
    doc: "organizations/o1/companies/coA/delegates/dlgN",
    obj: "delegate_documents/dlgN/personalPhoto_1.jpg",
  },
  // TAS-447: an intent from before the read lists (until the backfill).
  "legacy intent without lists: delegates.profileImagePath": {
    doc: "organizations/o1/companies/coA/delegates/dlgL",
    obj: "delegate_documents/dlgL/personalPhoto_1.jpg",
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
// TAS-447 closed the chain-wide readers (org admin, marketing of another
// company), the second company and the reader-only intent. Left: an intent
// from before the read lists (closed by scripts/backfill_storage_folder_readers.js).
// The delegate-token supervisor read is gone (TAS-434).
const KNOWN_GAP = new Set([
  // TAS-484 closed marketing bound to another company in Firestore too
  // (nestedDelegateStaffReadOk), so mkA2 now matches storage and is gone.
  "legacy intent without lists: delegates.profileImagePath|orgAdm",
  "legacy intent without lists: delegates.profileImagePath|mkA",
  // TAS-447: accountant / branches marketing read through readCompanyUIDs
  // only (the intent's companyUID also names a request's company).
  "legacy intent without lists: delegates.profileImagePath|accA",
  "legacy intent without lists: delegates.profileImagePath|bmA",
  // TAS-673 (temporary, user decision 1 Dec 2026): company staff read the
  // delegates of every company in their chain in Firestore (the live HR web
  // checks national IDs chain-wide); Storage keeps the company scope. Remove
  // with cgDelegateStaffReadOk's chain read.
  "reader-only intent: delegates.profileImagePath|hrA2",
  "reader-only intent: delegates.profileImagePath|accA2",
  "legacy intent without lists: delegates.profileImagePath|hrA2",
  "legacy intent without lists: delegates.profileImagePath|accA2",
]);

// Storage WIDER than Firestore: none left. TAS-447 closed the accountant /
// branches marketing read of a pending request's folder (TAS-338 review) and
// TAS-434 the delegate-token "supervisor" read. Keep the set (and its stale
// check) so a new widening has to be listed and explained here.
const KNOWN_WIDER = new Set([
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
      // What syncDelegateFolderReaders writes (functions/src/storage_folder_readers.ts).
      await setDoc(doc(db, "storage_upload_intents/dlgT"), {companyUID: "coA",
        readOrganizationUIDs: ["o1"], readCompanyUIDs: ["coA", "coA2"], requestOrganizationUIDs: ["o1"]});
      await setDoc(doc(db, "storage_upload_intents/dlgN"),
        {readOrganizationUIDs: ["o1"], readCompanyUIDs: ["coA"], requestOrganizationUIDs: []});
      await setDoc(doc(db, "storage_upload_intents/dlgL"), {companyUID: "coA"});
      await setDoc(doc(db, "delegate_requests/reqP"), {organizationUID: "o1", companyUID: "coA",
        status: "pending", requestType: "new_delegate", supervisorUid: "someoneElse", orgCompanyCheck: "ok"});
      // App intent (write company) + what syncRequestFolderReaders adds.
      await setDoc(doc(db, "storage_upload_intents/reqP"), {companyUID: "coA",
        readOrganizationUIDs: [], readCompanyUIDs: [], requestOrganizationUIDs: ["o1"]});
      await setDoc(doc(db, "organizations/o1/companies/coA/delegates/dlgL"),
        {...base, uid: "dlgL", position: "delegate", profileImagePath: "delegate_documents/dlgL/personalPhoto_1.jpg"});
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

  // TAS-447: the read lists never grant a write (writes stay on companyUID).
  test("chain admin, chain marketing and a second company's staff cannot write or delete", async () => {
    const o = "delegate_documents/dlgT/injected.jpg";
    for (const p of ["orgAdm", "mkA2", "hrA2", "accA2"]) {
      const st = ctxFor(p).storage();
      assert.equal(await allowed(uploadBytes(ref(st, o), bytes, {contentType: "image/jpeg"})), false, `${p} upload`);
      assert.equal(await allowed(deleteObject(ref(st, FIELDS[Object.keys(FIELDS)[0]].obj))), false, `${p} delete`);
    }
  });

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
