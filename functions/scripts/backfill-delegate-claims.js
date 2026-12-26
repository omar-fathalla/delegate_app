#!/usr/bin/env node
/**
 * TAS-674: give the compact delegate claims to every delegate Auth user that
 * has none. delegateLoginV2 used to put orgIds/companyIds for every chain in
 * the claims; a delegate in many chains (39 on prod) went over Firebase's
 * 1000-byte limit, setCustomUserClaims failed silently and the stored user
 * kept no claims (897 users on prod on 1 Dec 2026). Their ID tokens have no
 * role, so the claim-based rules refuse them after the next token refresh.
 *
 * Same decision as the login (src/delegate_login_logic.ts,
 * planDelegateClaimsBackfill: candidateFromDelegateDoc, evaluateCandidates,
 * collidingDelegateIds, buildCompactDelegateClaims, buildDelegateMembership):
 * the person's phone / national ID are read from the delegate doc the uid
 * names. It also writes delegate_memberships/{delegateId} (the full chain
 * list rules read for a chain the claims do not carry). No OTP flags and no
 * deviceId (see the logic file). An account whose claims already carry a role
 * is never touched.
 *
 *   npm run build   # loads lib/delegate_login_logic
 *   node scripts/backfill-delegate-claims.js --project tashil-dev                 # dry-run (default)
 *   node scripts/backfill-delegate-claims.js --project tashil-dev --apply
 *   node scripts/backfill-delegate-claims.js --project tashil-dev --apply --uid <uid1,uid2>   # only these
 *   node scripts/backfill-delegate-claims.js --project tashil-dev --rollback <backup.json>
 *
 * --project is required: tashil-dev, demo-* (emulator) or production.
 * Production needs --allow-prod-project=practice-firebase-72df1 (dry-run
 * included), and --apply / --rollback on production also need ALLOW_PROD=1
 * and the user's go-ahead in the session.
 *
 * Output: counts only (no uids, phones, names). Files in --out (default
 * ~/tashil-delegate-claims-backfill, mode 0600):
 *   backup-<project>-<stamp>.json  per uid: claims before / after, and
 *                                   whether the membership doc existed (for --rollback)
 * --rollback restores the claims of each uid only where they still equal what
 * the apply wrote (--force restores anyway), and deletes the membership docs
 * the apply created (only when still marked source backfill-tas674).
 */
"use strict";

const fs = require("fs");
const os = require("os");
const path = require("path");
const {getApps, initializeApp} = require("firebase-admin/app");
const {getAuth} = require("firebase-admin/auth");
const {FieldValue, getFirestore} = require("firebase-admin/firestore");

const PROD = "practice-firebase-72df1";
const SOURCE = "backfill-tas674";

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
    rollback: get("--rollback"),
    allowProd: get("--allow-prod-project"),
    force: argv.includes("--force"),
    out: get("--out") || path.join(os.homedir(), "tashil-delegate-claims-backfill"),
    quiet: argv.includes("--quiet"),
    // Limit the run to these uids (comma list), e.g. one fake account on dev.
    uids: (get("--uid") || "").split(",").map((v) => v.trim()).filter(Boolean),
  };
}

function checkProject(o, env = process.env) {
  if (!o.project) throw new Error("usage: --project <id> [--apply] [--rollback f]");
  if (o.project !== PROD && o.project !== "tashil-dev" && !o.project.startsWith("demo-")) {
    throw new Error(`unknown project ${o.project}: only tashil-dev, demo-* or ${PROD}`);
  }
  if (o.project === PROD) {
    if (o.allowProd !== PROD) throw new Error(`production needs --allow-prod-project=${PROD}`);
    if ((o.apply || o.rollback) && env.ALLOW_PROD !== "1") {
      throw new Error("--apply / --rollback on production need ALLOW_PROD=1 (and the user's go-ahead)");
    }
  }
}

function writeNew(file, data) {
  fs.writeFileSync(file, JSON.stringify(data, null, 1), {mode: 0o600});
}

async function listAllUsers() {
  const users = [];
  let token;
  do {
    const page = await getAuth().listUsers(1000, token);
    users.push(...page.users);
    token = page.pageToken;
  } while (token);
  return users;
}

async function rollback(o, log) {
  const backup = JSON.parse(fs.readFileSync(o.rollback, "utf8"));
  if (backup.project !== o.project) throw new Error(`backup is for ${backup.project}, not ${o.project}`);
  const db = getFirestore();
  let restored = 0; let conflicts = 0; let missing = 0; let membershipsDeleted = 0;
  for (const r of backup.rows) {
    const u = await getAuth().getUser(r.uid).catch(() => null);
    if (!u) { missing++; continue; }
    const now = u.customClaims || {};
    if (JSON.stringify(now) !== JSON.stringify(r.after) && !o.force) { conflicts++; continue; }
    await getAuth().setCustomUserClaims(r.uid, r.before && Object.keys(r.before).length ? r.before : null);
    restored++;
    if (!r.membershipExisted) {
      const ref = db.collection("delegate_memberships").doc(r.delegateId);
      const snap = await ref.get();
      if (snap.exists && snap.get("source") === SOURCE) {
        await ref.delete();
        membershipsDeleted++;
      }
    }
  }
  const out = {project: o.project, mode: "rollback", restored, conflicts, missing, membershipsDeleted};
  log(JSON.stringify(out));
  return out;
}

async function run(argv, deps = {}) {
  const o = parseArgs(argv);
  checkProject(o, deps.env || process.env);
  const log = deps.log || ((m) => { if (!o.quiet) console.log(m); });
  if (!getApps().length) initializeApp({projectId: o.project});
  const L = deps.logic || require("../lib/delegate_login_logic");
  const db = getFirestore();
  fs.mkdirSync(o.out, {recursive: true, mode: 0o700});
  const stamp = new Date().toISOString().replace(/[:.]/g, "-");

  if (o.rollback) return rollback(o, log);

  const delegateSnap = await db.collectionGroup("delegates").get();
  const rows = delegateSnap.docs.map((d) => ({path: d.ref.path, id: d.id, data: d.data()}));
  const index = L.indexDelegateDocs(rows);

  let users = await listAllUsers();
  if (o.uids.length) users = users.filter((u) => o.uids.includes(u.uid));
  const candidates = users.filter((u) => index.byId.has(u.uid) || index.byDlgUid.has(u.uid));
  // users/{uid} role, for isStaffAccountRecord (same check as the login).
  const userDocRole = new Map();
  for (let i = 0; i < candidates.length; i += 300) {
    const refs = candidates.slice(i, i + 300).map((u) => db.collection("users").doc(u.uid));
    const snaps = await db.getAll(...refs, {fieldMask: ["role"]});
    snaps.forEach((s) => userDocRole.set(s.id, s.exists ? s.get("role") : ""));
  }

  const counts = {authUsers: users.length, delegateDocs: rows.length};
  const reasons = {};
  const toSet = [];
  let trimmed = 0;
  let maxBytes = 0;
  for (const u of users) {
    const isDelegateUid = index.byId.has(u.uid) || index.byDlgUid.has(u.uid);
    const isStaff = isDelegateUid && L.isStaffAccountRecord({
      claimRole: u.customClaims && u.customClaims.role,
      hasPassword: (u.providerData || []).some((p) => p.providerId === "password"),
      userDocRole: userDocRole.get(u.uid) || "",
    });
    const plan = L.planDelegateClaimsBackfill({
      uid: u.uid, claims: u.customClaims, disabled: u.disabled, isStaff, index,
    });
    if (plan.action === "skip") {
      reasons[plan.reason] = (reasons[plan.reason] || 0) + 1;
      continue;
    }
    toSet.push({uid: u.uid, ...plan});
    if (plan.dropped.length) trimmed++;
    maxBytes = Math.max(maxBytes, plan.bytes);
  }
  const summary = {
    project: o.project, mode: o.apply ? "apply" : "dry-run", ...counts,
    [o.apply ? "toWrite" : "wouldWrite"]: toSet.length, trimmed, maxClaimsBytes: maxBytes,
    skipped: reasons,
  };
  if (!o.apply) {
    log(JSON.stringify(summary));
    return summary;
  }

  const backupFile = path.join(o.out, `backup-${o.project}-${stamp}.json`);
  const backup = {project: o.project, createdAt: new Date().toISOString(), rows: []};
  let written = 0; let raced = 0; let failed = 0;
  for (const r of toSet) {
    try {
      // Fresh read right before the write: a login meanwhile wins.
      const fresh = await getAuth().getUser(r.uid);
      const before = fresh.customClaims || {};
      if (typeof before.role === "string" && before.role) { raced++; continue; }
      const mRef = db.collection("delegate_memberships").doc(r.delegateId);
      const mSnap = await mRef.get();
      backup.rows.push({uid: r.uid, delegateId: r.delegateId, before, after: r.claims, membershipExisted: mSnap.exists});
      writeNew(backupFile, backup);
      if (!mSnap.exists) {
        await mRef.set({...r.membership, source: SOURCE,
          updatedAt: FieldValue.serverTimestamp()});
      }
      await getAuth().setCustomUserClaims(r.uid, r.claims);
      written++;
    } catch (e) {
      failed++;
    }
  }
  writeNew(backupFile, backup);
  let verified = 0;
  for (const r of toSet) {
    const c = ((await getAuth().getUser(r.uid).catch(() => null)) || {}).customClaims || {};
    if (c.role === "delegate" && c.delegateId === r.delegateId) verified++;
  }
  const out = {...summary, written, raced, failed, verified, backupFile,
    rollback: `node scripts/backfill-delegate-claims.js --project ${o.project}` +
      `${o.project === PROD ? ` --allow-prod-project=${PROD}` : ""} --rollback ${backupFile}`};
  log(JSON.stringify(out));
  if (failed) process.exitCode = 2;
  return out;
}

module.exports = {run, parseArgs, checkProject};

if (require.main === module) {
  run(process.argv.slice(2)).catch((e) => {
    console.error("FAIL:", e && e.message);
    process.exit(1);
  });
}
