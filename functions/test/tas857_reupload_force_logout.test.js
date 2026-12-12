// TAS-857: a supervisor's new ID card on an active copy closes the delegate's
// open sessions on every copy of the person (match only, any status).
const {test} = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {MemoryFirestore} = require("./helpers/memory_firestore");
const L = require("../lib/supervisor_delegate_doc_reupload_logic");
const {FIRESTORE_SENTINELS, forceLogoutOtherCopies} = require("../lib/force_logout_person");
const FL = require("../lib/force_logout_logic");

const PHONE = "01055550857";
const NID = "29001010800857";
const OTHER_NID = "29112120900857";
const pathOf = (org, co, id) => `organizations/${org}/companies/${co}/delegates/${id}`;
// TAS-875: the same fields the callable builds (readable reason + code).
const FIELDS = FL.forceLogoutFields({
  reason: FL.ID_CARD_CHANGED_LOGOUT_MESSAGE,
  code: FL.ID_CARD_CHANGED_LOGOUT_CODE,
  by: "sup",
}, FIRESTORE_SENTINELS);

function world(docs = {}, users = {}) {
  const db = new MemoryFirestore();
  for (const [p, data] of Object.entries(docs)) db._store.set(p, {...data});
  for (const [uid, data] of Object.entries(users)) db._store.set(`users/${uid}`, {...data});
  const auth = {getUser: async () => {
    const e = new Error("no user");
    e.code = "auth/user-not-found";
    throw e;
  }};
  return {db, deps: {db, auth}};
}
const person = (extra = {}) => ({phoneNumber: PHONE, nationalityID: NID, fullName: "مندوب وهمي 857", status: "active", ...extra});

test("reuploadClosesSessions: only an ID card side on an active copy", () => {
  assert.equal(L.reuploadClosesSessions("active", "nationalIdFront"), true);
  assert.equal(L.reuploadClosesSessions(" Active ", "nationalIdBack"), true);
  // Second side while already pending (Grok note 2): no second sign-out.
  assert.equal(L.reuploadClosesSessions("pending", "nationalIdBack"), false);
  for (const doc of ["personalPhoto", "paymentReceipt"]) {
    assert.equal(L.reuploadClosesSessions("active", doc), false, doc);
  }
  assert.equal(L.reuploadClosesSessions(undefined, "nationalIdFront"), false);
});

test("other copies: the active autoLink copy in another chain is signed out; the uploaded copy is not rewritten", async () => {
  const uploaded = pathOf("oA", "c1", "d1");
  const {db, deps} = world({
    // After the transaction: pending with the new ID card (TAS-772 (a) refuses sign-in).
    [uploaded]: person({uid: "d1", status: "pending", statusReason: "supervisor_id_reupload", requireReLogin: true}),
    [pathOf("oB", "c2", "d1")]: person({uid: "d1"}),
    [pathOf("oC", "c9", "x1")]: person({uid: "x1", nationalityID: OTHER_NID, fullName: "شخص تاني"}),
  });
  let wroteUploaded = false;
  const doc = db.doc.bind(db);
  db.doc = (p) => {
    const ref = doc(p);
    if (p === uploaded) {
      const update = ref.update.bind(ref);
      ref.update = async (d) => {
        wroteUploaded = true;
        return update(d);
      };
    }
    return ref;
  };
  const out = await forceLogoutOtherCopies(db._store.get(uploaded), uploaded, FIELDS, deps);
  assert.deepEqual(out, {updated: 1, skipped: 0, matched: true});
  assert.equal(wroteUploaded, false);
  const other = db._store.get(pathOf("oB", "c2", "d1"));
  assert.equal(other.requireReLogin, true);
  // TAS-875: old app builds show forceLogoutReason as written: text, not a code.
  assert.equal(other.forceLogoutReason, FL.ID_CARD_CHANGED_LOGOUT_MESSAGE);
  assert.equal(other.forceLogoutCode, "id_card_changed");
  assert.equal(db._store.get(pathOf("oC", "c9", "x1")).requireReLogin, undefined);
});

test("other copies: staff ids and another person's doc with the same id are untouched", async () => {
  const uploaded = pathOf("oA", "c1", "d1");
  const {db, deps} = world({
    [uploaded]: person({uid: "d1", status: "pending"}),
    [pathOf("oB", "c1", "s1")]: person({uid: "s1"}),
    [pathOf("oC", "c1", "q1")]: person({uid: "q1"}),
    [pathOf("oQ", "cQ", "q1")]: {uid: "q1", phoneNumber: "01099990857", nationalityID: OTHER_NID,
      fullName: "شخص تاني", status: "active"},
  }, {s1: {role: "hr"}});
  const out = await forceLogoutOtherCopies(db._store.get(uploaded), uploaded, FIELDS, deps);
  assert.deepEqual(out, {updated: 0, skipped: 0, matched: true});
  for (const p of [pathOf("oB", "c1", "s1"), pathOf("oC", "c1", "q1"), pathOf("oQ", "cQ", "q1")]) {
    assert.equal(db._store.get(p).requireReLogin, undefined, p);
  }
});

test("other copies: the uploaded copy has no national ID: nothing else is written", async () => {
  const uploaded = pathOf("oA", "c1", "d1");
  const {db, deps} = world({
    [uploaded]: person({uid: "d1", nationalityID: ""}),
    [pathOf("oB", "c1", "d1")]: person({uid: "d1"}),
  });
  const out = await forceLogoutOtherCopies(db._store.get(uploaded), uploaded, FIELDS, deps);
  assert.deepEqual(out, {updated: 0, skipped: 0, matched: false});
  assert.equal(db._store.get(pathOf("oB", "c1", "d1")).requireReLogin, undefined);
});

test("other copies: a failed lookup throws (the callable catches it, best-effort)", async () => {
  const uploaded = pathOf("oA", "c1", "d1");
  const {db, deps} = world({[uploaded]: person({uid: "d1"})});
  db.collectionGroup = () => ({where: () => ({get: async () => {
    throw new Error("unavailable");
  }})});
  db.collection = () => {
    throw new Error("unavailable");
  };
  await assert.rejects(forceLogoutOtherCopies(db._store.get(uploaded), uploaded, FIELDS, deps));
});

test("callable: the uploaded copy is stamped inside the transaction; the others after, best-effort, no PII in logs", () => {
  const src = fs.readFileSync(path.join(__dirname, "../src/supervisor_delegate_doc_reupload.ts"), "utf8");
  const tx = src.slice(src.indexOf("db.runTransaction"), src.indexOf("const opened = txOut.opened"));
  assert.match(tx, /reuploadClosesSessions\(cur\.status, docType\)/);
  assert.match(tx, /\.\.\.\(closes \? \{\.\.\.logoutFields\} : \{\}\)/);
  const after = src.slice(src.indexOf("const opened = txOut.opened"));
  assert.match(after, /try \{\s*const out = await forceLogoutOtherCopies\(txOut\.person, delegateRef\.path, logoutFields\)/);
  const logs = after.slice(0, after.indexOf("if (docType === \"personalPhoto\")"));
  for (const pii of ["phone", "nationalId", "nationalityID", "fullName"]) {
    assert.ok(!logs.includes(pii), pii);
  }
});

// ─── TAS-875: readable reason + forceLogoutCode ──────────────────────────
const fakeSentinels = {serverTimestamp: () => "ts", deleteField: () => "DEL"};

test("TAS-875 forceLogoutFields: the reason is readable text and the code goes to forceLogoutCode", () => {
  const f = FL.forceLogoutFields({
    reason: FL.ID_CARD_CHANGED_LOGOUT_MESSAGE, code: FL.ID_CARD_CHANGED_LOGOUT_CODE, by: "sup",
  }, fakeSentinels);
  assert.deepEqual(f, {
    requireReLogin: true,
    forceLogoutAt: "ts",
    forceLogoutReason: FL.ID_CARD_CHANGED_LOGOUT_MESSAGE,
    forceLogoutCode: "id_card_changed",
    forceLogoutBy: "sup",
  });
  // Never a code-shaped reason (what the app showed raw in TAS-875).
  assert.doesNotMatch(f.forceLogoutReason, /^[a-z0-9]+(_[a-z0-9]+)+$/);
  assert.match(f.forceLogoutReason, /بطاقتك اتغيرت/);
});

test("TAS-875 forceLogoutFields: a sign-out without a code deletes the old forceLogoutCode", () => {
  const f = FL.forceLogoutFields({reason: "سبب الأدمن", by: "sa"}, fakeSentinels);
  assert.equal(f.forceLogoutCode, "DEL");
  assert.equal(f.forceLogoutReason, "سبب الأدمن");
});

test("TAS-875 reLoginClearFields: the sign-in clear removes forceLogoutCode too", () => {
  assert.deepEqual(FL.reLoginClearFields(fakeSentinels), {
    requireReLogin: false, reLoginCompletedAt: "ts", forceLogoutCode: "DEL",
  });
});

test("TAS-875 callable source: the reupload builds its fields with the shared helper (text + code)", () => {
  const src = fs.readFileSync(path.join(__dirname, "../src/supervisor_delegate_doc_reupload.ts"), "utf8");
  assert.match(src, /forceLogoutFields\(\{\s*reason: ID_CARD_CHANGED_LOGOUT_MESSAGE,\s*code: ID_CARD_CHANGED_LOGOUT_CODE,/);
  assert.doesNotMatch(src, /forceLogoutReason:/);
});
