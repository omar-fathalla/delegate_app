/**
 * TAS-439 / TAS-440: shared backup, guarded delete and rollback for the
 * one-off Firestore cleanup scripts. Not imported by index.js, not deployed.
 *
 * Backup file (JSON, mode 0600, never overwritten):
 *   {project, takenAt, script, docs: [{path, createTime, updateTime, data}]}
 * Values that JSON cannot hold are tagged so rollback can rebuild them:
 *   Timestamp -> {_ts: ISO}, GeoPoint -> {_geo: [lat, lng]},
 *   DocumentReference -> {_ref: path}, Bytes -> {_bytes: base64}.
 */
const fs = require("fs");
const path = require("path");
const admin = require("firebase-admin");

const TAGS = ["_ts", "_geo", "_ref", "_bytes"];

/** @param {unknown} v @return {unknown} */
function toJson(v) {
  const fsx = admin.firestore;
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
      if (k === "_ts") return admin.firestore.Timestamp.fromDate(new Date(x));
      if (k === "_geo") return new admin.firestore.GeoPoint(x[0], x[1]);
      if (k === "_ref") return db.doc(x);
      if (k === "_bytes") return Buffer.from(x, "base64");
    }
    return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, fromJson(x, db)]));
  }
  return v;
}

/**
 * Writes the backup BEFORE any delete. Refuses an existing file.
 * @param {string} file
 * @param {{project?: string, script: string, docs: FirebaseFirestore.QueryDocumentSnapshot[]}} what
 * @return {string} absolute path
 */
function writeBackup(file, what) {
  if (!file) throw new Error("--apply needs --backup=<file.json>.");
  const abs = path.resolve(file);
  const body = JSON.stringify({
    project: what.project || "", script: what.script, takenAt: new Date().toISOString(),
    docs: what.docs.map((d) => ({
      path: d.ref.path,
      createTime: d.createTime.toDate().toISOString(),
      updateTime: d.updateTime.toDate().toISOString(),
      data: toJson(d.data()),
    })),
  }, null, 2);
  try {
    fs.writeFileSync(abs, body, {flag: "wx", mode: 0o600});
  } catch (e) {
    if (e && e.code === "EEXIST") throw new Error(`Refusing to overwrite existing backup file: ${abs}`);
    throw e;
  }
  return abs;
}

/**
 * Deletes each doc on its own, only if it has not changed since it was read.
 * Counts only what really happened.
 * @param {FirebaseFirestore.Firestore} db
 * @param {FirebaseFirestore.QueryDocumentSnapshot[]} docs
 * @return {Promise<{deleted: number, skippedChanged: number, failed: number, failedPaths: string[]}>}
 */
async function deleteGuarded(db, docs) {
  const out = {deleted: 0, skippedChanged: 0, failed: 0, failedPaths: []};
  for (const d of docs) {
    try {
      await d.ref.delete({lastUpdateTime: d.updateTime});
      out.deleted++;
    } catch (e) {
      // 9 = FAILED_PRECONDITION (changed since read), 5 = NOT_FOUND (already gone).
      if (e && (e.code === 9 || e.code === 5)) out.skippedChanged++;
      else { out.failed++; out.failedPaths.push(d.ref.path); }
    }
  }
  return out;
}

/**
 * Restores docs from a backup. Never overwrites: a doc that exists again is
 * left as it is and counted. Dry run by default.
 * @param {FirebaseFirestore.Firestore} db
 * @param {{file: string, apply: boolean, project: string, script: string}} opts
 */
async function restoreBackup(db, opts) {
  const saved = JSON.parse(fs.readFileSync(path.resolve(opts.file), "utf8"));
  if (saved.script !== opts.script) {
    throw new Error(`Backup was written by "${saved.script}", not "${opts.script}".`);
  }
  if (saved.project && saved.project !== opts.project) {
    throw new Error(`Backup is from project "${saved.project}", not "${opts.project}".`);
  }
  const out = {inBackup: saved.docs.length, missing: 0, existsNow: 0, restored: 0, failed: 0};
  for (const entry of saved.docs) {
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

/** @param {string[]} rest @param {string} name @return {string|undefined} */
function flagValue(rest, name) {
  const hit = rest.find((a) => a.startsWith(`--${name}=`));
  return hit ? hit.slice(name.length + 3) : undefined;
}

module.exports = {toJson, fromJson, writeBackup, deleteGuarded, restoreBackup, flagValue};
