/**
 * TAS-535: read-only count of delegates that are `pending` although they were
 * activated before and a document was uploaded after that activation. Before
 * TAS-373 `supervisorReuploadDelegateDocument` sent a delegate back to
 * `pending` for any document, with no marker (no `statusReason`).
 *
 * Never writes (there is no --apply: any change is decided case by case by the
 * user, through the review mode of `privilegedReuploadDelegateDocument`).
 * Output: counts; on tashil-dev also the doc paths. No names, phones, national
 * IDs or URLs. On production only counts are printed.
 *
 *   node scripts/tas535-count-pending-after-reupload.js --project tashil-dev
 *   # production: only with the user's written go for this read
 *   node scripts/tas535-count-pending-after-reupload.js --project practice-firebase-72df1 \
 *     --allow-prod-project=practice-firebase-72df1
 */
const {getApp, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const {parseArgs: parseCommon, assertTarget, PROD_PROJECTS} = require("./p0-common");

const DELEGATE_PATH = /^organizations\/[^/]+\/companies\/[^/]+\/delegates\/[^/]+$/;

/** @param {unknown} v @return {number|null} epoch ms */
function toMs(v) {
  if (!v) return null;
  if (typeof v.toMillis === "function") return v.toMillis();
  if (typeof v === "string" || typeof v === "number") {
    const t = new Date(v).getTime();
    return Number.isFinite(t) ? t : null;
  }
  if (typeof v._seconds === "number") return v._seconds * 1000;
  if (typeof v.seconds === "number") return v.seconds * 1000;
  return null;
}

/**
 * @param {Record<string, unknown>} x delegate copy data
 * @return {{match: boolean, marked: boolean, docKeys: string[]}}
 *   match: pending + earlier activation + a document uploaded after it.
 *   marked: the new code's marker (`statusReason: supervisor_id_reupload`).
 */
function classifyPendingAfterReupload(x) {
  const none = {match: false, marked: false, docKeys: []};
  if (!x || String(x.status || "").trim().toLowerCase() !== "pending") return none;
  const activatedAt = Math.max(toMs(x.reviewedAt) || 0, toMs(x.approvedAt) || 0, toMs(x.activatedAt) || 0);
  const wasActive = !!x.approvedRequestId || activatedAt > 0;
  if (!wasActive) return none;
  const docs = Array.isArray(x.documents) ? x.documents : [];
  const after = docs
      .map((e) => ({key: String((e && e.documentKey) || ""), at: toMs(e && e.uploadedAt)}))
      .filter((e) => e.at && (!activatedAt || e.at > activatedAt));
  if (!after.length) return none;
  return {match: true, marked: x.statusReason === "supervisor_id_reupload", docKeys: after.map((e) => e.key)};
}

/** @param {string[]} argv */
function parseArgs(argv) {
  const common = parseCommon(argv);
  if (common.apply) throw new Error("TAS-535 is read-only: --apply does not exist.");
  if (common.rest.length) throw new Error(`Unknown option ${common.rest[0]}`);
  const project = assertTarget(common);
  return {project, isProd: PROD_PROJECTS.has(project)};
}

/**
 * Read-only scan of every delegate copy, paged by document name (no index
 * needed; a `status ==` collection-group query needs one that tashil-dev
 * does not have). The classifier trims and lowercases the status.
 * @param {FirebaseFirestore.Firestore} db
 * @param {{pageSize?: number}} [opts]
 */
async function countPendingAfterReupload(db, opts = {}) {
  const pageSize = opts.pageSize || 1000;
  const out = {scanned: 0, pending: 0, match: 0, marked: 0, unmarked: [], byDocKey: {}};
  let last = null;
  for (;;) {
    let q = db.collectionGroup("delegates").orderBy("__name__").limit(pageSize);
    if (last) q = q.startAfter(last);
    const snap = await q.get();
    for (const d of snap.docs) {
      if (!DELEGATE_PATH.test(d.ref.path)) continue;
      out.scanned++;
      const data = d.data() || {};
      if (String(data.status || "").trim().toLowerCase() === "pending") out.pending++;
      const c = classifyPendingAfterReupload(data);
      if (!c.match) continue;
      out.match++;
      if (c.marked) out.marked++;
      else out.unmarked.push(d.ref.path);
      for (const k of new Set(c.docKeys)) out.byDocKey[k || "(none)"] = (out.byDocKey[k || "(none)"] || 0) + 1;
    }
    if (snap.size < pageSize) break;
    last = snap.docs[snap.docs.length - 1];
  }
  return out;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  initializeApp({projectId: args.project});
  if (getApp().options.projectId !== args.project) throw new Error("wrong project");
  const r = await countPendingAfterReupload(getFirestore());
  console.log(`[read-only] project=${args.project} copies=${r.scanned} pending=${r.pending} ` +
    `match=${r.match} marked(TAS-373)=${r.marked} unmarked(pre-TAS-373 suspects)=${r.unmarked.length}`);
  console.log(`by document: ${Object.entries(r.byDocKey).map(([k, n]) => `${k} x${n}`).join(", ") || "-"}`);
  if (!args.isProd) for (const p of r.unmarked) console.log(`  ${p}`);
}

if (require.main === module) {
  main().catch((e) => {
    console.error(e.message);
    process.exit(1);
  });
}

module.exports = {toMs, classifyPendingAfterReupload, parseArgs, countPendingAfterReupload};
