#!/usr/bin/env node
/**
 * TAS-318: one stored spelling per role in users/{uid}.role.
 *
 *   npm run build      # loads lib/staff_claims_sync_logic
 *   node scripts/normalize-staff-roles.js --project tashil-dev               # dry-run (default, counts only)
 *   node scripts/normalize-staff-roles.js --project tashil-dev --apply       # backup, then write
 *   node scripts/normalize-staff-roles.js --project tashil-dev --revert <backup.json>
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

const PROD = "practice-firebase-72df1";
const BY = "TAS-318";
const FIELD_ROLES = new Set(["delegate", "promoter"]);

let canon = null;
function canonicalStaffRole(raw) {
  if (!canon) canon = require("../lib/staff_claims_sync_logic").canonicalStaffRole;
  return canon(raw);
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

/** Read users and plan the changes. Counts only in the summary. */
async function plan(db) {
  const snap = await db.collection("users").select("role").get();
  const rows = [];
  const changes = {};
  const unknown = {};
  let unchanged = 0;
  for (const d of snap.docs) {
    const raw = d.get("role");
    const to = roleChange(raw);
    if (to) {
      rows.push({path: d.ref.path, role: raw, to, updateTime: d.updateTime});
      bump(changes, `${label(raw)} -> ${to}`);
    } else if (targetRole(raw).kind === "unknown") {
      bump(unknown, label(raw));
    } else {
      unchanged++;
    }
  }
  return {total: snap.size, rows, changes, unknown, unchanged};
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
async function applyRows(admin, db, rows, deps = {}) {
  const FV = admin.firestore.FieldValue;
  const done = [];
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
      if (e && (e.code === 9 || e.code === "failed-precondition" || /precondition/i.test(String(e.message)))) {
        skippedChanged++;
        continue;
      }
      throw e;
    }
  }
  return {updated: done.length, skippedChanged, done};
}

/** Put roleBefore back where the doc still holds what the apply wrote. */
async function revertRows(admin, db, rows) {
  const FV = admin.firestore.FieldValue;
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
  const admin = deps.admin || require("firebase-admin");
  if (!admin.apps.length) admin.initializeApp({projectId: o.project});
  const db = admin.firestore();

  if (o.revert) {
    const file = JSON.parse(fs.readFileSync(o.revert, "utf8"));
    if (file.project !== o.project) throw new Error(`backup is for ${file.project}, not ${o.project}`);
    const res = await revertRows(admin, db, file.rows);
    log(`${o.project}: reverted ${res.restored}, conflicts ${res.conflicts}, missing ${res.missing}`);
    return res;
  }

  log(`project: ${o.project}   mode: ${o.apply ? "APPLY (writes users.role)" : "DRY-RUN (read only)"}`);
  const p = await plan(db);
  log(`users: ${p.total}   to change: ${p.rows.length}   already fine: ${p.unchanged}   unknown: ` +
    `${Object.values(p.unknown).reduce((a, b) => a + b, 0)}`);
  for (const [k, v] of Object.entries(p.changes).sort((a, b) => b[1] - a[1])) log(`  ${k}: ${v}`);
  for (const [k, v] of Object.entries(p.unknown).sort((a, b) => b[1] - a[1])) log(`  unknown ${k}: ${v}`);
  const mem = await memberSpellings(db);
  log(`members (read only, out of scope): ${mem.total}`);
  for (const [k, v] of Object.entries(mem.spellings).sort((a, b) => b[1] - a[1])) log(`  ${k}: ${v}`);

  const summary = {project: o.project, total: p.total, toChange: p.rows.length, changes: p.changes,
    unknown: p.unknown, unchanged: p.unchanged, members: mem};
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

  const res = await applyRows(admin, db, p.rows, deps);
  // The backup above covers a crash mid-run; now keep only the docs written.
  fs.writeFileSync(backup, JSON.stringify({project: o.project, at: stamp,
    rows: res.done.map((r) => ({path: r.path, role: r.role, to: r.to}))}, null, 2), {mode: 0o600});
  const left = (await plan(db)).rows.length;
  log(`updated ${res.updated}, skipped-changed ${res.skippedChanged}; check: ${left} still to change`);
  return {...summary, updated: res.updated, skippedChanged: res.skippedChanged, left, backup};
}

module.exports = {targetRole, roleChange, parseArgs, checkProject, plan, applyRows, revertRows, run, PROD};

if (require.main === module) {
  run(process.argv.slice(2)).catch((e) => {
    console.error(`normalize-staff-roles: ${e instanceof Error ? e.message : "failed"}`);
    process.exitCode = 1;
  });
}
