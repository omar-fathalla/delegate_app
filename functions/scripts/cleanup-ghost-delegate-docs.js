/**
 * TAS-251: delete "ghost" delegate link docs: device-only docs that old app
 * builds re-created after a delegate was deleted (docs/security/GHOST_DELEGATE_DOCS.md).
 *
 * A doc is a ghost when, under organizations/{org}/companies/{co}/delegates:
 *   - it has no name, national ID or phone (same field lists as
 *     functions/src/delegate_identity.ts, checked by a test), and
 *   - it has no status, no approvedRequestId and no subscription.
 * TAS-440: a ghost whose id also has a live copy WITHOUT a `uid` field is
 * kept (ghostLiveNoUid, ids with --list-kept): onDelegateLinkDeleted only
 * finds live copies by `uid`, so deleting it would wipe a working delegate's
 * device binding and sessions. Backfill `uid` on that copy first.
 * The script deletes only delegate docs; the trigger may then delete
 * deviceBindings/{id} and (dev code) users/{id}: both are in the backup
 * ("related") and come back with --rollback ... --include-related, only for
 * ghosts this run really deleted. Run a rollback soon after the apply: a
 * binding cleared later on purpose would otherwise come back.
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
 *   node scripts/cleanup-ghost-delegate-docs.js --project tashil-dev --rollback=/tmp/ghosts.json [--include-related] [--apply]
 * Prod needs --allow-prod-project=<id>, --expect=<toDelete from the dry run>
 * and the user's written approval. Rollback restores only paths listed in
 * <backup>.deleted (what this run really deleted).
 */
const {initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const {parseArgs, assertTarget} = require("./p0-common");
const {writeBackup, deleteGuarded, restoreBackup, checkExpect, flagValue} = require("./doc-backup");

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

const DELETED_STATUSES = new Set(["deleted", "removed", "archived"]); // delegate_identity.ts

/** @param {string} id same as stableDelegateAuthUid in delegate_login_logic.ts */
function authUidFor(id) {
  if (id.length > 0 && id.length <= 128) return id;
  return require("crypto").createHash("sha256").update(id).digest("hex");
}

/**
 * TAS-440: what onDelegateLinkDeleted will do after this ghost is deleted.
 * It looks for other live copies of the id by the `uid` field only (a ghost
 * has no phone), so a live copy without `uid` is missed and the delegate's
 * device binding, sessions (and on dev users/{id}) would be wiped.
 * @param {string} id
 * @param {{id: string, data: Record<string, unknown>}[]} copies other docs (nested or not) with this id
 * @return {"ghost"|"ghostLiveByUid"|"ghostLiveNoUid"}
 */
function classifyGhost(id, copies) {
  const live = copies.filter((c) => hasIdentity(c.data) &&
    !DELETED_STATUSES.has(String(c.data.status ?? "").trim().toLowerCase()));
  if (!live.length) return "ghost";
  return live.some((c) => c.data.uid === id) ? "ghostLiveByUid" : "ghostLiveNoUid";
}

async function findGhosts(db) {
  const counts = {scanned: 0, notNested: 0, real: 0, hasState: 0, ghost: 0, ghostLiveByUid: 0, ghostLiveNoUid: 0};
  const ghosts = []; const keptNoUid = [];
  const snap = await db.collectionGroup("delegates").get();
  const byId = new Map();
  const nested = [];
  for (const doc of snap.docs) {
    const company = doc.ref.parent.parent;
    // Every copy (nested or not) counts as a possible live copy of the id:
    // the trigger looks for `uid` matches on any delegates path (TAS-440).
    if (!byId.has(doc.id)) byId.set(doc.id, []);
    byId.get(doc.id).push(doc);
    if (!company || company.parent.id !== "companies") { counts.notNested++; continue; }
    nested.push(doc);
  }
  for (const doc of nested) {
    counts.scanned++;
    const how = classifyDelegateDoc(doc.data());
    if (how !== "ghost") { counts[how]++; continue; }
    const others = byId.get(doc.id).filter((d) => d.ref.path !== doc.ref.path).map((d) => ({id: d.id, data: d.data()}));
    const g = classifyGhost(doc.id, others);
    counts[g]++;
    if (g === "ghostLiveNoUid") keptNoUid.push(doc.ref.path);
    else ghosts.push(doc);
  }
  counts.toDelete = ghosts.length;
  return {counts, ghosts, keptNoUid};
}

/**
 * @param {FirebaseFirestore.Firestore} db
 * @param {{apply: boolean, backup?: string, project?: string, expect?: string, listKept?: boolean}} opts
 */
async function cleanup(db, opts) {
  const {counts, ghosts, keptNoUid} = await findGhosts(db);
  counts.deleted = 0;
  if (opts.listKept) counts.keptLiveNoUid = keptNoUid;
  if (!opts.apply) return counts;
  checkExpect({apply: true, project: opts.project, expect: opts.expect, count: ghosts.length});
  // Docs the trigger may delete because of these deletes; kept in the backup.
  const ids = [...new Set(ghosts.map((d) => d.id))];
  const related = [];
  for (const id of ids) {
    const forPaths = ghosts.filter((d) => d.id === id).map((d) => d.ref.path);
    for (const p of [`users/${id}`, `deviceBindings/${authUidFor(id)}`]) {
      related.push({snap: await db.doc(p).get(), for: forPaths});
    }
  }
  counts.backup = writeBackup(opts.backup, {project: opts.project, script: SCRIPT, docs: ghosts, related});
  Object.assign(counts, await deleteGuarded(db, ghosts, counts.backup));
  return counts;
}

/**
 * @param {FirebaseFirestore.Firestore} db
 * @param {{file: string, apply: boolean, project: string, includeRelated?: boolean}} opts
 */
function rollback(db, opts) {
  return restoreBackup(db, {...opts, script: SCRIPT});
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const project = assertTarget(args);
  initializeApp({projectId: project});
  const db = getFirestore();
  const rb = flagValue(args.rest, "rollback");
  if (rb) {
    const r = await rollback(db, {file: rb, apply: args.apply, project,
      includeRelated: args.rest.includes("--include-related")});
    console.log(JSON.stringify({mode: args.apply ? "rollback-apply" : "rollback-dry-run", project, ...r}));
    return;
  }
  const c = await cleanup(db, {apply: args.apply, backup: flagValue(args.rest, "backup"), project,
    expect: flagValue(args.rest, "expect"), listKept: args.rest.includes("--list-kept")});
  console.log(JSON.stringify({mode: args.apply ? "apply" : "dry-run", project, ...c}));
  if (c.failed) process.exitCode = 2;
}

if (require.main === module) main().catch((e) => { console.error(e.message); process.exit(1); });
module.exports = {cleanup, rollback, classifyDelegateDoc, classifyGhost, hasIdentity, NAME_FIELDS, NATIONAL_ID_FIELDS, PHONE_FIELDS};
