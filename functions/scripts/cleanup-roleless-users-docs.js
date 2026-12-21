/**
 * TAS-439: delete the role-less users/{uid} docs that old store builds
 * (<= 1.14.2) created when a delegate uploaded or removed a profile photo
 * (user_profile_screen.dart set-merges users/{uid} BEFORE the delegate doc,
 * and the delegate doc is only written when it exists). New builds only
 * update an existing users doc (TAS-72), so they no longer create these.
 *
 * A users doc is a candidate only when its role is missing, '' or not a
 * string (same as roleOf() in firestore.rules) AND every key is on
 * ALLOWED_KEYS. Then, by the delegate docs with the same id (collection
 * group `delegates`, matched by doc id or `uid` field):
 *   onlyTimestamp  no photo value at all (old "remove photo")  -> delete
 *   photoMatches   every photo URL is also on a delegate doc   -> delete
 *   photoDiffers   a photo URL no delegate doc holds           -> keep
 *   noDelegateDoc  has a photo, no delegate doc with that id   -> keep
 * Any other key (a name, phoneNumber, fcmToken, ...) -> extraKeys, keep.
 * Nothing else is touched: no delegate docs, no Auth users, no Storage.
 *
 * Default: dry run, prints counts (and the ids of the kept docs with
 * --list-kept). --apply needs --backup=<file.json> (written BEFORE any
 * delete, never overwritten). Each doc is deleted on its own, only if it has
 * not changed since it was read. --rollback=<backup.json> puts docs back
 * (dry run unless --apply; never overwrites a doc that exists again).
 *   node scripts/cleanup-roleless-users-docs.js --project tashil-dev
 *   node scripts/cleanup-roleless-users-docs.js --project tashil-dev --apply --backup=/tmp/roleless.json
 *   node scripts/cleanup-roleless-users-docs.js --project tashil-dev --rollback=/tmp/roleless.json [--apply]
 * Prod needs --allow-prod-project=<id>, --expect=<toDelete from the dry run>
 * and the user's written approval, and
 * only after the forced update (TAS-66) is on (see README-roleless-users-cleanup.md).
 */
const {initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const {parseArgs, assertTarget} = require("./p0-common");
const {writeBackup, deleteGuarded, restoreBackup, checkExpect, flagValue} = require("./doc-backup");

const SCRIPT = "cleanup-roleless-users-docs";
const PHOTO_KEYS = ["photoURL", "profileImageUrl", "personalPhotoURL"];
const ALLOWED_KEYS = new Set([...PHOTO_KEYS, "profileImagePath", "updatedAt", "uid", "role"]);
const KEEP = new Set(["photoDiffers", "noDelegateDoc", "extraKeys"]);

/** @param {unknown} role @return {boolean} same as roleOf(d) == '' in firestore.rules */
function isRoleless(role) {
  return typeof role !== "string" || role === "";
}

/** @param {unknown} v @return {string} */
function url(v) {
  return typeof v === "string" ? v.trim() : "";
}

/** @param {Record<string, unknown>} d @return {Set<string>} every photo URL a delegate doc holds */
function delegatePhotos(d) {
  const out = new Set(PHOTO_KEYS.map((k) => url(d[k])).filter(Boolean));
  if (Array.isArray(d.documents)) {
    for (const e of d.documents) {
      if (e && typeof e === "object" && e.documentKey === "personalPhoto" && url(e.documentURL)) {
        out.add(url(e.documentURL));
      }
    }
  }
  return out;
}

/**
 * @param {Record<string, unknown>} data users doc
 * @param {Set<string>|undefined} photos URLs on this uid's delegate docs (undefined = no delegate doc)
 * @return {"hasRole"|"extraKeys"|"onlyTimestamp"|"photoMatches"|"photoDiffers"|"noDelegateDoc"}
 */
function classifyUsersDoc(data, photos) {
  if (!isRoleless(data.role)) return "hasRole";
  if (Object.keys(data).some((k) => !ALLOWED_KEYS.has(k))) return "extraKeys";
  if (data.uid !== undefined && typeof data.uid !== "string") return "extraKeys";
  if (data.role !== undefined && data.role !== "") return "extraKeys"; // role: null / number: odd, keep
  const own = PHOTO_KEYS.map((k) => url(data[k])).filter(Boolean);
  if (!own.length) return "onlyTimestamp";
  if (!photos) return "noDelegateDoc";
  return own.every((u) => photos.has(u)) ? "photoMatches" : "photoDiffers";
}

/** @param {FirebaseFirestore.Firestore} db @return {Promise<Map<string, Set<string>>>} */
async function delegatePhotoIndex(db) {
  const index = new Map();
  const snap = await db.collectionGroup("delegates").get();
  for (const doc of snap.docs) {
    const d = doc.data();
    const ids = new Set([doc.id, url(d.uid)].filter(Boolean));
    for (const id of ids) {
      if (!index.has(id)) index.set(id, new Set());
      for (const u of delegatePhotos(d)) index.get(id).add(u);
    }
  }
  return index;
}

/** @param {FirebaseFirestore.Firestore} db */
async function scan(db) {
  const counts = {scanned: 0, hasRole: 0, roleless: 0, extraKeys: 0, onlyTimestamp: 0,
    photoMatches: 0, photoDiffers: 0, noDelegateDoc: 0, toDelete: 0};
  const toDelete = []; const kept = {photoDiffers: [], noDelegateDoc: [], extraKeys: []};
  const index = await delegatePhotoIndex(db);
  const snap = await db.collection("users").get();
  for (const doc of snap.docs) {
    counts.scanned++;
    const how = classifyUsersDoc(doc.data(), index.get(doc.id));
    counts[how]++;
    if (how === "hasRole") continue;
    counts.roleless++;
    if (KEEP.has(how)) kept[how].push(doc.id);
    else { toDelete.push(doc); counts.toDelete++; }
  }
  return {counts, toDelete, kept};
}

/**
 * @param {FirebaseFirestore.Firestore} db
 * @param {{apply: boolean, backup?: string, project?: string, listKept?: boolean, expect?: string}} opts
 */
async function cleanup(db, opts) {
  const {counts, toDelete, kept} = await scan(db);
  const out = {...counts, deleted: 0};
  if (opts.listKept) out.kept = kept;
  if (!opts.apply) return out;
  checkExpect({apply: true, project: opts.project, expect: opts.expect, count: toDelete.length});
  out.backup = writeBackup(opts.backup, {project: opts.project, script: SCRIPT, docs: toDelete});
  Object.assign(out, await deleteGuarded(db, toDelete, out.backup));
  return out;
}

/** @param {FirebaseFirestore.Firestore} db @param {{file: string, apply: boolean, project: string}} opts */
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
    const r = await rollback(db, {file: rb, apply: args.apply, project});
    console.log(JSON.stringify({mode: args.apply ? "rollback-apply" : "rollback-dry-run", project, ...r}));
    return;
  }
  const c = await cleanup(db, {
    apply: args.apply, backup: flagValue(args.rest, "backup"), project,
    listKept: args.rest.includes("--list-kept"), expect: flagValue(args.rest, "expect"),
  });
  console.log(JSON.stringify({mode: args.apply ? "apply" : "dry-run", project, ...c}, null, 2));
  if (c.failed) process.exitCode = 2;
}

if (require.main === module) main().catch((e) => { console.error(e.message); process.exit(1); });
module.exports = {cleanup, rollback, classifyUsersDoc, delegatePhotos, isRoleless, ALLOWED_KEYS};
