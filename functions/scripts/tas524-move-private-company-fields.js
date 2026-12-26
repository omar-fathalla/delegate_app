/**
 * TAS-524: move the private company fields off every company doc into
 * organizations/{org}/companies/{co}/private/profile.
 *
 * The company doc is readable by every known identity (the chain catalog's
 * .exists and the chain-join template need it), so documentUrls (download
 * URLs with a token), commercialRegisterNumber, taxCardNumber, phone and
 * email move to a private doc that only super admin / tech support read.
 * Values are never deleted (user decision, TAS-522): they are copied first,
 * then removed from the company doc. Storage files are not touched.
 *
 * Dry-run by default: prints counts only (no names, numbers or URLs).
 *
 *   node scripts/tas524-move-private-company-fields.js --project tashil-dev
 *   node scripts/tas524-move-private-company-fields.js --project tashil-dev \
 *     --apply --backup ~/tas524-backup-tashil-dev.json
 *
 * Prod needs --allow-prod-project=practice-firebase-72df1, and only after the
 * user approved the dry-run counts in chat. --apply always needs --backup
 * (a local JSON file with the original values). The backup holds the real
 * values, so the script refuses a path inside the git repo (Grok review).
 *
 * Deploy order (Grok review): run --apply, then a dry-run on the same
 * project must print withAny = 0, conflicts = 0, retried = 0 and
 * failed = 0 before the rules go out. otherWithAny counts company docs
 * outside organizations/{org}/companies (the old root collection), which
 * this script does not move: otherWithAny > 0 blocks the rules deploy until
 * a decision is written on TAS-524 (move them too, or close the root read).
 * withAny counts every doc that still holds a value, conflicts included, so
 * a doc left with conflicting fields only keeps withAny above 0.
 *
 * Per company doc:
 *   1. private/profile is written with merge (only fields it does not hold
 *      yet). A field whose private value differs stays on the company doc
 *      and is reported as a conflict (no value is ever lost);
 *   2. the fields are removed from the company doc with FieldValue.delete(),
 *      with a lastUpdateTime precondition, so a concurrent write makes the
 *      doc retry on the next run instead of losing data.
 * A second run changes nothing (idempotent). The only trigger on a company
 * doc is autoLinkOnCompanyJoin (onCreate), so updates here start nothing.
 */
"use strict";

const {initializeApp} = require("firebase-admin/app");
const {FieldValue, getFirestore} = require("firebase-admin/firestore");
const fs = require("fs");
const {parseArgs, assertTarget, PROD_PROJECTS} = require("./p0-common");

const PRIVATE_FIELDS = [
  "documentUrls",
  "commercialRegisterNumber",
  "taxCardNumber",
  "phone",
  "email",
];

function isPresent(v) {
  if (v === undefined || v === null) return false;
  if (typeof v === "string") return v.trim() !== "";
  if (typeof v === "object") return Object.keys(v).length > 0;
  return true;
}

function same(a, b) {
  return JSON.stringify(a) === JSON.stringify(b);
}

/**
 * Pure plan for one company doc.
 * @param {Record<string, unknown>} company the company doc data
 * @param {Record<string, unknown>|undefined} existing private/profile data
 * @return {{fields: string[], toCopy: Record<string, unknown>,
 *   toRemove: string[], conflicts: string[]}}
 */
function planMove(company, existing) {
  const fields = [];
  const toCopy = {};
  const toRemove = [];
  const conflicts = [];
  const prev = existing || {};
  for (const f of PRIVATE_FIELDS) {
    if (!Object.prototype.hasOwnProperty.call(company || {}, f)) continue;
    const v = company[f];
    if (!isPresent(v)) {
      toRemove.push(f);
      continue;
    }
    fields.push(f);
    if (!Object.prototype.hasOwnProperty.call(prev, f)) toCopy[f] = v;
    else if (!same(prev[f], v)) {
      // Kept on the company doc (no value is ever lost) and reported.
      conflicts.push(f);
      continue;
    }
    toRemove.push(f);
  }
  return {fields, toCopy, toRemove, conflicts};
}

/**
 * What one company doc adds to the counts. withAny: the doc still holds a
 * value in one of the five fields (a conflict included); conflict: one of
 * them differs from private/profile and stays on the company doc.
 * @param {{fields: string[], conflicts: string[]}} plan from planMove
 * @return {{withAny: boolean, conflict: boolean}}
 */
function tallyPlan(plan) {
  return {withAny: plan.fields.length > 0, conflict: plan.conflicts.length > 0};
}

/** FAILED_PRECONDITION: the doc changed since we read it. */
const FAILED_PRECONDITION = 9;

/**
 * How one failed company-doc update is counted. Only a precondition miss is
 * a retry (the next run picks it up); anything else is a real failure.
 * @param {unknown} e the error from update()
 * @return {{kind: "retried"}|{kind: "failed", code: string}}
 */
function classifyUpdateError(e) {
  const code = e && typeof e === "object" ? e.code : undefined;
  if (code === FAILED_PRECONDITION || code === "failed-precondition") {
    return {kind: "retried"};
  }
  return {kind: "failed", code: code === undefined ? "unknown" : String(code)};
}

/**
 * Throws when the backup file would land inside the git repo (it holds the
 * real register / tax numbers, phones and download URLs with a token).
 * @param {string} backup the --backup path
 * @param {string} repoRoot absolute path of the repo root
 */
function assertBackupOutsideRepo(backup, repoRoot) {
  const path = require("path");
  const abs = path.resolve(backup);
  const root = path.resolve(repoRoot);
  if (abs === root || abs.startsWith(root + path.sep)) {
    throw new Error("--backup must be outside the git repo: " + abs);
  }
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  let backup = "";
  for (let i = 0; i < args.rest.length; i++) {
    const a = args.rest[i];
    if (a === "--backup") backup = args.rest[++i] || "";
    else if (a.startsWith("--backup=")) backup = a.slice(9);
    else if (a === "--help" || a === "-h") {
      console.log("See file header for usage.");
      return;
    } else throw new Error(`Unknown argument: ${a}`);
  }
  const project = assertTarget(args);
  if (args.apply && !backup) throw new Error("--apply needs --backup <file>.");
  if (backup) assertBackupOutsideRepo(backup, require("path").resolve(__dirname, "../.."));
  if (args.apply && backup && fs.existsSync(backup)) {
    throw new Error(`Backup file exists, refusing to overwrite: ${backup}`);
  }

  initializeApp({projectId: project});
  const db = getFirestore();

  const companies = await db.collectionGroup("companies").get();
  const counts = {
    companies: 0, withAny: 0, conflicts: 0, moved: 0, retried: 0, failed: 0,
    other: 0, otherWithAny: 0,
  };
  const failedCodes = {};
  for (const f of PRIVATE_FIELDS) counts[f] = 0;
  const saved = [];

  for (const snap of companies.docs) {
    // Only organizations/{org}/companies/{co}.
    if (snap.ref.parent.parent?.parent?.id !== "organizations") {
      // Not moved here; counted (no path, no values) so the dry-run shows it.
      counts.other++;
      if (PRIVATE_FIELDS.some((f) => isPresent(snap.get(f)))) counts.otherWithAny++;
      continue;
    }
    counts.companies++;
    const data = snap.data();
    const privRef = snap.ref.collection("private").doc("profile");
    const privSnap = await privRef.get();
    const plan = planMove(data, privSnap.exists ? privSnap.data() : undefined);
    // Counted before any skip (Grok review): a doc whose only fields left
    // are conflicts has nothing to remove, but it still holds private values.
    const tally = tallyPlan(plan);
    if (tally.withAny) counts.withAny++;
    for (const f of plan.fields) counts[f]++;
    if (tally.conflict) counts.conflicts++;
    if (!plan.toRemove.length || !args.apply) continue;

    saved.push({path: snap.ref.path, values: Object.fromEntries(
      plan.toRemove.map((f) => [f, data[f] ?? null]))});
    fs.writeFileSync(backup, JSON.stringify(saved, null, 2), {mode: 0o600});

    if (Object.keys(plan.toCopy).length) {
      await privRef.set({...plan.toCopy, movedBy: "tas524", movedAt: FieldValue.serverTimestamp()},
        {merge: true});
    }
    try {
      await snap.ref.update(
        Object.fromEntries(plan.toRemove.map((f) => [f, FieldValue.delete()])),
        {lastUpdateTime: snap.updateTime},
      );
      counts.moved++;
    } catch (e) {
      // Changed since we read it: the copy is kept; the next run retries.
      // Any other error is a failure, counted by its code only.
      const r = classifyUpdateError(e);
      if (r.kind === "retried") counts.retried++;
      else {
        counts.failed++;
        failedCodes[r.code] = (failedCodes[r.code] || 0) + 1;
      }
    }
  }

  console.log(JSON.stringify({
    project,
    prod: PROD_PROJECTS.has(project),
    mode: args.apply ? "apply" : "dry-run",
    ...counts,
    failedCodes,
  }));
  if (counts.failed > 0) process.exitCode = 1;
}

module.exports = {
  PRIVATE_FIELDS, planMove, tallyPlan, classifyUpdateError, assertBackupOutsideRepo,
};

if (require.main === module) {
  main().catch((e) => {
    console.error(e.message || e);
    process.exit(1);
  });
}
