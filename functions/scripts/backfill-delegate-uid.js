/**
 * TAS-540: write `uid = <doc id>` on nested delegate copies
 * (organizations/{org}/companies/{co}/delegates/{id}) that have no `uid`.
 * Every `uid` query (onDelegateLinkDeleted, folder readers, subscription
 * holds, public id, login collisions ...) misses those copies today.
 *
 * Writes only on a copy that:
 *   - has no `uid` or an empty one (a `uid` different from the doc id is
 *     never changed: counted, listed in the report file for a manual look),
 *   - has delegate identity (hasDelegateIdentity): ghosts are counted and
 *     left for TAS-440,
 *   - is not deleted / removed / archived (DELETED_DELEGATE_STATUSES), so a
 *     company that removed the delegate does not read its files again.
 *
 * The dry run (default) measures what the new `uid` would change, because the
 * copy becomes visible to every `uid` query at once:
 *   paidChainCopies   copies in a paid chain: the expiry job can hold them
 *   publicIdChanges   delegates whose DEL-n code would change (oldest wins)
 *   newCollisions     delegates whose login would see another person's copy
 *   folderReadersGrow delegates whose Storage folder gets new reader orgs/companies
 * --apply refuses while any of the first three is not 0, unless
 * --accept-impact is passed after the user decided on them.
 *
 * Console: counts only. Report / rollback files: paths and ids only, never
 * names, phones or national IDs.
 *
 *   node scripts/backfill-delegate-uid.js --project tashil-dev
 *   node scripts/backfill-delegate-uid.js --project tashil-dev --apply --expect=N [--batch-size=20] [--pause-ms=5000]
 *   node scripts/backfill-delegate-uid.js --project tashil-dev --revert --rollback=<file> [--apply]
 * Without --report / --rollback the files land in the current folder (they
 * match the functions ignore in firebase.json and .gitignore, TAS-870). For a
 * production --apply pass both as absolute paths to a fixed folder outside
 * the repo, kept with the evidence, e.g.
 *   --report=$HOME/Tashil-Employee/qa-screens/<ticket>/delegate-uid-report.json
 *   --rollback=$HOME/Tashil-Employee/qa-screens/<ticket>/delegate-uid-rollback.json
 * Production also needs --allow-prod-project=practice-firebase-72df1,
 * --expect=<count from the dry run> and the user's written approval. Run it
 * away from the expiry job and the daily reconcile, and read the logs of
 * syncDelegateFolderReaders, onDelegateStatsWrite and stampDelegateSource
 * after each batch. Requires `npm run build` in functions/ first.
 */
"use strict";

const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const fs = require("fs");
const path = require("path");
const {randomBytes} = require("crypto");
const common = require("./p0-common");

function loadLogic() {
  const lib = path.join(__dirname, "../lib");
  if (!fs.existsSync(path.join(lib, "delegate_identity.js"))) {
    throw new Error("Missing functions/lib — run npm run build in functions/ first.");
  }
  const identity = require("../lib/delegate_identity");
  const publicId = require("../lib/delegate_public_id_logic");
  const readers = require("../lib/storage_folder_readers_logic");
  const login = require("../lib/delegate_login_logic");
  const autolink = require("../lib/company_chain_autolink_logic");
  return {identity, publicId, readers, login, autolink};
}

const FLAGS = ["expect", "batch-size", "pause-ms", "rollback", "report", "page-size"];

function parseArgs(argv) {
  const c = common.parseArgs(argv);
  const out = {
    project: c.project, apply: c.apply, allowProd: c.allowProd,
    revert: false, acceptImpact: false, expect: undefined, batchSize: 20, pauseMs: 5000,
    rollback: "", report: "", pageSize: 500,
  };
  for (const a of c.rest) {
    if (a === "--revert") out.revert = true;
    else if (a === "--accept-impact") out.acceptImpact = true;
    else {
      const m = /^--([a-z-]+)=(.*)$/.exec(a);
      if (!m || !FLAGS.includes(m[1])) throw new Error(`Unknown argument: ${a} (use --name=value)`);
      const v = m[2];
      if (m[1] === "expect") out.expect = v;
      else if (m[1] === "batch-size") out.batchSize = Number(v);
      else if (m[1] === "pause-ms") out.pauseMs = Number(v);
      else if (m[1] === "rollback") out.rollback = v;
      else if (m[1] === "report") out.report = v;
      else out.pageSize = Number(v);
    }
  }
  if (!(out.batchSize >= 1 && out.batchSize <= 200)) throw new Error("--batch-size must be 1..200.");
  if (!(out.pauseMs >= 0)) throw new Error("--pause-ms must be 0 or more.");
  if (!(out.pageSize >= 1 && out.pageSize <= 1000)) throw new Error("--page-size must be 1..1000.");
  return out;
}

const str = (v) => (typeof v === "string" ? v.trim() : "");
const bump = (m, k) => {
  m[k] = (m[k] || 0) + 1;
};

/** organizations/{org}/companies/{co}/delegates/{id} -> parts, else null. */
function copyPath(p) {
  const s = p.split("/");
  if (s.length !== 6 || s[0] !== "organizations" || s[2] !== "companies" || s[4] !== "delegates") return null;
  return {org: s[1], co: s[3], id: s[5]};
}

/**
 * Sorts every nested copy. [copies]: {path, id, data, updateTime}.
 * @return {{counts: object, writes: Array, byId: Map, uidDifferentPaths: string[]}}
 */
function classify(L, copies) {
  const counts = {
    copies: 0, outsideOrganizations: 0, uidSame: 0, uidDifferent: 0,
    missingUid: 0, ghost: 0, deletedByStatus: {}, toWrite: 0, toWriteByStatus: {},
  };
  const writes = [];
  const uidDifferentPaths = [];
  /** id -> {withUid: [{path,data}], candidates: [{path,data}]} */
  const byId = new Map();
  const entry = (id) => {
    if (!byId.has(id)) byId.set(id, {withUid: [], candidates: []});
    return byId.get(id);
  };
  for (const c of copies) {
    counts.copies++;
    if (!copyPath(c.path)) {
      counts.outsideOrganizations++;
      continue;
    }
    const uid = str(c.data.uid);
    if (uid && uid === c.id) {
      counts.uidSame++;
      entry(c.id).withUid.push(c);
      continue;
    }
    if (uid) {
      counts.uidDifferent++;
      uidDifferentPaths.push(c.path);
      continue;
    }
    counts.missingUid++;
    if (!L.identity.hasDelegateIdentity(c.data)) {
      counts.ghost++;
      continue;
    }
    if (L.identity.isDeletedDelegateStatus(c.data.status)) {
      bump(counts.deletedByStatus, str(c.data.status).toLowerCase());
      continue;
    }
    counts.toWrite++;
    bump(counts.toWriteByStatus, str(c.data.status).toLowerCase() || "(none)");
    writes.push(c);
    entry(c.id).candidates.push(c);
  }
  for (const [id, e] of byId) if (e.candidates.length === 0) byId.delete(id);
  return {counts, writes, byId, uidDifferentPaths};
}

function loginOf(L, data) {
  return {phone: L.login.normalizePhone(L.login.extractPhone(data)), nationalId: L.login.extractNationalId(data)};
}

/**
 * True when two live copies that carry a phone or a national ID are not the
 * same person (each pair, both ways, like collidingDelegateIds on a login).
 * A copy with neither proves nothing and is left out.
 */
function hasCollision(L, copies) {
  const live = copies.filter((c) => !L.identity.isDeletedDelegateStatus(c.data.status))
    .map((c) => ({data: c.data, login: loginOf(L, c.data)}))
    .filter((c) => c.login.phone || c.login.nationalId);
  for (let i = 0; i < live.length; i++) {
    for (let j = 0; j < live.length; j++) {
      if (i !== j && !L.login.isSamePersonDoc(live[j].data, live[i].login)) return true;
    }
  }
  return false;
}

function readersOf(L, copies, request, free) {
  const list = copies.map((c) => {
    const p = copyPath(c.path);
    return {organizationUID: p.org, companyUID: p.co, status: c.data.status};
  });
  return L.readers.computeFolderReaders(list, request, free);
}

/**
 * What the new `uid` changes, per delegate id with at least one copy to write.
 * [ctx]: {freeChains: Set<string>, freeChainOrgUids: string[], users: Map, requests: Map}
 */
function measureImpact(L, byId, ctx) {
  const impact = {
    delegates: byId.size, paidChainCopies: 0, paidChainDelegates: 0,
    publicIdChanges: 0, newCollisions: 0, folderReadersGrow: 0,
  };
  for (const [id, e] of byId) {
    const paid = e.candidates.filter((c) => !ctx.freeChains.has(copyPath(c.path).org));
    impact.paidChainCopies += paid.length;
    if (paid.length) impact.paidChainDelegates++;

    const user = ctx.users.get(id);
    const userCodes = user ? [user.delegatePublicId] : [];
    const realBefore = e.withUid.filter((c) => L.publicId.isRealDelegateDoc(c.data));
    const before = L.publicId.canonicalPublicId([...realBefore.map((c) => c.data.delegatePublicId), ...userCodes]);
    const after = L.publicId.canonicalPublicId([
      ...realBefore.map((c) => c.data.delegatePublicId), ...e.candidates.map((c) => c.data.delegatePublicId), ...userCodes,
    ]);
    if (before !== after) impact.publicIdChanges++;

    if (!hasCollision(L, e.withUid) && hasCollision(L, [...e.withUid, ...e.candidates])) impact.newCollisions++;

    const req = ctx.requests.get(id) || null;
    const rb = readersOf(L, e.withUid, req, ctx.freeChainOrgUids);
    const ra = readersOf(L, [...e.withUid, ...e.candidates], req, ctx.freeChainOrgUids);
    const grew = ra.readOrganizationUIDs.some((o) => !rb.readOrganizationUIDs.includes(o)) ||
      ra.readCompanyUIDs.some((c) => !rb.readCompanyUIDs.includes(c));
    if (grew) impact.folderReadersGrow++;
  }
  return impact;
}

/** Refuses an apply that does not match the dry run or the decisions. */
function checkApply(args, counts, impact) {
  if (!args.apply) return;
  if (common.PROD_PROJECTS.has(args.project) && args.expect === undefined) {
    throw new Error("--apply on production needs --expect=<toWrite from the dry run>.");
  }
  if (args.expect !== undefined && (!/^\d+$/.test(args.expect) || Number(args.expect) !== counts.toWrite)) {
    throw new Error(`--expect=${args.expect} does not match ${counts.toWrite} copies to write now; nothing was written.`);
  }
  const open = impact.paidChainCopies + impact.publicIdChanges + impact.newCollisions;
  if (open > 0 && !args.acceptImpact) {
    throw new Error("paid-chain copies, public id changes or new collisions are not 0: decide on them, then pass --accept-impact.");
  }
}

async function listCopies(db, pageSize) {
  const out = [];
  let q = db.collectionGroup("delegates").orderBy("__name__").limit(pageSize);
  for (;;) {
    const snap = await q.get();
    for (const d of snap.docs) out.push({path: d.ref.path, id: d.id, data: d.data() || {}, updateTime: d.updateTime});
    if (snap.size < pageSize) break;
    q = db.collectionGroup("delegates").orderBy("__name__").startAfter(snap.docs[snap.docs.length - 1]).limit(pageSize);
  }
  return out;
}

async function getMany(db, col, ids) {
  const out = new Map();
  for (let i = 0; i < ids.length; i += 100) {
    const refs = ids.slice(i, i + 100).map((id) => db.collection(col).doc(id));
    if (!refs.length) continue;
    for (const s of await db.getAll(...refs)) if (s.exists) out.set(s.id, s.data() || {});
  }
  return out;
}

async function loadContext(db, L, ids) {
  const [cfg, orgs] = await Promise.all([db.doc("config/subscriptions").get(), db.collection("organizations").get()]);
  const cfgData = cfg.exists ? cfg.data() || {} : null;
  const freeChains = L.autolink.freeChainIds(cfgData, orgs.docs.map((d) => ({id: d.id, data: d.data() || {}})));
  const freeChainOrgUids = Array.isArray(cfgData && cfgData.freeChainOrgUids) ?
    cfgData.freeChainOrgUids.filter((v) => typeof v === "string") : [];
  const [users, requests] = await Promise.all([getMany(db, "users", ids), getMany(db, "delegate_requests", ids)]);
  return {freeChains, freeChainOrgUids, users, requests};
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/**
 * Writes `uid` copy by copy, each with the update time that was read: a copy
 * changed since the scan is skipped (skippedChanged), never overwritten.
 */
async function applyWrites(db, writes, {batchSize, pauseMs, onBatch} = {}) {
  const res = {written: 0, skippedChanged: 0, batches: 0, writtenEntries: []};
  for (let i = 0; i < writes.length; i += batchSize) {
    for (const w of writes.slice(i, i + batchSize)) {
      try {
        await db.doc(w.path).update({uid: w.id}, {lastUpdateTime: w.updateTime});
        res.written++;
        res.writtenEntries.push({path: w.path, id: w.id});
      } catch (e) {
        if (e && (e.code === 9 || e.code === 5)) res.skippedChanged++;
        else throw e;
      }
    }
    res.batches++;
    if (onBatch) onBatch(res);
    if (i + batchSize < writes.length && pauseMs > 0) await sleep(pauseMs);
  }
  return res;
}

/** Removes `uid` again, only where it is still the value this script wrote. */
async function revertWrites(db, entries, {apply}) {
  const res = {planned: entries.length, reverted: 0, skippedChanged: 0};
  if (!apply) return res;
  const {FieldValue} = require("firebase-admin/firestore");
  for (const e of entries) {
    const done = await db.runTransaction(async (tx) => {
      const ref = db.doc(e.path);
      const snap = await tx.get(ref);
      if (!snap.exists || str(snap.get("uid")) !== e.id) return false;
      tx.update(ref, {uid: FieldValue.delete()});
      return true;
    });
    if (done) res.reverted++;
    else res.skippedChanged++;
  }
  return res;
}

async function scan(db, L, {pageSize = 500} = {}) {
  const copies = await listCopies(db, pageSize);
  const c = classify(L, copies);
  const ctx = await loadContext(db, L, Array.from(c.byId.keys()));
  return {...c, impact: measureImpact(L, c.byId, ctx)};
}

function newRunId() {
  const t = new Date().toISOString().replace(/[-:]/g, "").replace(/\.\d+Z$/, "Z");
  return `uid-${t}-${randomBytes(3).toString("hex")}`;
}

async function main(argv) {
  const args = parseArgs(argv);
  args.project = common.assertTarget(args);
  if (!getApps().length) initializeApp({projectId: args.project});
  const db = getFirestore();
  const runId = newRunId();

  if (args.revert) {
    if (!args.rollback) throw new Error("--revert needs --rollback=<file>.");
    const raw = JSON.parse(fs.readFileSync(args.rollback, "utf8"));
    if (raw.project !== args.project) throw new Error(`rollback file is for ${raw.project}, not ${args.project}.`);
    const res = await revertWrites(db, raw.entries || [], {apply: args.apply});
    console.log(JSON.stringify({project: args.project, mode: args.apply ? "revert" : "revert-dry-run", ...res}, null, 1));
    return;
  }

  const L = loadLogic();
  const {counts, writes, impact, uidDifferentPaths} = await scan(db, L, {pageSize: args.pageSize});
  const report = {project: args.project, mode: args.apply ? "apply" : "dry-run", runId, counts, impact};
  const reportPath = args.report || path.join(process.cwd(), `delegate-uid-report-${runId}.json`);
  fs.writeFileSync(reportPath, JSON.stringify({...report, uidDifferentPaths}, null, 2));
  console.log(`wrote report ${reportPath}`);
  checkApply(args, counts, impact);
  if (args.apply) {
    const rollbackPath = args.rollback || path.join(process.cwd(), `delegate-uid-rollback-${runId}.json`);
    // Never over an earlier run's rollback file; then only the copies this
    // run really wrote, saved after every batch.
    const save = (entries) => fs.writeFileSync(rollbackPath, JSON.stringify({project: args.project, runId, entries}, null, 2));
    fs.writeFileSync(rollbackPath, JSON.stringify({project: args.project, runId, entries: []}), {flag: "wx"});
    console.log(`rollback file ${rollbackPath} (revert: --revert --rollback=${rollbackPath} --apply)`);
    const result = await applyWrites(db, writes, {
      batchSize: args.batchSize, pauseMs: args.pauseMs,
      onBatch: (r) => {
        save(r.writtenEntries);
        console.log(`batch ${r.batches}: written ${r.written}, skippedChanged ${r.skippedChanged}`);
      },
    });
    const {writtenEntries, ...counts} = result;
    save(writtenEntries);
    report.result = counts;
  }
  console.log(JSON.stringify(report, null, 1));
}

module.exports = {
  parseArgs, classify, measureImpact, checkApply, applyWrites, revertWrites, scan, loadLogic, copyPath,
};

if (require.main === module) {
  main(process.argv.slice(2)).then(() => process.exit(0)).catch((e) => {
    console.error("FAIL:", e && e.message);
    process.exit(1);
  });
}
