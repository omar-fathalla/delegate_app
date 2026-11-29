/**
 * TAS-251: delete "ghost" delegate link docs: device-only docs that old app
 * builds re-created after a delegate was deleted (docs/security/GHOST_DELEGATE_DOCS.md).
 *
 * A doc is a ghost when, under organizations/{org}/companies/{co}/delegates:
 *   - it has no name, national ID or phone (same field lists as
 *     functions/src/delegate_identity.ts, checked by a test), and
 *   - it has no status, no approvedRequestId and no subscription.
 * Nothing else is touched: no users docs, no Auth users, no other paths.
 *
 * Default: dry run, prints COUNTS ONLY. --apply needs --backup=<file.json>
 * (written BEFORE any delete, outside the repo, never overwritten; holds
 * path + data of every doc that will be deleted). Each doc is deleted on its
 * own and only if its updateTime has not changed since it was read; the
 * report counts deleted / skippedChanged / failed after the fact (TAS-440).
 * --rollback=<backup.json> puts the docs back (dry run unless --apply; a doc
 * that exists again is never overwritten).
 *   node scripts/cleanup-ghost-delegate-docs.js --project tashil-dev
 *   node scripts/cleanup-ghost-delegate-docs.js --project tashil-dev --apply --backup=/tmp/ghosts.json
 *   node scripts/cleanup-ghost-delegate-docs.js --project tashil-dev --rollback=/tmp/ghosts.json [--apply]
 * Prod needs --allow-prod-project=<id> and the user's written approval.
 */
const admin = require("firebase-admin");
const {parseArgs, assertTarget} = require("./p0-common");
const {writeBackup, deleteGuarded, restoreBackup, flagValue} = require("./doc-backup");

const SCRIPT = "cleanup-ghost-delegate-docs";

// Keep in sync with functions/src/delegate_identity.ts (a test compares them).
const NAME_FIELDS = ["fullName", "firstName", "middleName", "lastName", "name"];
const NATIONAL_ID_FIELDS = ["nationalityID", "nationalityId", "nationalId", "nationalID", "national_id", "idNumber"];
const PHONE_FIELDS = ["phoneNumber", "phone", "mobile", "mobileNumber"];

function filled(v) {
  if (typeof v === "string") return v.trim().length > 0;
  if (typeof v === "number") return Number.isFinite(v);
  return false;
}

/** @param {Record<string, unknown>} data */
function hasIdentity(data) {
  return [...NAME_FIELDS, ...NATIONAL_ID_FIELDS, ...PHONE_FIELDS].some((f) => filled(data[f]));
}

/**
 * @param {Record<string, unknown>} data delegate doc data
 * @return {"real"|"hasState"|"ghost"}
 */
function classifyDelegateDoc(data) {
  if (hasIdentity(data)) return "real";
  const sub = data.subscription;
  if (filled(data.status) || filled(data.approvedRequestId) ||
      (sub && typeof sub === "object" && Object.keys(sub).length)) return "hasState";
  return "ghost";
}

async function findGhosts(db) {
  const counts = {scanned: 0, notNested: 0, real: 0, hasState: 0, ghost: 0};
  const ghosts = [];
  const snap = await db.collectionGroup("delegates").get();
  for (const doc of snap.docs) {
    const company = doc.ref.parent.parent;
    if (!company || company.parent.id !== "companies") { counts.notNested++; continue; }
    counts.scanned++;
    const how = classifyDelegateDoc(doc.data());
    counts[how]++;
    if (how === "ghost") ghosts.push(doc);
  }
  return {counts, ghosts};
}

/**
 * @param {FirebaseFirestore.Firestore} db
 * @param {{apply: boolean, backup?: string, project?: string}} opts
 */
async function cleanup(db, opts) {
  const {counts, ghosts} = await findGhosts(db);
  counts.deleted = 0;
  if (!opts.apply) return counts;
  counts.backup = writeBackup(opts.backup, {project: opts.project, script: SCRIPT, docs: ghosts});
  Object.assign(counts, await deleteGuarded(db, ghosts));
  return counts;
}

/** @param {FirebaseFirestore.Firestore} db @param {{file: string, apply: boolean, project: string}} opts */
function rollback(db, opts) {
  return restoreBackup(db, {...opts, script: SCRIPT});
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const project = assertTarget(args);
  admin.initializeApp({projectId: project});
  const db = admin.firestore();
  const rb = flagValue(args.rest, "rollback");
  if (rb) {
    const r = await rollback(db, {file: rb, apply: args.apply, project});
    console.log(JSON.stringify({mode: args.apply ? "rollback-apply" : "rollback-dry-run", project, ...r}));
    return;
  }
  const c = await cleanup(db, {apply: args.apply, backup: flagValue(args.rest, "backup"), project});
  console.log(JSON.stringify({mode: args.apply ? "apply" : "dry-run", project, ...c}));
  if (c.failed) process.exitCode = 2;
}

if (require.main === module) main().catch((e) => { console.error(e.message); process.exit(1); });
module.exports = {cleanup, rollback, classifyDelegateDoc, hasIdentity, NAME_FIELDS, NATIONAL_ID_FIELDS, PHONE_FIELDS};
