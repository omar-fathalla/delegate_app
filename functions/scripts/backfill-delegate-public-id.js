/**
 * TAS-501: one-off backfill of delegatePublicId for active delegates whose
 * copies have no code (old copies the trigger never re-checks, and copies with
 * no `uid` field the trigger could not find before TAS-501).
 *
 * Groups every organizations/{o}/companies/{c}/delegates/{id} copy by
 * `uid || doc id` (copies found by doc id and by `uid` join the same group),
 * runs the identity check (filterCopiesByIdentity) and classifies each group
 * (classifyBackfillGroup), first rule wins:
 *   (ت) collision: a copy that is another person (or nothing to compare):
 *       counted by path only, never applied;
 *   (ب) multi_code: two or more different valid codes (users/{uid} included):
 *       a printed card may change code: applied only with --include-multi-code
 *       (separate user approval on production);
 *   (أ) missing: some copy lacks the code and there is one code at most:
 *       applied (takes the existing code, or allocates one when active).
 *
 * Dry run (default): reads only, never touches counters/delegates.
 * --apply: delegate after delegate (no Promise.all, not to race the live
 * allocation), each group re-read (loadPublicIdInputs) and re-classified
 * before writing; then a re-scan: success = 0 missing, 0 multi-code among the
 * groups applied. Codes are final: a burnt number never comes back.
 * --out <file>: path, uid, old and new code only (no name, phone or national
 * ID). Keep it outside the repo.
 *
 *   cd functions && npm run build
 *   node scripts/backfill-delegate-public-id.js --project tashil-dev
 *   node scripts/backfill-delegate-public-id.js --project tashil-dev --apply --out /tmp/tas501.json
 *   # production: only with the user's written go, even for the dry run
 *   node scripts/backfill-delegate-public-id.js --project practice-firebase-72df1 \
 *     --allow-prod-project=practice-firebase-72df1
 */
const {getApp, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const {parseArgs: parseCommon, assertTarget, PROD_PROJECTS, writeJsonFileNew} = require("./p0-common");

/** @param {string[]} argv */
function parseArgs(argv) {
  const common = parseCommon(argv);
  const project = assertTarget(common);
  const out = {project, apply: common.apply, isProd: PROD_PROJECTS.has(project),
    includeMultiCode: false, out: "", only: ""};
  const rest = common.rest;
  for (let i = 0; i < rest.length; i++) {
    const a = rest[i];
    if (a === "--include-multi-code") out.includeMultiCode = true;
    else if (a === "--out") out.out = String(rest[++i] || "").trim();
    else if (a === "--only-prefix") out.only = String(rest[++i] || "").trim();
    else throw new Error(`Unknown option ${a}`);
  }
  if (rest.includes("--out") && !out.out) throw new Error("Missing value for --out");
  if (rest.includes("--only-prefix") && !out.only) throw new Error("Missing value for --only-prefix");
  return out;
}

const str = (v) => (typeof v === "string" ? v.trim() : "");

/**
 * Read-only scan. Returns the groups keyed by uid with their copies.
 * @param {FirebaseFirestore.Firestore} db
 */
async function scanGroups(db, logic, identity, opts = {}) {
  const pageSize = opts.pageSize || 1000;
  const byKey = new Map(); // key -> Map(path -> data)
  const stats = {copies: 0, realNoUid: 0, activeNotRealButIdentity: []};
  const add = (key, path, data) => {
    if (!key) return;
    if (!byKey.has(key)) byKey.set(key, new Map());
    byKey.get(key).set(path, data);
  };
  let last = null;
  for (;;) {
    let q = db.collectionGroup("delegates").orderBy("__name__").limit(pageSize);
    if (last) q = q.startAfter(last);
    const snap = await q.get();
    for (const d of snap.docs) {
      if (!logic.DELEGATE_COPY_PATH.test(d.ref.path)) continue;
      const data = d.data() || {};
      stats.copies++;
      if (!logic.isRealDelegateDoc(data)) {
        if (logic.isActiveCopy(data) && identity.hasDelegateIdentity(data)) {
          stats.activeNotRealButIdentity.push(d.ref.path);
        }
        continue;
      }
      if (!str(data.uid)) stats.realNoUid++;
      // One group per copy: its uid, or its doc id when it has no uid (a copy
      // whose uid names someone else is not that doc id's copy).
      add(str(data.uid) || d.id, d.ref.path, data);
    }
    if (snap.size < pageSize) break;
    last = snap.docs[snap.docs.length - 1];
  }
  return {byKey, stats};
}

/**
 * Dry run: classify every group with an active copy.
 * @param {FirebaseFirestore.Firestore} db
 */
async function dryRun(db, logic, identity, opts = {}) {
  const {byKey, stats} = await scanGroups(db, logic, identity, opts);
  const keys = [...byKey.keys()].filter((k) => !opts.only || k.startsWith(opts.only))
      .filter((k) => [...byKey.get(k).values()].some((d) => logic.isActiveCopy(d)));
  const users = new Map();
  for (let i = 0; i < keys.length; i += 100) {
    const refs = keys.slice(i, i + 100).map((k) => db.doc(`users/${k}`));
    if (refs.length) for (const s of await db.getAll(...refs)) if (s.exists) users.set(s.id, s.data());
  }
  const out = {
    stats: {copies: stats.copies, realCopiesWithoutUid: stats.realNoUid,
      activeNotRealButIdentity: stats.activeNotRealButIdentity.length},
    groups: {missing: 0, multi_code: 0, collision_different: 0, collision_no_data: 0, ok: 0},
    missing: {allocate: 0, takeExisting: 0, paths: 0, withoutUid: 0, withoutDelegateSource: 0, printed: 0},
    multiCode: {paths: 0, printed: 0},
    rows: [],
    activeNotRealButIdentity: stats.activeNotRealButIdentity,
  };
  for (const key of keys) {
    const copies = [...byKey.get(key).entries()].map(([path, data]) => ({path, data}));
    const user = users.has(key) ? {path: `users/${key}`, data: users.get(key)} : null;
    const g = logic.classifyBackfillGroup(key, copies, user);
    if (g.kind === "collision") {
      const diff = g.collisions.some((c) => c.reason === "different");
      out.groups[diff ? "collision_different" : "collision_no_data"]++;
      for (const c of g.collisions) out.rows.push({kind: "collision", reason: c.reason, uid: key, path: c.path});
      continue;
    }
    out.groups[g.kind]++;
    if (g.kind === "ok") continue;
    const dataOf = new Map([...copies, ...(user ? [user] : [])].map((c) => [c.path, c.data]));
    const bucket = g.kind === "missing" ? out.missing : out.multiCode;
    if (g.kind === "missing") {
      if (g.plan.allocate) out.missing.allocate++;
      else out.missing.takeExisting++;
    }
    for (const p of g.plan.paths) {
      const d = dataOf.get(p) || {};
      bucket.paths++;
      if (d.isPrinted === true) bucket.printed++;
      if (g.kind === "missing" && p.startsWith("organizations/")) {
        if (!str(d.uid)) out.missing.withoutUid++;
        if (!str(d.delegateSource)) out.missing.withoutDelegateSource++;
      }
      out.rows.push({kind: g.kind, uid: key, path: p, oldCode: str(d.delegatePublicId),
        newCode: g.plan.canonical || "(new)"});
    }
  }
  return out;
}

/**
 * Apply: groups re-read and re-classified one by one.
 * @param {FirebaseFirestore.Firestore} db
 */
async function apply(db, logic, fns, keys, opts = {}) {
  const res = {applied: 0, written: 0, allocated: 0, skipped: {}, rows: []};
  for (const {uid, paths} of keys) {
    const inputs = await fns.loadPublicIdInputs(db, uid, {docId: uid, extraPaths: paths});
    // A collision found now (the load already dropped those copies) skips
    // the whole group, as in the dry run.
    const g = logic.classifyBackfillGroup(uid, inputs.copies, inputs.user);
    const kind = inputs.collisions.length ? "collision" : g.kind;
    const allowed = kind === "missing" || (opts.includeMultiCode && kind === "multi_code");
    if (!allowed) {
      res.skipped[kind] = (res.skipped[kind] || 0) + 1;
      continue;
    }
    const before = new Map([...inputs.copies, ...(inputs.user ? [inputs.user] : [])]
        .map((c) => [c.path, str(c.data.delegatePublicId)]));
    const w = await fns.applyPublicIdPlan(db, g.plan);
    res.applied++;
    res.written += w.written;
    if (g.plan.allocate && w.written) res.allocated++;
    for (const p of g.plan.paths) res.rows.push({uid, path: p, oldCode: before.get(p) || "", newCode: w.code});
  }
  return res;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  initializeApp({projectId: args.project});
  if (getApp().options.projectId !== args.project) throw new Error("wrong project");
  const db = getFirestore();
  const logic = require("../lib/delegate_public_id_logic");
  const identity = require("../lib/delegate_identity");
  const dry = await dryRun(db, logic, identity, {only: args.only});
  console.log(`[dry-run] project=${args.project} ${JSON.stringify({stats: dry.stats, groups: dry.groups,
    missing: dry.missing, multiCode: dry.multiCode})}`);
  if (!args.isProd && dry.activeNotRealButIdentity.length) {
    console.log(`active copies not real but with identity: ${dry.activeNotRealButIdentity.join(" ")}`);
  }
  if (!args.apply) {
    if (args.out) writeJsonFileNew(args.out, {ticket: "TAS-501", project: args.project, rows: dry.rows}, "report");
    return;
  }
  const fns = require("../lib/delegate_public_id");
  const kinds = new Set(["missing", ...(args.includeMultiCode ? ["multi_code"] : [])]);
  const byUid = new Map();
  for (const r of dry.rows) {
    if (!kinds.has(r.kind)) continue;
    if (!byUid.has(r.uid)) byUid.set(r.uid, new Set());
    if (r.path.startsWith("organizations/")) byUid.get(r.uid).add(r.path);
  }
  const keys = [...byUid.entries()].map(([uid, s]) => ({uid, paths: [...s]}));
  const res = await apply(db, logic, fns, keys, {includeMultiCode: args.includeMultiCode});
  console.log(`[apply] project=${args.project} ${JSON.stringify({...res, rows: res.rows.length})}`);
  if (args.out) writeJsonFileNew(args.out, {ticket: "TAS-501", project: args.project, rows: res.rows}, "report");
  const again = await dryRun(db, logic, identity, {only: args.only});
  const appliedUids = new Set(keys.map((k) => k.uid));
  const left = again.rows.filter((r) => appliedUids.has(r.uid) && (r.kind === "missing" || r.kind === "multi_code"));
  console.log(`[re-scan] ${JSON.stringify(again.groups)} left among applied: ${left.length}`);
  if (left.length) process.exitCode = 2;
}

if (require.main === module) {
  main().catch((e) => {
    console.error(e.message);
    process.exit(1);
  });
}

module.exports = {parseArgs, scanGroups, dryRun, apply};
