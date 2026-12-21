/**
 * TAS-914: open delegate_requests whose owner (requestOwnerUid) has no live
 * delegate copy left still hold the national ID / phone, so
 * checkDelegateDuplicate refuses the person again. onDelegateLinkDeleted
 * closes such requests from now on (TAS-860); this one-off closes the old ones
 * with the same writes (buildDeletedRequestUpdate). Never deletes.
 *
 * Categories (classifyOrphanRequest): orphan (applied), dead_copies_only
 * (applied only with --include-dead-copies), has_live_copy (skip), and for
 * information only: info_new_delegate (a pending new_delegate may have no copy
 * yet, TAS-487), info_renewal, no_owner.
 *
 * Dry run (default): reads every delegate copy once (collection group) and
 * every delegate_requests doc, prints counts, and with --out writes the
 * reviewed list (ids, company, type, status, payment, category; no names,
 * phones or national IDs). Keep that file outside the repo.
 * Apply (explicit): --apply --ids <dry-run file>. Only the ids in that file,
 * never a fresh selection. Copies are read again, and each request is re-read
 * in a transaction: skipped unless status, paymentStatus are unchanged,
 * delegateDeletedAt is still empty and the category still applies.
 * Any failed read stops the run (fail closed).
 *
 *   cd functions && npm run build
 *   node scripts/tas914-close-orphan-requests.js --project tashil-dev --out /tmp/tas914-dev.json
 *   node scripts/tas914-close-orphan-requests.js --project tashil-dev --apply --ids /tmp/tas914-dev.json
 *   # production: only with the user's written go
 *   node scripts/tas914-close-orphan-requests.js --project practice-firebase-72df1 \
 *     --allow-prod-project=practice-firebase-72df1 --out <file>
 */
const {getApp, initializeApp} = require("firebase-admin/app");
const {FieldValue, getFirestore} = require("firebase-admin/firestore");
const fs = require("fs");
const {parseArgs: parseCommon, assertTarget, PROD_PROJECTS, writeJsonFileNew} = require("./p0-common");
const {
  buildDeletedRequestUpdate, classifyOrphanRequest, orphanCategoryApplies,
} = require("../lib/deleted_request_update");
const {requestOwnerUid} = require("../lib/check_delegate_duplicate_logic");

const DELEGATE_PATH = /^organizations\/[^/]+\/companies\/[^/]+\/delegates\/[^/]+$/;
const MARKER_BY = "tas914_script";

/** @param {string[]} argv */
function parseArgs(argv) {
  const common = parseCommon(argv);
  const project = assertTarget(common);
  const out = {project, apply: common.apply, isProd: PROD_PROJECTS.has(project),
    out: "", ids: "", includeDeadCopies: false};
  const rest = common.rest;
  const val = (i) => {
    if (i >= rest.length || rest[i].startsWith("--")) throw new Error(`Missing value for ${rest[i - 1]}`);
    return rest[i];
  };
  for (let i = 0; i < rest.length; i++) {
    const a = rest[i];
    if (a === "--out") out.out = val(++i).trim();
    else if (a === "--ids") out.ids = val(++i).trim();
    else if (a === "--include-dead-copies") out.includeDeadCopies = true;
    else throw new Error(`Unknown option ${a}`);
  }
  if (out.apply && !out.ids) throw new Error("--apply needs --ids <dry-run file>.");
  if (!out.apply && out.ids) throw new Error("--ids is only for --apply.");
  if (out.apply && out.out) throw new Error("--out is only for the dry run.");
  return out;
}

/**
 * Every delegate copy, indexed by doc id and by `uid`. Throws on any error.
 * @param {FirebaseFirestore.Firestore} db
 * @return {Promise<Map<string, Map<string, Record<string, unknown>>>>} owner -> path -> data
 */
async function loadCopiesByOwner(db, pageSize = 1000) {
  const byOwner = new Map();
  const add = (owner, path, data) => {
    if (!owner) return;
    if (!byOwner.has(owner)) byOwner.set(owner, new Map());
    byOwner.get(owner).set(path, data);
  };
  let last = null;
  for (;;) {
    let q = db.collectionGroup("delegates").orderBy("__name__").limit(pageSize);
    if (last) q = q.startAfter(last);
    const snap = await q.get();
    for (const d of snap.docs) {
      if (!DELEGATE_PATH.test(d.ref.path)) continue;
      const data = d.data() || {};
      add(d.id, d.ref.path, data);
      add(String(data.uid || "").trim(), d.ref.path, data);
    }
    if (snap.size < pageSize) break;
    last = snap.docs[snap.docs.length - 1];
  }
  return byOwner;
}

/** @param {Map<string, Map<string, object>>} byOwner @param {string} owner */
function copiesOf(byOwner, owner) {
  return owner && byOwner.has(owner) ? [...byOwner.get(owner).values()] : [];
}

/** One report row: no names, phones or national IDs. */
function reportRow(id, data, c) {
  return {
    id, category: c.category, action: c.action, owner: c.owner,
    requestType: data.requestType === undefined ? "new_delegate" : String(data.requestType),
    status: String(data.status ?? ""), paymentStatus: String(data.paymentStatus ?? ""),
    companyUID: String(data.companyUID ?? data.companyId ?? ""),
  };
}

/**
 * Read-only.
 * @param {FirebaseFirestore.Firestore} db
 */
async function dryRun(db, opts = {}) {
  const byOwner = await loadCopiesByOwner(db, opts.pageSize);
  const rows = [];
  const counts = {};
  let last = null;
  const pageSize = opts.pageSize || 1000;
  for (;;) {
    let q = db.collection("delegate_requests").orderBy("__name__").limit(pageSize);
    if (last) q = q.startAfter(last);
    const snap = await q.get();
    for (const d of snap.docs) {
      const data = d.data() || {};
      const c = classifyOrphanRequest({data, docId: d.id, copies: copiesOf(byOwner, ownerOf(data, d.id))});
      counts[c.category] = (counts[c.category] || 0) + 1;
      if (c.category !== "not_open") rows.push(reportRow(d.id, data, c));
    }
    if (snap.size < pageSize) break;
    last = snap.docs[snap.docs.length - 1];
  }
  return {counts, rows};
}

/** Owner by the shared rule (TAS-860 requestOwnerUid). */
function ownerOf(data, docId) {
  return requestOwnerUid(data, docId);
}

/**
 * @param {FirebaseFirestore.Firestore} db
 * @param {typeof import("firebase-admin/firestore").FieldValue} FieldValue
 * @param {{rows: Array<object>}} reviewed the dry-run file
 * @param {{includeDeadCopies?: boolean}} opts
 */
async function applyReviewed(db, FieldValue, reviewed, opts = {}) {
  const targets = (reviewed.rows || []).filter((r) => orphanCategoryApplies(r.category, !!opts.includeDeadCopies));
  const byOwner = await loadCopiesByOwner(db, opts.pageSize);
  const result = {targets: targets.length, cancelled: 0, marked: 0, skipped: {}};
  const skip = (why) => {
    result.skipped[why] = (result.skipped[why] || 0) + 1;
  };
  for (const row of targets) {
    const ref = db.collection("delegate_requests").doc(row.id);
    const outcome = await db.runTransaction(async (tx) => {
      const cur = await tx.get(ref);
      if (!cur.exists) return "missing";
      const data = cur.data() || {};
      if (data.delegateDeletedAt != null) return "already_marked";
      if (String(data.status ?? "") !== row.status || String(data.paymentStatus ?? "") !== row.paymentStatus) {
        return "changed";
      }
      const c = classifyOrphanRequest({data, docId: cur.id, copies: copiesOf(byOwner, ownerOf(data, cur.id))});
      if (!orphanCategoryApplies(c.category, !!opts.includeDeadCopies) || c.action === "skip") {
        return `now_${c.category}`;
      }
      const marker = {
        delegateDeletedAt: FieldValue.serverTimestamp(),
        delegateDeletedPath: null,
        delegateDeletedBy: MARKER_BY,
      };
      tx.update(ref, buildDeletedRequestUpdate(c.action, data, marker, {
        now: FieldValue.serverTimestamp(), remove: FieldValue.delete(),
      }));
      return c.action;
    });
    if (outcome === "cancel") result.cancelled++;
    else if (outcome === "mark") result.marked++;
    else skip(outcome);
    console.log(`  ${row.id}: ${outcome}`);
  }
  return result;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  initializeApp({projectId: args.project});
  if (getApp().options.projectId !== args.project) throw new Error("wrong project");
  const db = getFirestore();
  if (!args.apply) {
    const r = await dryRun(db);
    console.log(`[dry-run] project=${args.project} ${JSON.stringify(r.counts)}`);
    const applyNow = r.rows.filter((x) => orphanCategoryApplies(x.category, args.includeDeadCopies));
    const byAction = {};
    for (const x of applyNow) byAction[`${x.action}/${x.status}/${x.paymentStatus || "-"}`] = (byAction[`${x.action}/${x.status}/${x.paymentStatus || "-"}`] || 0) + 1;
    console.log(`would apply: ${applyNow.length} ${JSON.stringify(byAction)}`);
    if (args.out) {
      writeJsonFileNew(args.out, {ticket: "TAS-914", project: args.project, at: new Date().toISOString(), rows: r.rows}, "report");
      console.log(`report: ${args.out}`);
    }
    return;
  }
  const reviewed = JSON.parse(fs.readFileSync(args.ids, "utf8"));
  if (reviewed.project !== args.project) throw new Error(`--ids file is for ${reviewed.project}, not ${args.project}.`);
  const res = await applyReviewed(db, FieldValue, reviewed, {includeDeadCopies: args.includeDeadCopies});
  console.log(`[apply] project=${args.project} ${JSON.stringify(res)}`);
}

if (require.main === module) {
  main().catch((e) => {
    console.error(e.message);
    process.exit(1);
  });
}

module.exports = {parseArgs, loadCopiesByOwner, dryRun, applyReviewed, MARKER_BY};
