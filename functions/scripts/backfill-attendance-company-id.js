/**
 * TAS-828: backfill `companyId` on attendance logs that carry only
 * `companyUID`, so the branches tab of a company user (TAS-570, query
 * `companyId == company`) finds the old days too.
 *
 * Rules (Grok review on TAS-828):
 * - Writes `companyId = companyUID` with the RAW value (no trim), only when
 *   `companyId` is absent or "" and `companyUID` is a non-empty string.
 * - `companyUID` with spaces around it, a non-string `companyUID`, and
 *   `mismatch` (both set and different) go to the report and are never written.
 * - Each write has a `lastUpdateTime` precondition (a log changed since the
 *   read is skipped and counted).
 * - Any write fires `onAttendanceLogWritten`; a log whose `verifiedFor` is
 *   missing gets the server's geofence verdict on that write. The dry run
 *   counts those (`wouldReverify`). The backup keeps the old verdict fields,
 *   and `--restore` puts `companyId` back; verdict fields the trigger wrote
 *   after the backfill stay (the restore write fires the trigger again).
 *
 * Dry run is the default (read-only). Writing needs --apply and --backup;
 * production also needs --allow-prod-project=practice-firebase-72df1 (only
 * after the user's written go) and --expect <count of logs to write>.
 *
 *   node scripts/backfill-attendance-company-id.js --project tashil-dev
 *   node scripts/backfill-attendance-company-id.js --project practice-firebase-72df1 \
 *     --gcloud-account <account>            # read-only count
 *   node scripts/backfill-attendance-company-id.js --project tashil-dev --apply \
 *     --backup /tmp/tas828-backup.jsonl
 *   node scripts/backfill-attendance-company-id.js --project tashil-dev --apply \
 *     --restore /tmp/tas828-backup.jsonl
 *
 * Output: counts, chain ids, months and doc ids only (no people or devices).
 */
const {initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const fs = require("fs");
const path = require("path");
const {execFileSync} = require("child_process");

const PROD = "practice-firebase-72df1";
const KNOWN_PROJECTS = new Set(["tashil-dev", PROD]);
const BATCH_SIZE = 400;
const VERDICT_FIELDS = [
  "verifiedFor", "verifiedDistanceMeters", "verifiedInsideBranch", "verifiedBranchRadius",
  "verifiedReason", "verifiedAt", "checkOutOutsideBranch",
];

/**
 * @param {Record<string, unknown>} data
 * @return {{status: "has_company_id"|"no_company"|"non_string"|"untrimmed"|"mismatch"|"backfill"|"same",
 *   patch?: {companyId: string}}}
 */
function planRecord(data) {
  const id = data.companyId;
  const uid = data.companyUID;
  const idSet = typeof id === "string" ? id !== "" : id != null;
  if (uid === undefined || uid === null || uid === "") return {status: idSet ? "has_company_id" : "no_company"};
  if (typeof uid !== "string") return {status: idSet ? "has_company_id" : "non_string"};
  if (idSet) return {status: id === uid ? "same" : "mismatch"};
  if (uid.trim() !== uid || uid.trim() === "") return {status: "untrimmed"};
  return {status: "backfill", patch: {companyId: uid}};
}

/** True when the trigger would recompute the check-in verdict on any write. */
function wouldReverify(data) {
  return typeof data.verifiedFor !== "string" || data.verifiedFor === "";
}

function previousOf(data) {
  const out = {companyId: Object.prototype.hasOwnProperty.call(data, "companyId") ? data.companyId : null};
  for (const k of VERDICT_FIELDS) {
    if (Object.prototype.hasOwnProperty.call(data, k)) {
      const v = data[k];
      out[k] = v && typeof v.toDate === "function" ? {__ts: v.toDate().toISOString()} : v;
    }
  }
  return out;
}

function newReport(meta) {
  return {
    ...meta, scanned: 0,
    counts: {has_company_id: 0, same: 0, no_company: 0, non_string: 0, untrimmed: 0, mismatch: 0, backfill: 0},
    backfillByOrgMonth: {}, wouldReverify: 0, examples: {mismatch: [], non_string: [], untrimmed: []},
    written: 0, skipped: {},
  };
}

function tally(report, docId, data, plan, maxExamples) {
  report.scanned++;
  report.counts[plan.status]++;
  if (plan.status === "backfill") {
    const ts = data.timestamp;
    const month = ts && typeof ts.toDate === "function" ? ts.toDate().toISOString().slice(0, 7) : "unknown";
    const key = `${typeof data.organizationId === "string" ? data.organizationId : "-"} ${month}`;
    report.backfillByOrgMonth[key] = (report.backfillByOrgMonth[key] || 0) + 1;
    if (wouldReverify(data)) report.wouldReverify++;
  }
  const bucket = report.examples[plan.status];
  if (bucket && bucket.length < maxExamples) bucket.push(docId);
}

function parseArgs(argv) {
  const out = {project: "", apply: false, allowProd: "", gcloudAccount: "", backup: "", restore: "",
    report: "", collection: "attendance_logs", pageSize: 500, examples: 10, expect: null};
  const val = (i) => {
    if (i >= argv.length) throw new Error(`Missing value for ${argv[i - 1]}`);
    return argv[i];
  };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--apply") out.apply = true;
    else if (a === "--dry-run") out.apply = false;
    else if (a.startsWith("--allow-prod-project=")) out.allowProd = a.slice(21).trim();
    else if (a === "--project") out.project = val(++i).trim().toLowerCase();
    else if (a === "--gcloud-account") out.gcloudAccount = val(++i).trim();
    else if (a === "--backup") out.backup = val(++i);
    else if (a === "--restore") out.restore = val(++i);
    else if (a === "--report") out.report = val(++i);
    else if (a === "--collection") out.collection = val(++i);
    else if (a === "--page-size") out.pageSize = Math.max(1, Math.min(1000, Number(val(++i)) || 500));
    else if (a === "--examples") out.examples = Math.max(0, Number(val(++i)) || 0);
    else if (a === "--expect") out.expect = Number(val(++i));
    else throw new Error(`Unknown option ${a}`);
  }
  if (!out.project) throw new Error("--project is required (no default project).");
  if (!KNOWN_PROJECTS.has(out.project)) throw new Error(`Refusing unknown project "${out.project}".`);
  if (!["attendance_logs", "attendance_logs_testing"].includes(out.collection)) {
    throw new Error(`Refusing collection "${out.collection}".`);
  }
  if (out.apply) {
    if (out.project === PROD && out.allowProd !== PROD) {
      throw new Error(`--apply on ${PROD} needs --allow-prod-project=${PROD} (user's written go).`);
    }
    if (out.project === PROD && !out.restore && !Number.isInteger(out.expect)) {
      throw new Error(`--apply on ${PROD} needs --expect <count from the dry run>.`);
    }
    if (!out.restore && !out.backup) throw new Error("--apply needs --backup <new file>.");
  }
  return out;
}

function initDb(args) {
  if (args.gcloudAccount) {
    const {Firestore} = require("@google-cloud/firestore");
    const {OAuth2Client} = require("google-auth-library");
    const authClient = new OAuth2Client();
    authClient.setCredentials({
      access_token: execFileSync("gcloud",
          ["auth", "print-access-token", `--account=${args.gcloudAccount}`]).toString().trim(),
    });
    return new Firestore({projectId: args.project, authClient});
  }
  initializeApp({projectId: args.project});
  return getFirestore();
}

/** Commits a batch with lastUpdateTime preconditions; per-doc retry on failure. */
async function writeRows(db, rows, report) {
  if (!rows.length) return;
  const batch = db.batch();
  for (const r of rows) batch.update(db.doc(r.path), r.patch, {lastUpdateTime: r.updateTime});
  try {
    await batch.commit();
    report.written += rows.length;
    return;
  } catch (e) {
    // One changed doc fails the whole batch: retry one by one.
  }
  for (const r of rows) {
    try {
      await db.doc(r.path).update(r.patch, {lastUpdateTime: r.updateTime});
      report.written++;
    } catch (e) {
      const reason = /precondition|FAILED_PRECONDITION|9 /i.test(String(e && e.message)) ?
        "changed_since_read" : "write_error";
      report.skipped[reason] = (report.skipped[reason] || 0) + 1;
    }
  }
}

async function runScan(db, args) {
  const runId = `tas828-${new Date().toISOString().replace(/[-:.]/g, "")}`;
  const report = newReport({runId, project: args.project, collection: args.collection,
    mode: args.apply ? "apply" : "dry-run", startedAt: new Date().toISOString()});
  if (args.apply && fs.existsSync(args.backup)) throw new Error(`Backup ${args.backup} exists: use a new file.`);
  const col = db.collection(args.collection);
  const pending = [];
  let startAfter = "";
  for (;;) {
    let q = col.orderBy("__name__").limit(args.pageSize)
        .select("companyId", "companyUID", "organizationId", "timestamp", ...VERDICT_FIELDS);
    if (startAfter) q = q.startAfter(col.doc(startAfter));
    const page = await q.get();
    if (page.empty) break;
    for (const d of page.docs) {
      const data = d.data();
      const plan = planRecord(data);
      tally(report, d.id, data, plan, args.examples);
      if (plan.status === "backfill") {
        pending.push({path: d.ref.path, patch: plan.patch, previous: previousOf(data), updateTime: d.updateTime});
      }
    }
    startAfter = page.docs[page.docs.length - 1].id;
    if (page.size < args.pageSize) break;
  }
  if (args.apply) {
    if (Number.isInteger(args.expect) && args.expect !== pending.length) {
      throw new Error(`--expect ${args.expect} but ${pending.length} logs to write: nothing written.`);
    }
    for (let i = 0; i < pending.length; i += BATCH_SIZE) {
      const chunk = pending.slice(i, i + BATCH_SIZE);
      fs.appendFileSync(args.backup,
          chunk.map((r) => JSON.stringify({path: r.path, previous: r.previous, written: r.patch})).join("\n") + "\n");
      await writeRows(db, chunk, report);
    }
  }
  report.finishedAt = new Date().toISOString();
  return report;
}

/** Puts `companyId` back to what it was (deleted when it was absent). */
async function runRestore(db, args) {
  const {FieldValue} = require("@google-cloud/firestore");
  const lines = fs.readFileSync(args.restore, "utf8").split("\n").filter(Boolean);
  const report = {project: args.project, mode: args.apply ? "restore-apply" : "restore-dry-run",
    entries: lines.length, restorable: 0, restored: 0, skipped: {}};
  for (const line of lines) {
    const e = JSON.parse(line);
    const snap = await db.doc(e.path).get();
    const cur = snap.exists ? snap.data() : null;
    if (!cur || cur.companyId !== e.written.companyId) {
      report.skipped.changed_after_backfill = (report.skipped.changed_after_backfill || 0) + 1;
      continue;
    }
    report.restorable++;
    if (args.apply) {
      const prev = e.previous.companyId;
      await db.doc(e.path).update({companyId: prev === null ? FieldValue.delete() : prev},
          {lastUpdateTime: snap.updateTime});
      report.restored++;
    }
  }
  return report;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const db = initDb(args);
  const report = args.restore ? await runRestore(db, args) : await runScan(db, args);
  const reportPath = args.report || path.join("/tmp", `${report.runId || "tas828-restore"}-report.json`);
  fs.writeFileSync(reportPath, JSON.stringify(report, null, 2));
  const summary = {...report};
  delete summary.examples;
  console.log(JSON.stringify(summary, null, 2));
  console.log(`report: ${reportPath}`);
}

if (require.main === module) {
  main().catch((e) => {
    console.error(e && e.message ? e.message : e);
    process.exit(1);
  });
}

module.exports = {planRecord, wouldReverify, previousOf, newReport, tally, parseArgs};
