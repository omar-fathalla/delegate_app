/**
 * TAS-570: read-only count of attendance logs that carry `companyUID` but no
 * `companyId`. The branches screen of a company-bound account now filters on
 * `companyId`, so such a log would drop out of that screen (older days).
 * If the count is 0 nothing else is needed; otherwise a backfill ticket.
 *
 * Never writes. Prints counts only (per chain, per month): no names, phones,
 * delegate ids or doc ids.
 *
 *   node scripts/tas570-count-legacy-attendance.js --project tashil-dev
 *   # production: only after the user's written go for this read
 *   node scripts/tas570-count-legacy-attendance.js --project practice-firebase-72df1 \
 *     --allow-prod-project=practice-firebase-72df1
 *
 * Options: --collection (default attendance_logs), --page-size (default 1000).
 */
const {initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const PROD = "practice-firebase-72df1";
const KNOWN_PROJECTS = new Set(["tashil-dev", PROD]);

/** @param {unknown} v @return {string} */
function str(v) {
  return typeof v === "string" ? v.trim() : "";
}

/**
 * @param {Record<string, unknown>} d
 * @return {"legacy"|"both"|"companyIdOnly"|"none"}
 */
function classifyAttendanceCompany(d) {
  const uid = str(d.companyUID);
  const id = str(d.companyId);
  if (uid && !id) return "legacy";
  if (uid && id) return "both";
  if (id) return "companyIdOnly";
  return "none";
}

/** @param {unknown} ts @return {string} YYYY-MM or "(no timestamp)" */
function monthOf(ts) {
  if (ts && typeof ts.toDate === "function") return ts.toDate().toISOString().slice(0, 7);
  return "(no timestamp)";
}

/** @param {string[]} argv */
function parseArgs(argv) {
  const out = {project: "", allowProd: "", collection: "attendance_logs", pageSize: 1000};
  const val = (i) => {
    if (i >= argv.length) throw new Error(`Missing value for ${argv[i - 1]}`);
    return argv[i];
  };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a.startsWith("--allow-prod-project=")) out.allowProd = a.slice(21).trim();
    else if (a === "--project") out.project = val(++i).trim().toLowerCase();
    else if (a === "--collection") out.collection = val(++i);
    else if (a === "--page-size") out.pageSize = Math.max(1, Math.min(5000, Number(val(++i)) || 1000));
    else throw new Error(`Unknown option ${a}`);
  }
  if (!out.project) throw new Error("--project is required (no default project).");
  if (!KNOWN_PROJECTS.has(out.project)) throw new Error(`Refusing unknown project "${out.project}".`);
  if (out.project === PROD && out.allowProd !== PROD) {
    throw new Error(`Reading ${PROD} needs --allow-prod-project=${PROD} (user's written go).`);
  }
  if (!["attendance_logs", "attendance_logs_testing"].includes(out.collection)) {
    throw new Error(`Refusing collection "${out.collection}".`);
  }
  return out;
}

/**
 * @param {FirebaseFirestore.Firestore} db
 * @param {{collection: string, pageSize: number}} args
 */
async function countLegacy(db, args) {
  const totals = {scanned: 0, legacy: 0, both: 0, companyIdOnly: 0, none: 0};
  /** @type {Record<string, Record<string, number>>} chain → month → legacy count */
  const legacyByChain = {};
  let last = null;
  for (;;) {
    let q = db.collection(args.collection)
        .select("companyUID", "companyId", "organizationId", "organizationUID", "timestamp")
        .orderBy("__name__")
        .limit(args.pageSize);
    if (last) q = q.startAfter(last);
    const snap = await q.get();
    if (snap.empty) break;
    for (const doc of snap.docs) {
      const d = doc.data();
      const kind = classifyAttendanceCompany(d);
      totals.scanned++;
      totals[kind]++;
      if (kind === "legacy") {
        const chain = str(d.organizationId) || str(d.organizationUID) || "(no chain)";
        const month = monthOf(d.timestamp);
        legacyByChain[chain] = legacyByChain[chain] || {};
        legacyByChain[chain][month] = (legacyByChain[chain][month] || 0) + 1;
      }
    }
    last = snap.docs[snap.docs.length - 1];
    if (snap.size < args.pageSize) break;
  }
  return {totals, legacyByChain};
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  initializeApp({projectId: args.project});
  const result = await countLegacy(getFirestore(), args);
  console.log(JSON.stringify({project: args.project, collection: args.collection, ...result}, null, 2));
}

if (require.main === module) {
  main().catch((e) => {
    console.error(e.message || e);
    process.exit(1);
  });
}

module.exports = {classifyAttendanceCompany, monthOf, parseArgs, countLegacy};
