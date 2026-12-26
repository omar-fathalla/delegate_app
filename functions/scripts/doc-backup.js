/**
 * TAS-439 / TAS-440: shared backup, guarded delete and rollback for the
 * one-off Firestore cleanup scripts. Not imported by index.js, not deployed.
 *
 * Backup file (JSON, mode 0600, never overwritten):
 *   {project, takenAt, script, docs: [{path, createTime, updateTime, data}], related: [...]}
 * plus <backup>.deleted: one path per line, appended as each delete succeeds.
 * Values that JSON cannot hold are tagged so rollback can rebuild them:
 *   Timestamp -> {_ts: ISO}, GeoPoint -> {_geo: [lat, lng]},
 *   DocumentReference -> {_ref: path}, Bytes -> {_bytes: base64}.
 */
const fs = require("fs");
const path = require("path");
const {GeoPoint, Timestamp} = require("firebase-admin/firestore");
const {PROD_PROJECTS} = require("./p0-common");

const TAGS = ["_ts", "_geo", "_ref", "_bytes"];

/** @param {unknown} v @return {unknown} */
function toJson(v) {
  const fsx = require("firebase-admin/firestore");
  if (v instanceof fsx.Timestamp) return {_ts: v.toDate().toISOString()};
  if (v instanceof fsx.GeoPoint) return {_geo: [v.latitude, v.longitude]};
  if (v instanceof fsx.DocumentReference) return {_ref: v.path};
  if (Buffer.isBuffer(v) || v instanceof Uint8Array) return {_bytes: Buffer.from(v).toString("base64")};
  if (Array.isArray(v)) return v.map(toJson);
  if (v && typeof v === "object") {
    const keys = Object.keys(v);
    if (keys.length === 1 && TAGS.includes(keys[0])) {
      throw new Error(`Field map uses a reserved backup tag (${keys[0]}); refusing to back it up.`);
    }
    return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, toJson(x)]));
  }
  return v;
}

/**
 * @param {unknown} v
 * @param {FirebaseFirestore.Firestore} db
 * @return {unknown}
 */
function fromJson(v, db) {
  if (Array.isArray(v)) return v.map((x) => fromJson(x, db));
  if (v && typeof v === "object") {
    const keys = Object.keys(v);
    if (keys.length === 1) {
      const [k] = keys; const x = v[k];
      if (k === "_ts") return Timestamp.fromDate(new Date(x));
      if (k === "_geo") return new GeoPoint(x[0], x[1]);
      if (k === "_ref") return db.doc(x);
      if (k === "_bytes") return Buffer.from(x, "base64");
    }
    return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, fromJson(x, db)]));
  }
  return v;
}

/** @param {FirebaseFirestore.DocumentSnapshot} d */
function snapJson(d) {
  return {
    path: d.ref.path,
    createTime: d.createTime.toDate().toISOString(),
    updateTime: d.updateTime.toDate().toISOString(),
    data: toJson(d.data()),
  };
}

/** @param {string} backupAbs @return {string} the deleted-paths log next to the backup */
function deletedLogPath(backupAbs) {
  return `${backupAbs}.deleted`;
}

/**
 * Writes the backup BEFORE any delete, and creates the empty deleted-paths
 * log next to it. Refuses an existing file for either.
 * `related` (TAS-440) are docs a trigger may delete or change because of
 * these deletes (users/{id}, deviceBindings/{id}); only existing ones are kept.
 * Each one names, in `for`, the doc paths it belongs to: rollback restores it
 * only when one of those was really deleted by this run.
 * @param {string} file
 * @param {{project?: string, script: string, docs: FirebaseFirestore.QueryDocumentSnapshot[],
 *   related?: {snap: FirebaseFirestore.DocumentSnapshot, for: string[]}[]}} what
 * @return {string} absolute path
 */
function writeBackup(file, what) {
  if (!file) throw new Error("--apply needs --backup=<file.json>.");
  const abs = path.resolve(file);
  const body = JSON.stringify({
    project: what.project || "", script: what.script, takenAt: new Date().toISOString(),
    docs: what.docs.map(snapJson),
    related: (what.related || []).filter((r) => r.snap.exists).map((r) => ({...snapJson(r.snap), for: r.for})),
  }, null, 2);
  for (const f of [abs, deletedLogPath(abs)]) {
    if (fs.existsSync(f)) throw new Error(`Refusing to overwrite existing backup file: ${f}`);
  }
  fs.writeFileSync(abs, body, {flag: "wx", mode: 0o600});
  fs.writeFileSync(deletedLogPath(abs), "", {flag: "wx", mode: 0o600});
  return abs;
}

/**
 * Deletes each doc on its own, only if it has not changed since it was read.
 * Counts only what really happened, and appends every path it really deleted
 * to the backup's deleted-paths log (rollback restores only those).
 * @param {FirebaseFirestore.Firestore} db
 * @param {FirebaseFirestore.QueryDocumentSnapshot[]} docs
 * @param {string} [backupAbs] backup written by writeBackup
 * @return {Promise<{deleted: number, skippedChanged: number, alreadyGone: number, failed: number, failedPaths: string[], logFailed: number, logFailedPaths: string[]}>}
 */
async function deleteGuarded(db, docs, backupAbs) {
  const out = {deleted: 0, skippedChanged: 0, alreadyGone: 0, failed: 0, failedPaths: [],
    logFailed: 0, logFailedPaths: []};
  for (const d of docs) {
    try {
      await d.ref.delete({lastUpdateTime: d.updateTime});
    } catch (e) {
      // 9 = FAILED_PRECONDITION: changed since read, or deleted by someone
      // else (a missing doc fails the updateTime precondition too). 5 = NOT_FOUND.
      if (e && e.code === 9) {
        if ((await d.ref.get()).exists) out.skippedChanged++;
        else out.alreadyGone++;
      } else if (e && e.code === 5) out.alreadyGone++;
      else { out.failed++; out.failedPaths.push(d.ref.path); }
      continue;
    }
    out.deleted++;
    if (!backupAbs) continue;
    try {
      fs.appendFileSync(deletedLogPath(backupAbs), `${d.ref.path}\n`);
    } catch (e) {
      // The doc IS deleted; only the log line is missing. Say so loudly so
      // it can be added to <backup>.deleted by hand before any rollback.
      out.logFailed++; out.logFailedPaths.push(d.ref.path);
      console.error(`deleted but NOT logged (add to ${deletedLogPath(backupAbs)}): ${d.ref.path}`);
    }
  }
  return out;
}

/**
 * Restores the docs this script really deleted (the deleted-paths log), never
 * others in the backup. Never overwrites: a doc that exists again is left as
 * it is and counted. With includeRelated, missing related docs come back too.
 * Dry run by default.
 * @param {FirebaseFirestore.Firestore} db
 * @param {{file: string, apply: boolean, project: string, script: string, includeRelated?: boolean}} opts
 */
async function restoreBackup(db, opts) {
  const abs = path.resolve(opts.file);
  const saved = JSON.parse(fs.readFileSync(abs, "utf8"));
  if (saved.script !== opts.script) {
    throw new Error(`Backup was written by "${saved.script}", not "${opts.script}".`);
  }
  if (saved.project && saved.project !== opts.project) {
    throw new Error(`Backup is from project "${saved.project}", not "${opts.project}".`);
  }
  if (!fs.existsSync(deletedLogPath(abs))) {
    throw new Error(`No deleted-paths log next to the backup (${deletedLogPath(abs)}); nothing is known to be deleted.`);
  }
  const deleted = new Set(fs.readFileSync(deletedLogPath(abs), "utf8").split("\n").filter(Boolean));
  const entries = saved.docs.filter((e) => deleted.has(e.path));
  // Related docs come back only for ghosts this run really deleted (TAS-440).
  const related = opts.includeRelated ?
    (saved.related || []).filter((r) => Array.isArray(r.for) && r.for.some((p) => deleted.has(p))) : [];
  const out = {inBackup: saved.docs.length, deletedByScript: entries.length, notDeletedByScript: saved.docs.length - entries.length,
    relatedInBackup: (saved.related || []).length, relatedForDeleted: related.length, missing: 0, existsNow: 0, restored: 0, failed: 0};
  for (const entry of [...entries, ...related]) {
    const ref = db.doc(entry.path);
    if ((await ref.get()).exists) { out.existsNow++; continue; }
    out.missing++;
    if (!opts.apply) continue;
    try {
      await ref.create(fromJson(entry.data, db));
      out.restored++;
    } catch (e) {
      if (e && e.code === 6) out.existsNow++; // ALREADY_EXISTS: written meanwhile, keep it.
      else out.failed++;
    }
  }
  return out;
}

/**
 * TAS-440: --apply on production must name the count the user approved from
 * the dry run (--expect=N); any --expect must match.
 * @param {{apply: boolean, project?: string, expect?: string, count: number}} o
 */
function checkExpect(o) {
  if (!o.apply) return;
  if (o.expect === undefined) {
    if (PROD_PROJECTS.has(o.project || "")) throw new Error("--apply on production needs --expect=<count from the dry run>.");
    return;
  }
  if (!/^\d+$/.test(o.expect) || Number(o.expect) !== o.count) {
    throw new Error(`--expect=${o.expect} does not match ${o.count} doc(s) to delete now; nothing was written.`);
  }
}

/** @param {string[]} rest @param {string} name @return {string|undefined} */
function flagValue(rest, name) {
  const hit = rest.find((a) => a.startsWith(`--${name}=`));
  return hit ? hit.slice(name.length + 3) : undefined;
}

module.exports = {toJson, fromJson, writeBackup, deleteGuarded, restoreBackup, checkExpect, flagValue, deletedLogPath};
