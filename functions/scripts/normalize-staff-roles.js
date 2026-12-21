#!/usr/bin/env node
/**
 * TAS-318: one stored spelling per role in users/{uid}.role.
 *
 *   npm run build      # loads lib/staff_claims_sync_logic
 *   node scripts/normalize-staff-roles.js --project tashil-dev               # dry-run (default, counts only)
 *   node scripts/normalize-staff-roles.js --project tashil-dev --apply       # backup, then write
 *   node scripts/normalize-staff-roles.js --project tashil-dev --revert <backup.json>
 *
 * Fake test data (users docs with fake: true or isFake: true, e.g. the
 * hr-web seed) is counted "seed-legacy" and left alone; --include-fake
 * plans and writes it too (TAS-723).
 *
 * --project is required: tashil-dev, demo-* (emulator), or the production
 * project with --allow-prod-project=practice-firebase-72df1 (dry-run
 * included). --apply on production only with the user's go.
 *
 * Rule (targetRole):
 *   staff   the claim spelling the backend already uses (canonicalStaffRole,
 *           src/staff_claims_sync_logic.ts CANON): company_admin / companyadmin /
 *           admin -> company-admin, company_supervisor -> supervisor,
 *           company_hr / company-hr / human_resources -> hr, ... So the claim a
 *           users doc asks for never changes and the claims trigger is a noop.
 *   field   delegate / promoter: trim + lower case only.
 *   unknown anything else (and non-strings): never touched, only counted.
 *
 * A staff spelling is changed only when that cannot widen access:
 *   - RULES_EQUAL: the old spelling sits in every firestore.rules list of
 *     users roles that holds the new one, and the app's parseRole reads both
 *     the same (test/normalize_staff_roles.test.js checks this against the
 *     files; notification target and invitation lists are not users roles), or
 *   - the account's Auth custom claims already are exactly the staff claims
 *     the new spelling asks for (role, orgId and companyId, compared with
 *     sameStaffClaims as the claims sync does; the backend granted them after
 *     checking a members record), and, for a
 *     company-scope target (company-admin, supervisor, hr, marketing,
 *     marketing_promotion, branches_marketing), the members doc the claims
 *     sync reads (organizations/{org}/companies/{co}/members/{uid}, else
 *     organizations/{org}/members/{uid}) says that same role. The sync gives
 *     company roles a claim from users.role with any active members doc, so
 *     the claim alone proves nothing there (Grok review, 29 Nov). Global
 *     roles never get a claim from a users doc, and organization-admin's
 *     members role is checked by the sync, so the claims are enough for them.
 *     The chain and company in the claims must match the users doc: a claim
 *     for organization-admin of chain X does not prove an "Organization Admin"
 *     users doc on chain Y, which the rules read the chain from (Grok review,
 *     7 Dec).
 * Anything else ("Tech Support", "org-admin", "Company Admin" without the claim
 * or with a members doc of another role, ...) is counted "escalation-unverified" and left for a manual check.
 *
 * Each users doc is written on its own with a lastUpdateTime precondition from
 * the read, so a role changed after the read is counted "skipped-changed" and
 * left alone. Written: role, roleBefore, roleNormalizedAt,
 * roleNormalizedBy "TAS-318". --revert puts roleBefore back only where role
 * is still what the apply wrote and roleNormalizedBy is "TAS-318".
 *
 * Read only, out of scope: organizations/.../members role spellings
 * (collectionGroup "members", counted in the dry run; the claims sync reads
 * them with canonicalStaffRole) and invitations roleToAssign ("org-admin" there
 * is intended).
 *
 * Output: counts only (no uids, emails, phones or names). The backup file
 * (paths and old roles) goes to --out (default ~/tashil-role-normalize).
 */
"use strict";

const fs = require("fs");
const os = require("os");
const path = require("path");
const {getApps, initializeApp} = require("firebase-admin/app");
const {getAuth} = require("firebase-admin/auth");
const {FieldValue, getFirestore} = require("firebase-admin/firestore");

const PROD = "practice-firebase-72df1";
const BY = "TAS-318";
const FIELD_ROLES = new Set(["delegate", "promoter"]);
/** Old spellings the rules and the app already treat exactly like their target. */
const RULES_EQUAL = new Set([
  "super_admin", "superAdmin",
  "technical-support", "technicalSupport",
  "organization_admin", "organizationAdmin",
  "company-hr", "company_hr", "human_resources",
  "company_admin", "companyadmin", "admin",
  "company_supervisor",
  "marketingPromotion",
  "branches-marketing", "branches_marketing_manager",
]);

let logic = null;
function sync() {
  if (!logic) logic = require("../lib/staff_claims_sync_logic");
  return logic;
}
function canonicalStaffRole(raw) {
  return sync().canonicalStaffRole(raw);
}

/** True when the claim alone cannot prove a change to this role (see the header). */
function needsMemberRole(to) {
  const scope = sync().roleScope(to);
  return scope === "company" || scope === "org-or-company";
}

/**
 * Where a stored role goes.
 * @param {unknown} raw
 * @return {{kind: "staff"|"field"|"unknown", to: string|null}}
 */
function targetRole(raw) {
  if (typeof raw !== "string") return {kind: "unknown", to: null};
  const staff = canonicalStaffRole(raw);
  if (staff) return {kind: "staff", to: staff};
  const field = raw.trim().toLowerCase();
  if (FIELD_ROLES.has(field)) return {kind: "field", to: field};
  return {kind: "unknown", to: null};
}

/** New value when the stored role must change, else null. */
function roleChange(raw) {
  const t = targetRole(raw);
  return t.to !== null && t.to !== raw ? t.to : null;
}

function parseArgs(argv) {
  const get = (name) => {
    const eq = argv.find((a) => a.startsWith(`${name}=`));
    if (eq) return eq.slice(name.length + 1);
    const i = argv.indexOf(name);
    return i >= 0 ? argv[i + 1] : undefined;
  };
  return {
    project: get("--project"),
    apply: argv.includes("--apply"),
    includeFake: argv.includes("--include-fake"),
    revert: get("--revert"),
    allowProd: get("--allow-prod-project"),
    out: get("--out") || path.join(os.homedir(), "tashil-role-normalize"),
    quiet: argv.includes("--quiet"),
  };
}

function checkProject(o) {
  if (!o.project) throw new Error("usage: --project <id> [--apply] [--revert <backup.json>]");
  if (o.project === PROD && o.allowProd !== PROD) {
    throw new Error(`production needs --allow-prod-project=${PROD} (and the user's go for --apply)`);
  }
  if (o.project !== PROD && o.project !== "tashil-dev" && !o.project.startsWith("demo-")) {
    throw new Error(`unknown project ${o.project}: only tashil-dev, demo-* or ${PROD}`);
  }
  if (o.apply && o.revert) throw new Error("--apply and --revert are separate runs");
}

const bump = (m, k) => { m[k] = (m[k] || 0) + 1; };
const label = (v) => (v === undefined ? "<missing>" : JSON.stringify(v));

/** Auth custom claims per uid (missing account or no claims: absent). */
async function authClaims(uids) {
  const out = new Map();
  for (let i = 0; i < uids.length; i += 100) {
    const res = await getAuth().getUsers(uids.slice(i, i + 100).map((uid) => ({uid})));
    for (const u of res.users) {
      if (u.customClaims && typeof u.customClaims === "object") out.set(u.uid, u.customClaims);
    }
  }
  return out;
}

/** The chain / company a users doc names (same fields the claims sync reads). */
function docOrg(doc) {
  return (doc && (doc.organizationUID || doc.organizationId)) || "";
}
function docCompany(doc) {
  return (doc && (doc.companyUID || doc.companyId)) || "";
}

/**
 * True when the account's claims already are what the users doc would ask for
 * with the new spelling: role, chain and company (sameStaffClaims).
 */
function claimsMatch(to, claims, doc) {
  const want = sync().claimsForRole(to, docOrg(doc), docCompany(doc)).claims;
  if (!want) return false;
  return sync().sameStaffClaims(sync().currentStaffClaims(claims), want);
}

/**
 * Role of the members doc the claims sync would read for this users doc
 * (company members first, then organization members), or undefined.
 * An inactive members doc counts as none.
 */
async function memberRole(db, uid, doc, to) {
  const want = sync().claimsForRole(to, docOrg(doc), docCompany(doc)).claims;
  if (!want) return undefined;
  for (const p of sync().membershipPaths(uid, want)) {
    const s = await db.doc(p).get();
    if (!s.exists) continue;
    const status = String(s.get("status") || "").trim().toLowerCase();
    if (status && status !== "active") continue;
    return s.get("role");
  }
  return undefined;
}

/**
 * True when changing raw -> to cannot widen access (see the header).
 * claims: the account's Auth custom claims; doc: the users doc (chain / company).
 */
function changeVerified(raw, to, claims, member, doc = {}) {
  if (targetRole(raw).kind !== "staff") return true;
  if (RULES_EQUAL.has(raw)) return true;
  if (!claimsMatch(to, claims, doc)) return false;
  return !needsMemberRole(to) || canonicalStaffRole(member) === to;
}

/**
 * TAS-723: fake test data (the hr-web seed's seedTag + fake: true, or a
 * ticket fixture's isFake: true). The seed writes old spellings on purpose,
 * to test the old read lists, so these docs are counted "seed-legacy" and
 * never written unless --include-fake is given. Real accounts never carry
 * these fields.
 * @param {Record<string, unknown>} doc
 * @return {boolean}
 */
function isFakeDoc(doc) {
  if (!doc) return false;
  return doc.fake === true || doc.isFake === true;
}

/**
 * Read users and plan the changes. Counts only in the summary.
 * claimsOf(uids) -> Map(uid -> custom claims); defaults to Auth.
 */
async function plan(db, claimsOf, memberRoleOf = memberRole, opts = {}) {
  const snap = await db.collection("users")
    .select("role", "organizationUID", "organizationId", "companyUID", "companyId",
      "fake", "isFake", "seedTag").get();
  const rows = [];
  const changes = {};
  const unknown = {};
  const unverified = {};
  const seedLegacy = {};
  let unchanged = 0;
  const pending = [];
  for (const d of snap.docs) {
    const raw = d.get("role");
    const to = roleChange(raw);
    if (to && !opts.includeFake && isFakeDoc(d.data())) {
      bump(seedLegacy, `${label(raw)} -> ${to}`);
    } else if (to) {
      pending.push({d, raw, to});
    } else if (targetRole(raw).kind === "unknown") {
      bump(unknown, label(raw));
    } else {
      unchanged++;
    }
  }
  const need = pending.filter((x) => targetRole(x.raw).kind === "staff" && !RULES_EQUAL.has(x.raw))
    .map((x) => x.d.id);
  const claims = need.length ? await claimsOf(need) : new Map();
  for (const {d, raw, to} of pending) {
    const claim = claims.get(d.id);
    const doc = d.data();
    const member = !RULES_EQUAL.has(raw) && needsMemberRole(to) && claimsMatch(to, claim, doc) ?
      await memberRoleOf(db, d.id, doc, to) : undefined;
    if (changeVerified(raw, to, claim, member, doc)) {
      rows.push({path: d.ref.path, role: raw, to, updateTime: d.updateTime});
      bump(changes, `${label(raw)} -> ${to}`);
    } else {
      bump(unverified, `${label(raw)} -> ${to}`);
    }
  }
  return {total: snap.size, rows, changes, unknown, unverified, unchanged, seedLegacy};
}

async function memberSpellings(db) {
  const snap = await db.collectionGroup("members").select("role").get();
  const m = {};
  for (const d of snap.docs) {
    const raw = d.get("role");
    const t = targetRole(raw);
    bump(m, t.to !== null && t.to !== raw ? `${label(raw)} (would be ${t.to})` : label(raw));
  }
  return {total: snap.size, spellings: m};
}

/**
 * Write each planned row on its own with the read's updateTime as precondition.
 * deps.beforeWrite(row) runs right before each write (tests use it to change
 * a doc after the read).
 */
async function applyRows(db, rows, deps = {}, done = []) {
  const FV = FieldValue;
  let skippedChanged = 0;
  for (const r of rows) {
    if (deps.beforeWrite) await deps.beforeWrite(r);
    try {
      await db.doc(r.path).update(
        {role: r.to, roleBefore: r.role, roleNormalizedAt: FV.serverTimestamp(), roleNormalizedBy: BY},
        {lastUpdateTime: r.updateTime});
      done.push(r);
    } catch (e) {
      // FAILED_PRECONDITION (9): the doc changed after the read.
      if (e && e.code === 9) {
        skippedChanged++;
        continue;
      }
      throw e;
    }
  }
  return {updated: done.length, skippedChanged, done};
}

/** Put roleBefore back where the doc still holds what the apply wrote. */
async function revertRows(db, rows) {
  const FV = FieldValue;
  let restored = 0; let conflicts = 0; let missing = 0;
  for (const r of rows) {
    const ref = db.doc(r.path);
    const res = await db.runTransaction(async (tx) => {
      const s = await tx.get(ref);
      if (!s.exists) return "missing";
      if (s.get("role") !== r.to || s.get("roleNormalizedBy") !== BY) return "conflict";
      tx.update(ref, {role: r.role, roleBefore: FV.delete(), roleNormalizedAt: FV.delete(),
        roleNormalizedBy: FV.delete()});
      return "restored";
    });
    if (res === "restored") restored++;
    else if (res === "conflict") conflicts++;
    else missing++;
  }
  return {restored, conflicts, missing};
}

async function run(argv, deps = {}) {
  const o = parseArgs(argv);
  checkProject(o);
  const log = deps.log || ((m) => { if (!o.quiet) console.log(m); });
  if (!getApps().length) initializeApp({projectId: o.project});
  const db = getFirestore();

  if (o.revert) {
    const file = JSON.parse(fs.readFileSync(o.revert, "utf8"));
    if (file.project !== o.project) throw new Error(`backup is for ${file.project}, not ${o.project}`);
    const res = await revertRows(db, file.rows);
    log(`${o.project}: reverted ${res.restored}, conflicts ${res.conflicts}, missing ${res.missing}`);
    return res;
  }

  log(`project: ${o.project}   mode: ${o.apply ? "APPLY (writes users.role)" : "DRY-RUN (read only)"}`);
  const claimsOf = deps.claimsOf || ((uids) => authClaims(uids));
  const sum = (m) => Object.values(m).reduce((a, b) => a + b, 0);
  const p = await plan(db, claimsOf, memberRole, {includeFake: o.includeFake});
  log(`users: ${p.total}   to change: ${p.rows.length}   already fine: ${p.unchanged}   unknown: ` +
    `${sum(p.unknown)}   escalation-unverified: ${sum(p.unverified)}   seed-legacy: ${sum(p.seedLegacy)}`);
  for (const [k, v] of Object.entries(p.changes).sort((a, b) => b[1] - a[1])) log(`  ${k}: ${v}`);
  for (const [k, v] of Object.entries(p.unverified).sort((a, b) => b[1] - a[1])) {
    log(`  escalation-unverified ${k}: ${v} (left as is)`);
  }
  for (const [k, v] of Object.entries(p.unknown).sort((a, b) => b[1] - a[1])) log(`  unknown ${k}: ${v}`);
  for (const [k, v] of Object.entries(p.seedLegacy).sort((a, b) => b[1] - a[1])) {
    log(`  seed-legacy ${k}: ${v} (fake test data, left as is; --include-fake to write)`);
  }
  const mem = await memberSpellings(db);
  log(`members (read only, out of scope): ${mem.total}`);
  for (const [k, v] of Object.entries(mem.spellings).sort((a, b) => b[1] - a[1])) log(`  ${k}: ${v}`);

  const summary = {project: o.project, total: p.total, toChange: p.rows.length, changes: p.changes,
    unknown: p.unknown, unverified: p.unverified, unchanged: p.unchanged, seedLegacy: p.seedLegacy, members: mem};
  if (!o.apply) {
    log("dry run: nothing written");
    return summary;
  }
  if (p.rows.length === 0) {
    log("nothing to write");
    return {...summary, updated: 0, skippedChanged: 0};
  }

  fs.mkdirSync(o.out, {recursive: true, mode: 0o700});
  const stamp = new Date().toISOString().replace(/[:.]/g, "-");
  const backup = path.join(o.out, `tas318-backup-${o.project}-${stamp}.json`);
  fs.writeFileSync(backup, JSON.stringify({project: o.project, at: stamp,
    rows: p.rows.map((r) => ({path: r.path, role: r.role, to: r.to}))}, null, 2), {mode: 0o600});
  log(`backup: ${backup}`);

  const done = [];
  let res;
  try {
    res = await applyRows(db, p.rows, deps, done);
  } finally {
    // Keep only the docs actually written, also when a write failed mid-run.
    fs.writeFileSync(backup, JSON.stringify({project: o.project, at: stamp,
      rows: done.map((r) => ({path: r.path, role: r.role, to: r.to}))}, null, 2), {mode: 0o600});
  }
  const left = (await plan(db, claimsOf, memberRole, {includeFake: o.includeFake})).rows.length;
  log(`updated ${res.updated}, skipped-changed ${res.skippedChanged}; check: ${left} still to change`);
  return {...summary, updated: res.updated, skippedChanged: res.skippedChanged, left, backup};
}

module.exports = {targetRole, roleChange, changeVerified, claimsMatch, needsMemberRole, memberRole, RULES_EQUAL, parseArgs, checkProject, plan, isFakeDoc,
  applyRows, revertRows, run, PROD};

if (require.main === module) {
  run(process.argv.slice(2)).catch((e) => {
    console.error(`normalize-staff-roles: ${e instanceof Error ? e.message : "failed"}`);
    process.exitCode = 1;
  });
}
