// TAS-807: the person-wide forced sign-out (forceLogoutDelegatePerson), the
// shared person match, and the requireReLogin clear in delegateLoginV2.
// The real queries run against the in-memory Firestore helper. Fake data only.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {MemoryFirestore} = require("./helpers/memory_firestore");
const {matchDelegatePerson, matchDelegatePersonDocs} = require("../lib/delegate_person_match");
const {clearReLoginFlags, handleForceLogoutDelegatePerson} = require("../lib/force_logout_person");
const L = require("../lib/force_logout_logic");

const PHONE = "01055550807";
const NID = "29001010800807";
const OTHER_NID = "29112120900999";
const SUPER = "seed-fake-tas807-super";

const pathOf = (org, co, id) => `organizations/${org}/companies/${co}/delegates/${id}`;

function world(docs = {}, users = {}) {
  const db = new MemoryFirestore();
  for (const [p, data] of Object.entries(docs)) db._store.set(p, {...data});
  for (const [uid, data] of Object.entries(users)) db._store.set(`users/${uid}`, {...data});
  const auth = {
    getUser: async (uid) => {
      const e = new Error("no user");
      e.code = "auth/user-not-found";
      void uid;
      throw e;
    },
  };
  return {db, auth, deps: {db, auth}};
}

const person = (extra = {}) => ({
  phoneNumber: PHONE, nationalityID: NID, fullName: "مندوب وهمي 807", status: "active", ...extra,
});

/** Captures console output while [fn] runs. */
async function captureLogs(fn) {
  const lines = [];
  const saved = {error: console.error, warn: console.warn, log: console.log};
  for (const k of Object.keys(saved)) console[k] = (...args) => lines.push(JSON.stringify(args));
  try {
    return {result: await fn(), lines};
  } finally {
    Object.assign(console, saved);
  }
}

// ─── Shared person match ──────────────────────────────────────────────────

test("matchDelegatePerson: every copy of the person across chains, by phone AND national ID", async () => {
  const {deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1"}),
    [pathOf("oB", "c1", "d1")]: person({uid: "d1"}),
    // Same phone, another person's national ID (TAS-435).
    [pathOf("oC", "c9", "x1")]: person({uid: "x1", nationalityID: OTHER_NID, fullName: "شخص تاني"}),
  });
  const match = await matchDelegatePerson({phone: PHONE, nationalId: NID}, {}, deps);
  assert.equal(match.outcome, "ok");
  assert.deepEqual(match.profiles.map((p) => p.path).sort(), [pathOf("oA", "c1", "d1"), pathOf("oB", "c1", "d1")]);
});

test("matchDelegatePerson: a primary id that is a staff account is refused (TAS-22)", async () => {
  const {deps} = world({[pathOf("oA", "c1", "d1")]: person({uid: "d1"})}, {d1: {role: "hr"}});
  const match = await matchDelegatePerson({phone: PHONE, nationalId: NID}, {}, deps);
  assert.equal(match.outcome, "staff");
});

test("delegateLoginV2 uses the shared match (no copy of the lookup left in delegate_login.ts)", () => {
  const src = fs.readFileSync(path.join(__dirname, "../src/delegate_login.ts"), "utf8");
  assert.match(src, /await matchDelegatePerson\(validated/);
  for (const gone of ["async function findCandidates(", "async function collidingIdsFor(",
    "async function isStaffAccount(", "async function queryDelegates("]) {
    assert.ok(!src.includes(gone), gone);
  }
});

// ─── delegateLoginV2: requireReLogin clear ───────────────────────────────

test("reLoginClearPaths: only the docs that carry requireReLogin == true", () => {
  const paths = L.reLoginClearPaths([
    {id: "d1", path: "a", requireReLogin: true},
    {id: "d1", path: "b", requireReLogin: false},
    {id: "d1", path: "c"},
    {id: "d1", path: "a", requireReLogin: true},
  ]);
  assert.deepEqual(paths, ["a"]);
});

test("clear: every flagged copy of the person is cleared with reLoginCompletedAt; the rest untouched", async () => {
  const flagged = {requireReLogin: true, forceLogoutAt: new Date(2026, 11, 1)};
  const {db, deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1", ...flagged}),
    [pathOf("oB", "c1", "d1")]: person({uid: "d1", ...flagged}),
    [pathOf("oD", "c1", "d1")]: person({uid: "d1"}),
  });
  const match = await matchDelegatePerson({phone: PHONE, nationalId: NID}, {}, deps);
  const out = await clearReLoginFlags(match.profiles, db);
  assert.deepEqual(out, {cleared: 2, skipped: 0, failed: 0});
  for (const org of ["oA", "oB"]) {
    const d = db._store.get(pathOf(org, "c1", "d1"));
    assert.equal(d.requireReLogin, false);
    assert.ok(d.reLoginCompletedAt, "reLoginCompletedAt");
  }
  const plain = db._store.get(pathOf("oD", "c1", "d1"));
  assert.equal(plain.requireReLogin, undefined);
  assert.equal(plain.reLoginCompletedAt, undefined);
});

test("TAS-875 clear: the sign-in also deletes forceLogoutCode on the flagged copies", async () => {
  const flagged = {requireReLogin: true, forceLogoutAt: new Date(2026, 11, 1), forceLogoutCode: "id_card_changed"};
  const {db, deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1", ...flagged}),
    [pathOf("oB", "c1", "d1")]: person({uid: "d1", ...flagged}),
  });
  const match = await matchDelegatePerson({phone: PHONE, nationalId: NID}, {}, deps);
  await clearReLoginFlags(match.profiles, db);
  for (const org of ["oA", "oB"]) {
    const d = db._store.get(pathOf(org, "c1", "d1"));
    assert.equal(d.requireReLogin, false);
    assert.equal("forceLogoutCode" in d, false, org);
  }
});

test("clear: a normal sign-in with no flag writes nothing (Grok note 1)", async () => {
  const {db, deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1"}),
    [pathOf("oB", "c1", "d1")]: person({uid: "d1", requireReLogin: false}),
  });
  const match = await matchDelegatePerson({phone: PHONE, nationalId: NID}, {}, deps);
  let writes = 0;
  const spy = {doc: (p) => ({update: async (d) => {
    writes += 1;
    return db.doc(p).update(d);
  }})};
  assert.deepEqual(await clearReLoginFlags(match.profiles, spy), {cleared: 0, skipped: 0, failed: 0});
  assert.equal(writes, 0);
});

test("clear: another person's doc with the same id (collision) is never touched", async () => {
  const flagged = {requireReLogin: true};
  const {db, deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1", createdAt: 1, ...flagged}),
    [pathOf("oB", "c1", "d2")]: person({uid: "d2", createdAt: 2, ...flagged}),
    // Someone else holds id d2 in another chain.
    [pathOf("oQ", "cQ", "d2")]: {uid: "d2", phoneNumber: "01099990807", nationalityID: OTHER_NID,
      fullName: "شخص تاني", status: "active", ...flagged},
  });
  const match = await matchDelegatePerson({phone: PHONE, nationalId: NID}, {}, deps);
  assert.equal(match.outcome, "ok");
  assert.deepEqual(match.colliding, ["d2"]);
  await clearReLoginFlags(match.profiles, db);
  assert.equal(db._store.get(pathOf("oA", "c1", "d1")).requireReLogin, false);
  assert.equal(db._store.get(pathOf("oQ", "cQ", "d2")).requireReLogin, true);
});

test("clear: a copy deleted meanwhile is skipped, not re-created", async () => {
  const {db, deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1", requireReLogin: true}),
    [pathOf("oB", "c1", "d1")]: person({uid: "d1", requireReLogin: true}),
  });
  const match = await matchDelegatePerson({phone: PHONE, nationalId: NID}, {}, deps);
  db._store.delete(pathOf("oB", "c1", "d1"));
  const {result} = await captureLogs(() => clearReLoginFlags(match.profiles, db));
  assert.deepEqual(result, {cleared: 1, skipped: 1, failed: 0});
  assert.equal(db._store.has(pathOf("oB", "c1", "d1")), false);
});

test("clear: a failed write never throws (the sign-in goes on) and the log has no phone or national ID", async () => {
  const profiles = [
    {id: "d1", path: pathOf("oA", "c1", "d1"), requireReLogin: true, phone: PHONE},
    {id: "d1", path: pathOf("oB", "c1", "d1"), requireReLogin: true, phone: PHONE},
  ];
  const failing = {doc: () => ({update: async () => {
    const e = new Error(`UNAVAILABLE ${PHONE} ${NID}`);
    e.code = 14;
    throw e;
  }})};
  const {result, lines} = await captureLogs(() => clearReLoginFlags(profiles, failing));
  assert.deepEqual(result, {cleared: 0, skipped: 0, failed: 2});
  assert.equal(lines.length, 2);
  for (const line of lines) {
    assert.match(line, /re-login clear failed/);
    assert.match(line, /"delegateId":"d1"/);
    assert.doesNotMatch(line, new RegExp(`${PHONE}|${NID}|1055550807`));
  }
  // Even a db that throws synchronously cannot break the sign-in.
  const broken = {doc: () => {
    throw new Error(PHONE);
  }};
  const again = await captureLogs(() => clearReLoginFlags(profiles, broken));
  assert.equal(again.result.cleared, 0);
  for (const line of again.lines) assert.doesNotMatch(line, new RegExp(PHONE));
});

test("delegateLoginV2: the clear runs after createCustomToken (a failed token clears nothing), on the person's copies", () => {
  const src = fs.readFileSync(path.join(__dirname, "../src/delegate_login.ts"), "utf8");
  const token = src.indexOf("await admin.auth().createCustomToken(uid, claims);");
  const clear = src.indexOf("await clearReLoginFlags(personCopies(candidates));");
  assert.ok(token > 0 && clear > token, "clear after the token");
  // Called once, and nothing between the token and the clear can swallow a
  // token failure.
  assert.equal(src.split("clearReLoginFlags(").length - 1, 1);
  assert.doesNotMatch(src.slice(token, clear), /catch/);
  // Never on raw candidates: only the person's own copies (same set as the stamp).
  assert.doesNotMatch(src, /clearReLoginFlags\(candidates/);
});

test("personCopies: the same copies the forced sign-out stamps (any status), never another person's", () => {
  const c = (extra) => ({id: "d1", status: "active", companyId: "c", orgId: "o", createdAtMillis: null,
    nationalIdMatches: true, ...extra});
  const out = L.personCopies([
    c({path: "a"}),
    c({path: "b", status: "suspended"}),
    c({path: "c", status: "pending"}),
    c({path: "d", status: "deleted"}),
    c({path: "e", nationalIdMatches: false}),
    c({path: "f", phoneMatchesLogin: false}),
    c({path: "g", hasIdentity: false}),
  ]);
  assert.deepEqual(out.map((x) => x.path), ["a", "b", "c"]);
});

// ─── forceLogoutDelegatePerson ───────────────────────────────────────────

const superUser = {[SUPER]: {role: "super_admin"}};
const ctx = (uid = SUPER) => ({auth: {uid, token: {firebase: {sign_in_provider: "password"}}}});
const call = (deps, data, c = ctx()) => handleForceLogoutDelegatePerson(data, c, deps);
const target = {orgId: "oA", compId: "c1", delegateId: "d1"};

async function rejects(p, code, reason) {
  await assert.rejects(p, (e) => {
    assert.equal(e.code, code);
    assert.equal(e.details && e.details.reason, reason);
    return true;
  });
}

test("callable: the super admin signs the person out of every chain", async () => {
  const {db, deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1"}),
    [pathOf("oB", "c2", "d1")]: person({uid: "d1"}),
  }, superUser);
  const res = await call(deps, {...target, reason: "سبب وهمي"});
  assert.deepEqual(res, {updated: 2, skipped: 0, matched: true});
  for (const p of [pathOf("oA", "c1", "d1"), pathOf("oB", "c2", "d1")]) {
    const d = db._store.get(p);
    assert.equal(d.requireReLogin, true);
    assert.ok(d.forceLogoutAt, "forceLogoutAt");
    assert.equal(d.forceLogoutReason, "سبب وهمي");
    assert.equal(d.forceLogoutBy, SUPER);
  }
});

test("TAS-875 callable: an admin sign-out deletes an old id_card_changed code on every copy", async () => {
  const old = {requireReLogin: true, forceLogoutCode: "id_card_changed", forceLogoutReason: "بطاقتك اتغيرت"};
  const {db, deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1", ...old}),
    [pathOf("oB", "c2", "d1")]: person({uid: "d1", ...old}),
  }, superUser);
  await call(deps, {...target, reason: "سبب الأدمن الجديد"});
  for (const p of [pathOf("oA", "c1", "d1"), pathOf("oB", "c2", "d1")]) {
    const d = db._store.get(p);
    assert.equal("forceLogoutCode" in d, false, p);
    assert.equal(d.forceLogoutReason, "سبب الأدمن الجديد");
  }
});

const REFUSED_ROLES = [
  "hr", "accountant", "marketingPromotion", "marketing", "branchesMarketingManager",
  "branches_marketing_manager", "admin", "company_admin", "organization-admin",
  "technical_support", "technicalSupport", "supervisor", "delegate", "",
];
for (const role of REFUSED_ROLES) {
  test(`callable: role "${role}" is refused and nothing is written`, async () => {
    const {db, deps} = world({[pathOf("oA", "c1", "d1")]: person({uid: "d1"})}, {caller: {role}});
    await rejects(call(deps, target, ctx("caller")), "permission-denied", "not_allowed");
    assert.equal(db._store.get(pathOf("oA", "c1", "d1")).requireReLogin, undefined);
  });
}

test("callable: no users doc, an inactive super admin, anonymous and signed-out callers are refused", async () => {
  const {deps} = world({[pathOf("oA", "c1", "d1")]: person({uid: "d1"})},
    {inactive: {role: "super_admin", isActive: false}});
  await rejects(call(deps, target, ctx("nobody")), "permission-denied", "not_allowed");
  await rejects(call(deps, target, ctx("inactive")), "permission-denied", "not_allowed");
  await rejects(call(deps, target, {auth: null}), "unauthenticated", "sign_in_required");
  await rejects(call(deps, target, {auth: {uid: SUPER, token: {firebase: {sign_in_provider: "anonymous"}}}}),
    "unauthenticated", "sign_in_required");
});

test("callable: a delegate id that is not under orgId / compId is refused; bad input too", async () => {
  const {deps} = world({[pathOf("oA", "c1", "d1")]: person({uid: "d1"})}, superUser);
  await rejects(call(deps, {...target, compId: "c-other"}), "not-found", "delegate_not_found");
  await rejects(call(deps, {...target, delegateId: "nope"}), "not-found", "delegate_not_found");
  await rejects(call(deps, {...target, delegateId: "a/b"}), "invalid-argument", "invalid_target");
  await rejects(call(deps, {orgId: "oA"}), "invalid-argument", "invalid_target");
});

test("callable: same phone, another national ID (TAS-435): the other person is untouched", async () => {
  const {db, deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1"}),
    [pathOf("oB", "c1", "x1")]: person({uid: "x1", nationalityID: OTHER_NID, fullName: "شخص تاني"}),
  }, superUser);
  assert.deepEqual(await call(deps, target), {updated: 1, skipped: 0, matched: true});
  assert.equal(db._store.get(pathOf("oB", "c1", "x1")).requireReLogin, undefined);
});

test("callable: another person with the same id in another chain is untouched (TAS-541)", async () => {
  const {db, deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1"}),
    [pathOf("oQ", "cQ", "d1")]: {uid: "d1", phoneNumber: "01099990807", nationalityID: OTHER_NID,
      fullName: "شخص تاني", status: "active"},
  }, superUser);
  const res = await call(deps, target);
  // The admin's id collides, so the match drops it and only the admin's doc is stamped.
  assert.deepEqual(res, {updated: 1, skipped: 0, matched: false, notMatchedReason: "not_matched"});
  assert.equal(db._store.get(pathOf("oA", "c1", "d1")).requireReLogin, true);
  assert.equal(db._store.get(pathOf("oQ", "cQ", "d1")).requireReLogin, undefined);
});

test("callable: no national ID on the admin's doc: that doc only, matched false", async () => {
  const {db, deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1", nationalityID: ""}),
    [pathOf("oB", "c1", "d1")]: person({uid: "d1"}),
  }, superUser);
  assert.deepEqual(await call(deps, target),
    {updated: 1, skipped: 0, matched: false, notMatchedReason: "no_national_id"});
  assert.equal(db._store.get(pathOf("oA", "c1", "d1")).requireReLogin, true);
  assert.equal(db._store.get(pathOf("oB", "c1", "d1")).requireReLogin, undefined);
});

test("callable: a person whose sign-in is refused (suspended) is still signed out of every copy (TAS-857 note 1)", async () => {
  const {db, deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1", status: "suspended", statusReason: "admin_suspend"}),
    [pathOf("oB", "c1", "d1")]: person({uid: "d1"}),
  }, superUser);
  assert.deepEqual(await call(deps, target), {updated: 2, skipped: 0, matched: true});
  assert.equal(db._store.get(pathOf("oB", "c1", "d1")).requireReLogin, true);
});

test("callable: a deleted copy of the person is not stamped", async () => {
  const {db, deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1"}),
    [pathOf("oB", "c1", "d1")]: person({uid: "d1", status: "deleted"}),
  }, superUser);
  assert.deepEqual(await call(deps, target), {updated: 1, skipped: 0, matched: true});
  assert.equal(db._store.get(pathOf("oB", "c1", "d1")).requireReLogin, undefined);
});

// ─── Match only (TAS-857 Grok note 1) ───────────────────────────────────

test("matchDelegatePersonDocs: ID under review + active autoLink copy: both, whatever the sign-in decision", async () => {
  const {deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1", status: "pending", statusReason: "supervisor_id_reupload"}),
    [pathOf("oB", "c2", "d1")]: person({uid: "d1"}),
    [pathOf("oC", "c9", "x1")]: person({uid: "x1", nationalityID: OTHER_NID, fullName: "شخص تاني"}),
  });
  assert.equal((await matchDelegatePerson({phone: PHONE, nationalId: NID}, {}, deps)).outcome, "refused");
  const m = await matchDelegatePersonDocs({phone: PHONE, nationalId: NID}, deps);
  assert.deepEqual(m.profiles.map((p) => p.path).sort(), [pathOf("oA", "c1", "d1"), pathOf("oB", "c2", "d1")]);
});

test("matchDelegatePersonDocs: staff ids and ids another person holds are dropped", async () => {
  const {deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1"}),
    [pathOf("oB", "c1", "s1")]: person({uid: "s1"}),
    [pathOf("oC", "c1", "q1")]: person({uid: "q1"}),
    [pathOf("oQ", "cQ", "q1")]: {uid: "q1", phoneNumber: "01099990807", nationalityID: OTHER_NID,
      fullName: "شخص تاني", status: "active"},
  }, {s1: {role: "hr"}});
  const m = await matchDelegatePersonDocs({phone: PHONE, nationalId: NID}, deps);
  assert.deepEqual(m.profiles.map((p) => p.path), [pathOf("oA", "c1", "d1")]);
  assert.deepEqual(m.staffIds, ["s1"]);
  assert.deepEqual(m.colliding, ["q1"]);
});

test("callable: a copy deleted meanwhile is skipped, not re-created", async () => {
  const {db, deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1"}),
    [pathOf("oB", "c1", "d1")]: person({uid: "d1"}),
  }, superUser);
  const doc = db.doc.bind(db);
  db.doc = (p) => {
    const ref = doc(p);
    if (p === pathOf("oB", "c1", "d1")) {
      const update = ref.update.bind(ref);
      ref.update = async (d) => {
        db._store.delete(p);
        return update(d);
      };
    }
    return ref;
  };
  assert.deepEqual(await call(deps, target), {updated: 1, skipped: 1, matched: true});
  assert.equal(db._store.has(pathOf("oB", "c1", "d1")), false);
});

test("callable: called twice gives the same result (idempotent)", async () => {
  const {db, deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1"}),
    [pathOf("oB", "c1", "d1")]: person({uid: "d1"}),
  }, superUser);
  const first = await call(deps, target);
  const second = await call(deps, target);
  assert.deepEqual(first, second);
  assert.equal(db._store.get(pathOf("oB", "c1", "d1")).requireReLogin, true);
});

test("callable: the audit entry is server-side, with no phone and no national ID", async () => {
  const {db, deps} = world({[pathOf("oA", "c1", "d1")]: person({uid: "d1"})}, superUser);
  await call(deps, target);
  const logs = [...db._store.entries()].filter(([p]) => p.startsWith("security_audit_logs/"));
  assert.equal(logs.length, 1);
  const entry = logs[0][1];
  assert.equal(entry.actionType, L.FORCE_LOGOUT_AUDIT_ACTION);
  assert.equal(entry.delegateUid, "d1");
  assert.equal(entry.performedBy, SUPER);
  assert.equal(entry.affectedCount, 1);
  assert.equal("delegatePhone" in entry, false);
  assert.doesNotMatch(JSON.stringify(entry), new RegExp(`${PHONE}|${NID}`));
});

test("callable: a failed lookup fails the call and writes nothing (fail closed)", async () => {
  const {db, deps} = world({
    [pathOf("oA", "c1", "d1")]: person({uid: "d1"}),
    [pathOf("oB", "c1", "d1")]: person({uid: "d1"}),
  }, superUser);
  db._failQuery = (q) => {
    if (q._groupName === "delegates") {
      const e = new Error("UNAVAILABLE");
      e.code = 14;
      throw e;
    }
  };
  const {lines} = await captureLogs(() => rejects(call(deps, target), "internal", "unavailable"));
  assert.equal(db._store.get(pathOf("oA", "c1", "d1")).requireReLogin, undefined);
  for (const line of lines) assert.doesNotMatch(line, new RegExp(`${PHONE}|${NID}`));
});

test("forceLogoutTargets: the admin's doc missing from the match means that doc only", () => {
  const p = pathOf("oA", "c1", "d1");
  assert.deepEqual(L.forceLogoutTargets(p, null), {paths: [p], matched: false});
  assert.deepEqual(L.forceLogoutTargets(p, [{id: "d1", path: pathOf("oB", "c1", "d1")}]), {paths: [p], matched: false});
  assert.deepEqual(L.forceLogoutTargets(p, [{id: "d1", path: p}, {id: "d1", path: pathOf("oB", "c1", "d1")}]),
    {paths: [p, pathOf("oB", "c1", "d1")], matched: true});
});

test("index exports forceLogoutDelegatePerson from the isolated codebase", () => {
  const src = fs.readFileSync(path.join(__dirname, "../src/index.ts"), "utf8");
  assert.match(src, /export \{forceLogoutDelegatePerson\} from "\.\/force_logout_person";/);
  const fn = fs.readFileSync(path.join(__dirname, "../src/force_logout_person.ts"), "utf8");
  assert.match(fn, /from "firebase-functions\/v1"/);
});
