#!/usr/bin/env node
/**
 * TAS-596: permission photo files in Storage with no captured_photos doc.
 *
 * Only objects at exactly
 *   organizations/{org}/companies/{co}/permissions/{permissionId}/{file}
 * (the storage.rules match) are looked at. A file is "referenced" when any
 * captured_photos doc (the whole collection group) names it in photoPath, or
 * in photoUrl / imageUrl as a Firebase download URL (the app's
 * storage_media.dart rules, in JS). Unreferenced files are split by reason:
 *   a  the permission doc exists: failed upload attempts (the target)
 *   b  photo_permissions/{permissionId} itself is gone
 *   c  the company or the chain doc is gone
 * Nothing is deleted: --apply MOVES a file (copy with its full metadata,
 * download token included, then delete with a generation precondition) to
 *   quarantine/tas-596/<runId>/<original path>
 * and --rollback=<runId> moves it back (never over an existing object).
 * --purge=<runId> deletes quarantined objects older than 30 days (a later,
 * separate step). Output is counts and sizes only, never names.
 *
 *   node scripts/tas596-quarantine-orphan-permission-photos.js --project tashil-dev            (dry run)
 *   node scripts/tas596-quarantine-orphan-permission-photos.js --project tashil-dev --apply [--include=a] [--expect=N]
 *   node scripts/tas596-quarantine-orphan-permission-photos.js --project tashil-dev --rollback=<runId>
 *   node scripts/tas596-quarantine-orphan-permission-photos.js --project tashil-dev --purge=<runId> [--expect=N]
 * Production needs --allow-prod-project=practice-firebase-72df1, --bucket=<name>,
 * --expect=<count from the dry run> and the user's written approval.
 */
"use strict";
const common = require("./p0-common");
const {checkExpect, flagValue} = require("./doc-backup");

const QUARANTINE = "quarantine/tas-596";
const FILE_RE = /^organizations\/([^/]+)\/companies\/([^/]+)\/permissions\/([^/]+)\/([^/]+)$/;
const NEW_NAME_RE = /^photo_.+_([0-9a-fA-F-]{36})\.jpg$/;
const DAY = 24 * 3600 * 1000;
const CATEGORIES = ["a", "b", "c"];
const KEEP_FIELDS = ["contentType", "cacheControl", "contentDisposition", "contentEncoding", "contentLanguage", "metadata"];

/** Object path in a Firebase download URL, or null (storage_media.dart pathFromDownloadUrl). */
function pathFromDownloadUrl(url) {
  const v = typeof url === "string" ? url.trim() : "";
  if (!/^https?:\/\//.test(v)) return null;
  let u;
  try {
    u = new URL(v);
  } catch (_) {
    return null;
  }
  const seg = u.pathname.split("/").filter((s) => s !== "");
  const o = seg.indexOf("o");
  if (o < 3 || o + 1 >= seg.length || seg[0] !== "v0" || seg[1] !== "b") return null;
  try {
    const p = decodeURIComponent(seg.slice(o + 1).join("/"));
    return p || null;
  } catch (_) {
    return null;
  }
}

/** storage_media.dart isStoragePath. */
function isStoragePath(v) {
  if (!v || /^https?:\/\//.test(v)) return false;
  if (v.startsWith("gs://")) return true;
  if (v.startsWith("/") || v.startsWith("file:") || v.startsWith("content:") ||
    v.startsWith("assets/") || v.includes("\\") || /^[A-Za-z]:/.test(v)) return false;
  return v.includes("/");
}

/**
 * @param {unknown} value a photoPath / photoUrl / imageUrl value
 * @return {{kind: "empty"|"path"|"url"|"bad", path?: string}}
 */
function normalizeRef(value) {
  if (value === undefined || value === null) return {kind: "empty"};
  if (typeof value !== "string") return {kind: "bad"};
  const v = value.trim();
  if (!v) return {kind: "empty"};
  if (/^https?:\/\//.test(v)) {
    const p = pathFromDownloadUrl(v);
    return p ? {kind: "url", path: p} : {kind: "bad"};
  }
  if (v.startsWith("gs://")) {
    const rest = v.slice(5);
    const i = rest.indexOf("/");
    return i > 0 && i < rest.length - 1 ? {kind: "path", path: rest.slice(i + 1)} : {kind: "bad"};
  }
  return isStoragePath(v) ? {kind: "path", path: v} : {kind: "bad"};
}

function companyKeyOf(refPath) {
  const s = refPath.split("/");
  return s[0] === "organizations" && s[2] === "companies" ? `${s[1]}/${s[3]}` : "(other)";
}

/** Adds one captured_photos doc to the reference set; returns what it held. */
function addDocRefs(data, refs) {
  let hasPath = false; let hasUrl = false; let bad = false;
  for (const field of ["photoPath", "photoUrl", "imageUrl"]) {
    const r = normalizeRef(data[field]);
    if (r.kind === "bad") bad = true;
    if (r.kind === "path" || r.kind === "url") refs.add(r.path);
    if (r.kind === "path" && field === "photoPath") hasPath = true;
    if (r.kind === "url") hasUrl = true;
  }
  return {hasPath, urlOnly: !hasPath && hasUrl, bad};
}

async function loadReferences(db) {
  const refs = new Set();
  const blocked = new Set();
  const docs = {total: 0, withPath: 0, urlOnly: 0, bad: 0};
  let last = null;
  for (;;) {
    let q = db.collectionGroup("captured_photos").orderBy("__name__").limit(1000);
    if (last) q = q.startAfter(last);
    const snap = await q.get();
    for (const d of snap.docs) {
      docs.total++;
      const r = addDocRefs(d.data() || {}, refs);
      if (r.hasPath) docs.withPath++;
      if (r.urlOnly) docs.urlOnly++;
      if (r.bad) {
        docs.bad++;
        blocked.add(companyKeyOf(d.ref.path));
      }
    }
    if (snap.size < 1000) break;
    last = snap.docs[snap.docs.length - 1];
  }
  return {refs, blocked, docs};
}

async function listFiles(bucket, prefix, onFile) {
  let pageToken;
  do {
    const [files, next] = await bucket.getFiles({prefix, autoPaginate: false, maxResults: 1000, pageToken});
    for (const f of files) await onFile(f);
    pageToken = next && next.pageToken;
  } while (pageToken);
}

function emptyCategory() {
  return {orphans: 0, bytes: 0, eligible: 0, eligibleBytes: 0, tooNew: 0, blockedCompany: 0};
}

/**
 * Lists the permission photo files and sorts the unreferenced ones.
 * @return {Promise<{report: object, candidates: Array<{name: string, generation: string, category: string}>}>}
 */
async function scan(db, bucket, {minAgeDays = 7, now = Date.now()} = {}) {
  const {refs, blocked, docs} = await loadReferences(db);
  const exists = new Map();
  const docExists = async (p) => {
    if (!exists.has(p)) exists.set(p, (await db.doc(p).get()).exists);
    return exists.get(p);
  };
  const report = {
    docs, blockedCompanies: blocked.size, filesUnderOrganizations: 0, permissionFiles: 0, referenced: 0,
    a: emptyCategory(), b: emptyCategory(), c: emptyCategory(),
  };
  const candidates = [];
  await listFiles(bucket, "organizations/", async (f) => {
    report.filesUnderOrganizations++;
    const m = FILE_RE.exec(f.name);
    if (!m) return;
    report.permissionFiles++;
    if (refs.has(f.name)) {
      report.referenced++;
      return;
    }
    const [, org, co, permissionId] = m;
    let category = "a";
    if (!(await docExists(`organizations/${org}`)) || !(await docExists(`organizations/${org}/companies/${co}`))) {
      category = "c";
    } else if (!(await docExists(`organizations/${org}/companies/${co}/photo_permissions/${permissionId}`))) {
      category = "b";
    }
    const size = Number(f.metadata.size || 0);
    const c = report[category];
    c.orphans++;
    c.bytes += size;
    if (blocked.has(`${org}/${co}`)) {
      c.blockedCompany++;
      return;
    }
    const updated = Date.parse(f.metadata.updated || f.metadata.timeCreated || "");
    if (!(updated <= now - minAgeDays * DAY)) {
      c.tooNew++;
      return;
    }
    c.eligible++;
    c.eligibleBytes += size;
    candidates.push({name: f.name, generation: String(f.metadata.generation), category});
  });
  return {report, candidates};
}

/** Second check right before a move: the permission's own docs, and the doc named by the file. */
async function stillOrphan(db, name) {
  const [, org, co, permissionId, file] = FILE_RE.exec(name);
  const perm = `organizations/${org}/companies/${co}/photo_permissions/${permissionId}`;
  const m = NEW_NAME_RE.exec(file);
  if (m && (await db.doc(`${perm}/captured_photos/${m[1]}`).get()).exists) return false;
  const refs = new Set();
  const snap = await db.collection(`${perm}/captured_photos`).get();
  for (const d of snap.docs) addDocRefs(d.data() || {}, refs);
  return !refs.has(name);
}

function keptMetadata(md) {
  const out = {};
  for (const k of KEEP_FIELDS) if (md[k] !== undefined && md[k] !== null) out[k] = md[k];
  return out;
}

function sameMetadata(a, b) {
  const x = keptMetadata(a); const y = keptMetadata(b);
  return JSON.stringify(x.metadata || {}) === JSON.stringify(y.metadata || {}) &&
    (x.contentType || "") === (y.contentType || "");
}

function statusOf(e) {
  return Number(e && (e.code || (e.response && e.response.statusCode))) || 0;
}

/**
 * Moves one object; never overwrites the destination, and leaves the source
 * in place if it changed since it was read.
 * @return {Promise<"moved"|"changed"|"exists"|"metadataMismatch">}
 */
async function moveObject(bucket, name, generation, dest) {
  const src = bucket.file(name, {generation});
  let md;
  try {
    [md] = await src.getMetadata();
  } catch (e) {
    if (statusOf(e) === 404) return "changed";
    throw e;
  }
  if (String(md.generation) !== String(generation)) return "changed";
  // ifGenerationMatch: 0 below is what holds against a race on GCS; this
  // check is for the Storage emulator, which ignores it on a rewrite.
  if ((await bucket.file(dest).exists())[0]) return "exists";
  try {
    await src.copy(bucket.file(dest), {...keptMetadata(md), preconditionOpts: {ifGenerationMatch: 0}});
  } catch (e) {
    const s = statusOf(e);
    if (s === 412) return "exists";
    if (s === 404) return "changed";
    throw e;
  }
  const [destMd] = await bucket.file(dest).getMetadata();
  if (!sameMetadata(md, destMd)) {
    await bucket.file(dest).delete({ifGenerationMatch: destMd.generation});
    return "metadataMismatch";
  }
  try {
    await bucket.file(name).delete({ifGenerationMatch: generation});
  } catch (e) {
    const s = statusOf(e);
    if (s === 412 || s === 404) {
      await bucket.file(dest).delete({ifGenerationMatch: destMd.generation});
      return "changed";
    }
    throw e;
  }
  return "moved";
}

async function applyMoves(db, bucket, candidates, {runId, beforeMove} = {}) {
  const out = {runId, moved: 0, movedBytes: 0, skippedReferenced: 0, skippedChanged: 0, skippedExists: 0, metadataMismatch: 0};
  for (const c of candidates) {
    if (beforeMove) await beforeMove(c);
    if (!(await stillOrphan(db, c.name))) {
      out.skippedReferenced++;
      continue;
    }
    const r = await moveObject(bucket, c.name, c.generation, `${QUARANTINE}/${runId}/${c.name}`);
    if (r === "moved") out.moved++;
    else if (r === "changed") out.skippedChanged++;
    else if (r === "exists") out.skippedExists++;
    else out.metadataMismatch++;
  }
  return out;
}

function assertRunId(runId) {
  if (!/^[A-Za-z0-9-]{6,80}$/.test(runId || "")) throw new Error("a valid <runId> is required.");
}

async function rollback(bucket, runId) {
  assertRunId(runId);
  const prefix = `${QUARANTINE}/${runId}/`;
  const out = {runId, restored: 0, skippedExists: 0, skippedChanged: 0, metadataMismatch: 0};
  const files = [];
  await listFiles(bucket, prefix, async (f) => files.push(f));
  for (const f of files) {
    const r = await moveObject(bucket, f.name, String(f.metadata.generation), f.name.slice(prefix.length));
    if (r === "moved") out.restored++;
    else if (r === "exists") out.skippedExists++;
    else if (r === "changed") out.skippedChanged++;
    else out.metadataMismatch++;
  }
  return out;
}

async function listPurge(bucket, runId, {minAgeDays = 30, now = Date.now()} = {}) {
  assertRunId(runId);
  const due = []; let tooNew = 0;
  await listFiles(bucket, `${QUARANTINE}/${runId}/`, async (f) => {
    const created = Date.parse(f.metadata.timeCreated || "");
    if (created <= now - minAgeDays * DAY) due.push({name: f.name, generation: String(f.metadata.generation)});
    else tooNew++;
  });
  return {due, tooNew};
}

async function purge(bucket, due) {
  let deleted = 0; let skippedChanged = 0;
  for (const d of due) {
    try {
      await bucket.file(d.name).delete({ifGenerationMatch: d.generation});
      deleted++;
    } catch (e) {
      if (statusOf(e) === 412 || statusOf(e) === 404) skippedChanged++;
      else throw e;
    }
  }
  return {deleted, skippedChanged};
}

function parseInclude(raw) {
  const inc = (raw || "a").split(",").map((s) => s.trim()).filter(Boolean);
  for (const c of inc) if (!CATEGORIES.includes(c)) throw new Error(`--include: unknown category "${c}" (a, b, c).`);
  return inc;
}

function bucketName(project, rest) {
  const b = flagValue(rest, "bucket");
  if (b) return b;
  if (project === "tashil-dev") return "tashil-dev.firebasestorage.app";
  if (/^demo-/.test(project)) return `${project}.appspot.com`;
  throw new Error("--bucket=<name> is required for this project.");
}

async function main(argv) {
  const args = common.parseArgs(argv);
  const project = common.assertTarget(args);
  const isProd = project === "practice-firebase-72df1";
  const admin = require("firebase-admin");
  admin.initializeApp({projectId: project});
  const db = admin.firestore();
  const bucket = admin.storage().bucket(bucketName(project, args.rest));
  const expect = flagValue(args.rest, "expect");
  const rb = flagValue(args.rest, "rollback");
  const pg = flagValue(args.rest, "purge");
  if (rb !== undefined) {
    console.log(JSON.stringify({project, ...(await rollback(bucket, rb))}, null, 1));
    return;
  }
  if (pg !== undefined) {
    const {due, tooNew} = await listPurge(bucket, pg);
    const out = {project, runId: pg, due: due.length, tooNew, apply: args.apply};
    checkExpect({apply: args.apply, project, expect, count: due.length});
    if (args.apply) Object.assign(out, await purge(bucket, due));
    console.log(JSON.stringify(out, null, 1));
    return;
  }
  const include = parseInclude(flagValue(args.rest, "include"));
  const minAge = Number(flagValue(args.rest, "min-age-days") || 7);
  if (!(minAge >= 7)) throw new Error("--min-age-days must be 7 or more.");
  let softDelete = "unknown";
  try {
    const [bm] = await bucket.getMetadata();
    softDelete = bm.softDeletePolicy ? `${bm.softDeletePolicy.retentionDurationSeconds || 0}s` : "off";
  } catch (_) { /* emulator */ }
  const {report, candidates} = await scan(db, bucket, {minAgeDays: minAge});
  const selected = candidates.filter((c) => include.includes(c.category));
  const out = {project, apply: args.apply, include, minAgeDays: minAge, softDelete, ...report, toMove: selected.length};
  checkExpect({apply: args.apply, project, expect, count: selected.length});
  if (args.apply && isProd && report.docs.urlOnly === 0) {
    throw new Error("no URL-only captured_photos doc was seen; check the URL parsing before an apply on production.");
  }
  if (args.apply) out.result = await applyMoves(db, bucket, selected, {runId: common.newBackfillRunId("tas596")});
  console.log(JSON.stringify(out, null, 1));
}

module.exports = {
  pathFromDownloadUrl, normalizeRef, scan, applyMoves, rollback, listPurge, purge, stillOrphan, parseInclude,
  bucketName, QUARANTINE,
};

if (require.main === module) {
  main(process.argv.slice(2)).then(() => process.exit(0)).catch((e) => {
    console.error("FAIL:", e && e.message);
    process.exit(1);
  });
}
