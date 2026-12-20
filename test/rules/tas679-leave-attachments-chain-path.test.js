/**
 * TAS-679: leave attachments under the chain:
 *   organizations/{org}/companies/{co}/leave_attachments/{uid}/{file}
 *
 * A delegate whose claims were trimmed (TAS-674: only the primary
 * orgId/companyId) got 403 on tashil-dev for a leave attachment in a
 * non-primary company, because the old path's rule reads
 * delegate_memberships from Storage. The new path names the chain, so the
 * delegate doc under that chain proves the company (one get(), the
 * permission photos way). No delegate_memberships doc is seeded here: the
 * new path must not need it.
 *
 * TAS-1019: with full claims (companyIds lists the other company) the hold
 * is checked on the delegate doc of the path's company, and no request
 * needs more than the two Firestore reads Storage allows (checked on the
 * rules text below, because the emulator does not enforce the limit).
 *
 * Fake data only (seed-fake-tas679-*). Run: npm run test:rules:tas679
 */
"use strict";
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const assert = require("node:assert");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {doc, setDoc} = require("firebase/firestore");
const {ref, uploadBytes, getBytes, deleteObject} = require("firebase/storage");

const FS_RULES = readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8");
const ST_RULES = readFileSync(resolve(__dirname, "../../storage.rules"), "utf8");

function splitHost(envName, fallback) {
  const raw = process.env[envName] || fallback;
  const [host, port] = raw.split(":");
  return {host, port: Number(port)};
}

const P = "seed-fake-tas679";
const O0 = `${P}-org0`; // primary chain
const C0 = `${P}-co0`;
const C2 = `${P}-co2`; // a second company in the primary chain (TAS-1019)
const O1 = `${P}-org1`; // non-primary chain (not in the claims)
const C1 = `${P}-co1`;
const O9 = `${P}-org9`; // a chain the delegate is not in
const C9 = `${P}-co9`;
const DA = `${P}-del-a`;
const DB = `${P}-del-b`;
const DH = `${P}-del-held-primary`;
const DH1 = `${P}-del-held-other`;
const DX = `${P}-del-x`;
const DF = `${P}-del-full`;
const DFH1 = `${P}-del-full-held-other`;
const DFH0 = `${P}-del-full-held-primary`;

const CUSTOM = {firebase: {sign_in_provider: "custom"}};
const compact = (id) => ({
  ...CUSTOM, role: "delegate", delegateId: id, delegateIds: [id], orgId: O0, companyId: C0,
});
// TAS-1019: claims that still list every company and chain.
const full = (id) => ({...compact(id), companyIds: [C0, C1, C2], orgIds: [O0, O1]});
const DELEGATES = {
  FULL: {uid: DF, claims: full(DF)},
  FULL_HELD_OTHER: {uid: DFH1, claims: full(DFH1)},
  FULL_HELD_PRIMARY: {uid: DFH0, claims: full(DFH0)},
  A: {uid: DA, claims: compact(DA)},
  B: {uid: DB, claims: compact(DB)},
  HELD_PRIMARY: {uid: DH, claims: compact(DH)},
  HELD_OTHER: {uid: DH1, claims: compact(DH1)},
  X: {uid: DX, claims: compact(DX)},
};
const STAFF = {
  "hr-c1": {role: "hr", companyUID: C1, organizationUID: O1},
  "sup-c1": {role: "supervisor", companyUID: C1, organizationUID: O1},
  "cadmin-c1": {role: "company_admin", companyUID: C1, organizationUID: O1},
  "orgadmin-o1": {role: "organization_admin", organizationUID: O1},
  "sa": {role: "super_admin"},
  "acc-c1": {role: "accountant", companyUID: C1, organizationUID: O1},
  "mkt-c1": {role: "marketing", companyUID: C1, organizationUID: O1},
  "bm-c1": {role: "branches_marketing", companyUID: C1, organizationUID: O1},
  "hr-c9": {role: "hr", companyUID: C9, organizationUID: O9},
};

const bytes = Uint8Array.from(Buffer.from("tas679 fixture\n"));
const IMG = {contentType: "image/jpeg"};
const PDF = {contentType: "application/pdf"};
const newPath = (org, co, uid, file = "1_leave.jpg") =>
  `organizations/${org}/companies/${co}/leave_attachments/${uid}/${file}`;

describe("TAS-679: leave attachments under the chain", () => {
  let env;
  const dst = (who) => env.authenticatedContext(DELEGATES[who].uid, DELEGATES[who].claims).storage();
  const sst = (uid) => env.authenticatedContext(uid).storage();

  before(async () => {
    const fsHost = splitHost("FIRESTORE_EMULATOR_HOST", "127.0.0.1:8080");
    const stHost = splitHost("FIREBASE_STORAGE_EMULATOR_HOST", "127.0.0.1:9199");
    env = await initializeTestEnvironment({
      projectId: process.env.GCLOUD_PROJECT || "demo-tas679",
      firestore: {host: fsHost.host, port: fsHost.port, rules: FS_RULES},
      storage: {host: stHost.host, port: stHost.port, rules: ST_RULES},
    });
    await env.clearFirestore();
    await env.clearStorage();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      for (const [o, c] of [[O0, C0], [O0, C2], [O1, C1], [O9, C9]]) {
        await setDoc(doc(db, `organizations/${o}`), {name: o, fake: true});
        await setDoc(doc(db, `organizations/${o}/companies/${c}`), {name: c, fake: true});
      }
      const del = (o, c, id, extra = {}) => setDoc(doc(db, `organizations/${o}/companies/${c}/delegates/${id}`), {
        uid: id, role: "delegate", organizationUID: o, companyUID: c, status: "active", fake: true, ...extra,
      });
      for (const id of [DA, DB]) {
        await del(O0, C0, id);
        await del(O1, C1, id);
      }
      await del(O0, C0, DH, {status: "suspended"});
      await del(O1, C1, DH, {status: "active"});
      await del(O0, C0, DH1);
      await del(O1, C1, DH1, {holds: {subscription: true}});
      await del(O0, C0, DX);
      for (const [o, c] of [[O0, C0], [O0, C2], [O1, C1]]) await del(o, c, DF);
      await del(O0, C0, DFH1);
      await del(O0, C2, DFH1, {status: "suspended"});
      await del(O1, C1, DFH1, {holds: {subscription: true}});
      await del(O0, C0, DFH0, {status: "suspended"});
      await del(O0, C2, DFH0);
      await del(O1, C1, DFH0);
      // TAS-719 case: the other chain holds the delegate under another id.
      await del(O1, C1, `${DX}-other-id`);
      for (const [uid, u] of Object.entries(STAFF)) {
        await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
      }
    });
    await env.withSecurityRulesDisabled(async (ctx) => {
      await uploadBytes(ref(ctx.storage(), newPath(O1, C1, DA, "seeded.jpg")), bytes, IMG);
      await uploadBytes(ref(ctx.storage(), newPath(O1, C1, DB, "seeded.jpg")), bytes, IMG);
    });
  });

  after(async () => {
    if (env) await env.cleanup();
  });

  describe("delegate with trimmed claims (primary o0/c0)", () => {
    test("non-primary company: upload allowed (the bug), no delegate_memberships needed", () =>
      assertSucceeds(uploadBytes(ref(dst("A"), newPath(O1, C1, DA)), bytes, IMG)));
    test("non-primary company: a PDF is allowed too", () =>
      assertSucceeds(uploadBytes(ref(dst("A"), newPath(O1, C1, DA, "2_scan.pdf")), bytes, PDF)));
    test("primary company: upload allowed", () =>
      assertSucceeds(uploadBytes(ref(dst("A"), newPath(O0, C0, DA)), bytes, IMG)));
    test("a company it is not in: denied", () =>
      assertFails(uploadBytes(ref(dst("A"), newPath(O9, C9, DA)), bytes, IMG)));
    test("made-up chain with a non-primary company: denied", () =>
      assertFails(uploadBytes(ref(dst("A"), newPath(`${P}-fake-org`, C1, DA)), bytes, IMG)));
    test("made-up chain with the primary company: denied (orgId must be the token's)", () =>
      assertFails(uploadBytes(ref(dst("A"), newPath(`${P}-fake-org`, C0, DA)), bytes, IMG)));
    test("a colleague's folder: denied", () =>
      assertFails(uploadBytes(ref(dst("A"), newPath(O1, C1, DB)), bytes, IMG)));
    test("own file: read allowed (getDownloadURL / LegacyStorageUrls)", () =>
      assertSucceeds(getBytes(ref(dst("A"), newPath(O1, C1, DA, "seeded.jpg")))));
    test("a colleague's file: read denied", () =>
      assertFails(getBytes(ref(dst("A"), newPath(O1, C1, DB, "seeded.jpg")))));
    test("own file: delete allowed with the write condition", async () => {
      await assertSucceeds(uploadBytes(ref(dst("A"), newPath(O1, C1, DA, "del.jpg")), bytes, IMG));
      await assertSucceeds(deleteObject(ref(dst("A"), newPath(O1, C1, DA, "del.jpg"))));
    });
    test("old path in the non-primary company without delegate_memberships: still denied (old app versions)", () =>
      assertFails(uploadBytes(ref(dst("A"), `leave_attachments/${C1}/${DA}/old.jpg`), bytes, IMG)));
  });

  describe("held delegates and the other-id case", () => {
    test("suspended in the primary company: primary upload denied", () =>
      assertFails(uploadBytes(ref(dst("HELD_PRIMARY"), newPath(O0, C0, DH)), bytes, IMG)));
    test("holds in the non-primary company: non-primary upload denied", () =>
      assertFails(uploadBytes(ref(dst("HELD_OTHER"), newPath(O1, C1, DH1)), bytes, IMG)));
    test("doc in the other chain under another id: denied (known, TAS-719)", () =>
      assertFails(uploadBytes(ref(dst("X"), newPath(O1, C1, DX)), bytes, IMG)));
  });

  describe("TAS-1019: full claims (companyIds lists the non-primary company)", () => {
    test("active in both: non-primary upload allowed", () =>
      assertSucceeds(uploadBytes(ref(dst("FULL"), newPath(O1, C1, DF)), bytes, IMG)));
    test("active in both: primary upload allowed", () =>
      assertSucceeds(uploadBytes(ref(dst("FULL"), newPath(O0, C0, DF)), bytes, IMG)));
    test("made-up chain with the listed company: denied", () =>
      assertFails(uploadBytes(ref(dst("FULL"), newPath(`${P}-fake-org`, C1, DF)), bytes, IMG)));
    test("active in both: another company of the primary chain allowed", () =>
      assertSucceeds(uploadBytes(ref(dst("FULL"), newPath(O0, C2, DF)), bytes, IMG)));
    test("suspended in another company of the primary chain, active in the primary: upload there denied (the bug)", () =>
      assertFails(uploadBytes(ref(dst("FULL_HELD_OTHER"), newPath(O0, C2, DFH1)), bytes, IMG)));
    test("suspended in another company of the primary chain: delete there denied too", () =>
      assertFails(deleteObject(ref(dst("FULL_HELD_OTHER"), newPath(O0, C2, DFH1, "none.jpg")))));
    test("holds in the listed company of another chain: upload there denied", () =>
      assertFails(uploadBytes(ref(dst("FULL_HELD_OTHER"), newPath(O1, C1, DFH1)), bytes, IMG)));
    test("suspended in the non-primary company: primary upload still allowed", () =>
      assertSucceeds(uploadBytes(ref(dst("FULL_HELD_OTHER"), newPath(O0, C0, DFH1)), bytes, IMG)));
    test("suspended in the primary, active in the non-primary: non-primary upload allowed", () =>
      assertSucceeds(uploadBytes(ref(dst("FULL_HELD_PRIMARY"), newPath(O1, C1, DFH0)), bytes, IMG)));
    test("suspended in the primary, active in another company of its chain: upload there allowed", () =>
      assertSucceeds(uploadBytes(ref(dst("FULL_HELD_PRIMARY"), newPath(O0, C2, DFH0)), bytes, IMG)));
    test("suspended in the primary: primary upload denied", () =>
      assertFails(uploadBytes(ref(dst("FULL_HELD_PRIMARY"), newPath(O0, C0, DFH0)), bytes, IMG)));
  });

  describe("staff", () => {
    for (const uid of ["acc-c1", "mkt-c1", "bm-c1"]) {
      test(`${uid}: create denied`, () =>
        assertFails(uploadBytes(ref(sst(uid), newPath(O1, C1, DA, `${uid}.jpg`)), bytes, IMG)));
      test(`${uid}: delete denied`, () =>
        assertFails(deleteObject(ref(sst(uid), newPath(O1, C1, DA, "seeded.jpg")))));
      test(`${uid}: read allowed`, () =>
        assertSucceeds(getBytes(ref(sst(uid), newPath(O1, C1, DA, "seeded.jpg")))));
    }
    for (const uid of ["hr-c1", "sup-c1", "cadmin-c1", "orgadmin-o1", "sa"]) {
      test(`${uid}: read allowed`, () =>
        assertSucceeds(getBytes(ref(sst(uid), newPath(O1, C1, DA, "seeded.jpg")))));
    }
    test("hr-c1: create allowed (same staff set as the old path)", () =>
      assertSucceeds(uploadBytes(ref(sst("hr-c1"), newPath(O1, C1, DA, "hr.jpg")), bytes, IMG)));
    test("hr of another company: read denied", () =>
      assertFails(getBytes(ref(sst("hr-c9"), newPath(O1, C1, DA, "seeded.jpg")))));
  });
});

// TAS-1019: Storage rules allow two Firestore reads per request (exists() and
// get() count apart) and the emulator does not enforce it. Count the worst
// case of leaveChainDelegateWrite on the rules text: functions are expanded,
// `a ? b : c` costs a + max(b, c), everything else is summed.
function ruleFunctions(src) {
  const fns = {};
  const re = /function\s+(\w+)\s*\(([^)]*)\)\s*\{/g;
  let m;
  while ((m = re.exec(src))) {
    let depth = 1;
    let i = re.lastIndex;
    while (depth > 0) {
      if (src[i] === "{") depth++;
      else if (src[i] === "}") depth--;
      i++;
    }
    fns[m[1]] = src.slice(re.lastIndex, i - 1).replace(/\/\/.*$/gm, "");
  }
  return fns;
}

function topLevelTernary(expr) {
  let depth = 0;
  let q = -1;
  let nested = 0;
  for (let i = 0; i < expr.length; i++) {
    const ch = expr[i];
    if ("([{".includes(ch)) depth++;
    else if (")]}".includes(ch)) depth--;
    else if (depth === 0 && ch === "?") {
      if (q < 0) q = i;
      else nested++;
    } else if (depth === 0 && ch === ":" && q >= 0) {
      if (nested === 0) return [expr.slice(0, q), expr.slice(q + 1, i), expr.slice(i + 1)];
      nested--;
    }
  }
  return null;
}

function closingParen(expr, open) {
  let depth = 0;
  for (let i = open; i < expr.length; i++) {
    if (expr[i] === "(") depth++;
    else if (expr[i] === ")" && --depth === 0) return i;
  }
  throw new Error(`unbalanced: ${expr}`);
}

function worstReads(expr, fns, seen = []) {
  const t = topLevelTernary(expr);
  if (t) {
    return worstReads(t[0], fns, seen)
      + Math.max(worstReads(t[1], fns, seen), worstReads(t[2], fns, seen));
  }
  let total = 0;
  for (let i = 0; i < expr.length; i++) {
    if (expr[i] !== "(") continue;
    const end = closingParen(expr, i);
    const inner = expr.slice(i + 1, end);
    const name = (expr.slice(0, i).match(/([\w.]+)\s*$/) || [])[1];
    if (name === "firestore.get" || name === "firestore.exists") {
      total += 1;
    } else if (name && fns[name] && !seen.includes(name)) {
      total += worstReads(fns[name].replace(/\breturn\b|;/g, " "), fns, [...seen, name]);
    }
    // Arguments and plain groups are expressions of their own.
    total += worstReads(inner, fns, seen);
    i = end;
  }
  return total;
}

describe("TAS-1019: Firestore reads per request (Storage allows 2)", () => {
  const fns = ruleFunctions(ST_RULES);
  test("callerDelegateMayWriteStorage alone needs two (exists + get)", () => {
    assert.strictEqual(worstReads(fns.callerDelegateMayWriteStorage, fns), 2);
  });
  test("delegateTokenWritesInChainDoc alone needs one", () => {
    assert.strictEqual(worstReads(fns.delegateTokenWritesInChainDoc, fns), 1);
  });
  test("leaveChainDelegateWrite never needs more than two", () => {
    assert.ok(fns.leaveChainDelegateWrite, "leaveChainDelegateWrite is in storage.rules");
    const n = worstReads(fns.leaveChainDelegateWrite, fns);
    assert.ok(n <= 2, `worst case is ${n} Firestore reads`);
  });
});
