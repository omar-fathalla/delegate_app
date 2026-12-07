/**
 * TAS-447: keep storage_upload_intents/{folderId}.readOrganizationUIDs /
 * readCompanyUIDs in step with the delegate's copies and its request, so
 * chain admins, chain marketing and the staff of a second company read the
 * delegate's folder exactly when Firestore lets them read the record.
 *
 * Runs on every write of a nested delegate copy and of a delegate request
 * (a delegate's own uploads go to delegate_documents/{uid} with no intent,
 * TAS-72, so a one-off backfill would not keep up). It only merges the two
 * read lists: it never writes companyUID (the single write company, set by
 * ensureStorageUploadIntent). scripts/backfill_storage_folder_readers.js
 * calls syncFolderReaders for the folders that exist today.
 */
import * as functions from "firebase-functions/v1";
import * as admin from "firebase-admin";
import {FieldValue} from "firebase-admin/firestore";
import {
  computeFolderReaders,
  copyFromPath,
  DelegateCopy,
  MAX_READERS,
  sameReaders,
} from "./storage_folder_readers_logic";

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/** Recompute and store the read lists for one folder. */
export async function syncFolderReaders(
  db: FirebaseFirestore.Firestore,
  folderId: string,
  opts: {dryRun?: boolean} = {},
): Promise<{wrote: boolean; truncated: boolean; readers: ReturnType<typeof computeFolderReaders>}> {
  // Codex review: read every source and write the result in ONE transaction,
  // so a slow sync that read an old copy set cannot overwrite a newer one
  // (the transaction retries when a source changed). One more than the cap
  // is read so an overflow is reported, not silently cut.
  const intentRef = db.collection("storage_upload_intents").doc(folderId);
  const copiesQ = db.collectionGroup("delegates").where("uid", "==", folderId).limit(MAX_READERS + 1);
  return db.runTransaction(async (tx) => {
    const [copiesSnap, reqSnap, intentSnap, cfgSnap] = await Promise.all([
      tx.get(copiesQ),
      tx.get(db.collection("delegate_requests").doc(folderId)),
      tx.get(intentRef),
      tx.get(db.collection("config").doc("subscriptions")),
    ]);
    const truncated = copiesSnap.size > MAX_READERS;
    const free = cfgSnap.data()?.freeChainOrgUids;
    const copies: DelegateCopy[] = [];
    for (const d of copiesSnap.docs.slice(0, MAX_READERS)) {
      const c = copyFromPath(d.ref.path);
      if (c) copies.push({...c, status: d.get("status")});
    }
    const readers = computeFolderReaders(copies, reqSnap.exists ? (reqSnap.data() || {}) : null,
      Array.isArray(free) ? free.filter((v): v is string => typeof v === "string") : []);
    const empty = readers.readOrganizationUIDs.length === 0 && readers.readCompanyUIDs.length === 0
      && readers.requestOrganizationUIDs.length === 0;
    const stored = intentSnap.data();
    if (((empty && !intentSnap.exists) || sameReaders(stored, readers))
      && (stored?.readersTruncated === true) === truncated) {
      return {wrote: false, truncated, readers};
    }
    if (!opts.dryRun) {
      tx.set(intentRef, {
        ...readers,
        readersTruncated: truncated,
        readersSyncedAt: FieldValue.serverTimestamp(),
      }, {merge: true});
    }
    return {wrote: true, truncated, readers};
  });
}

async function syncLogged(folderId: string, source: string): Promise<null> {
  if (!folderId || folderId.includes("/")) return null;
  try {
    const r = await syncFolderReaders(admin.firestore(), folderId);
    if (r.truncated) functions.logger.warn("syncFolderReaders truncated", {folderId, source});
  } catch (e) {
    functions.logger.error("syncFolderReaders failed", {folderId, source, message: String(e)});
    throw e;
  }
  return null;
}

// Grok review: retry on failure (the merge is idempotent), so one timeout
// does not leave a folder without its read lists.
const retrying = functions.runWith({failurePolicy: true});

export const syncDelegateFolderReaders = retrying.firestore
  .document("organizations/{orgId}/companies/{companyId}/delegates/{delegateId}")
  .onWrite(async (change, context) => {
    const before = change.before.exists ? (change.before.data() || {}) : {};
    const after = change.after.exists ? (change.after.data() || {}) : {};
    // The lists depend on the copy's path (fixed), its uid and whether it is
    // still a pending placeholder: skip writes that change none of them.
    const placeholder = (d: FirebaseFirestore.DocumentData) => {
      const st = typeof d.status === "string" ? d.status.trim().toLowerCase() : "";
      return st === "pending" || st === "";
    };
    if (change.before.exists && change.after.exists && str(before.uid) === str(after.uid)
      && placeholder(before) === placeholder(after)) return null;
    const ids = new Set([str(before.uid), str(after.uid), str(context.params.delegateId)].filter(Boolean));
    for (const id of ids) await syncLogged(id, "delegate");
    return null;
  });

export const syncRequestFolderReaders = retrying.firestore
  .document("delegate_requests/{requestId}")
  .onWrite(async (change, context) => {
    const before = change.before.exists ? (change.before.data() || {}) : {};
    const after = change.after.exists ? (change.after.data() || {}) : {};
    const keyOf = (d: FirebaseFirestore.DocumentData) => JSON.stringify([
      Object.prototype.hasOwnProperty.call(d, "organizationUID"), d.organizationUID ?? null, d.organizationId ?? null,
      Object.prototype.hasOwnProperty.call(d, "companyUID"), d.companyUID ?? null, d.companyId ?? null,
    ]);
    if (change.before.exists && change.after.exists && keyOf(before) === keyOf(after)) return null;
    return syncLogged(str(context.params.requestId), "request");
  });

/** Requests per job page (one function run handles one page). */
export const READER_JOB_PAGE = 200;
const JOB_CONCURRENCY = 10;
const JOBS = "storage_reader_jobs";

/**
 * TAS-494: while the page's event is younger than this, a page where every
 * folder failed is only retried (throw -> failurePolicy backoff, nothing
 * written). After it, the folders are recorded and the cursor moves on, so a
 * small last page that always fails cannot keep the job from finishing.
 */
export const PAGE_RETRY_WINDOW_MS = 30 * 60 * 1000;

/**
 * Process one page of a re-sync job: the next READER_JOB_PAGE requests of a
 * chain (by document id, after the saved cursor), CONCURRENCY at a time.
 * Saves the cursor after the page, so a retry or the next run continues
 * where this one stopped. Returns false when the job is done.
 * (Grok review: a big chain must not run in one 60 s invocation.)
 *
 * Grok review (TAS-494): one retry path only. A failing page never writes
 * the job (a write would start a second run through the onWrite trigger
 * while the throw also retries). The cursor move is a transaction that
 * checks the cursor is still the one this run read, so a duplicate run
 * (at-least-once delivery) does not count a page twice.
 */
export async function processReaderJobPage(
  db: FirebaseFirestore.Firestore,
  jobId: string,
  opts: {
    sync?: (folderId: string, source: string) => Promise<unknown>;
    /** Age of the triggering event; Infinity records failures at once. */
    eventAgeMs?: number;
  } = {},
): Promise<boolean> {
  const sync = opts.sync ?? syncLogged;
  const ref = db.collection(JOBS).doc(jobId);
  const job = (await ref.get()).data();
  if (!job || job.done === true) return false;
  const field = job.field === "organizationId" ? "organizationId" : "organizationUID";
  const startCursor = typeof job.cursor === "string" && job.cursor ? job.cursor : null;
  let q = db.collection("delegate_requests").where(field, "==", String(job.org))
    .orderBy(admin.firestore.FieldPath.documentId()).select().limit(READER_JOB_PAGE);
  if (startCursor) q = q.startAfter(startCursor);
  const docs = (await q.get()).docs;
  // Grok review: one folder that keeps failing must not block the job; the
  // page goes on, the failed ids are kept on the job (and a backfill dry run
  // after the change picks them up).
  const failed: string[] = [];
  for (let k = 0; k < docs.length; k += JOB_CONCURRENCY) {
    const slice = docs.slice(k, k + JOB_CONCURRENCY);
    const res = await Promise.allSettled(slice.map((d) => sync(d.id, "free_chains")));
    res.forEach((r, i) => {
      if (r.status === "rejected") failed.push(slice[i].id);
    });
  }
  const ageMs = opts.eventAgeMs ?? Number.POSITIVE_INFINITY;
  if (docs.length > 0 && failed.length === docs.length && ageMs < PAGE_RETRY_WINDOW_MS) {
    throw new Error(`reader job ${jobId}: whole page failed, retrying`);
  }
  const done = docs.length < READER_JOB_PAGE;
  const nextCursor = docs.length ? docs[docs.length - 1].id : startCursor;
  const moved = await db.runTransaction(async (tx) => {
    const cur = (await tx.get(ref)).data();
    const curCursor = typeof cur?.cursor === "string" && cur.cursor ? cur.cursor : null;
    if (!cur || cur.done === true || curCursor !== startCursor) return false;
    tx.update(ref, {
      ...(failed.length ? {
        failed: FieldValue.arrayUnion(...failed.slice(0, 100)),
        failedCount: FieldValue.increment(failed.length),
        ...(failed.length > 100 ? {failedTruncated: true} : {}),
      } : {}),
      cursor: nextCursor,
      processed: FieldValue.increment(docs.length - failed.length),
      done,
      updatedAt: FieldValue.serverTimestamp(),
    });
    return true;
  });
  return moved && !done;
}

/**
 * One job per chain and field for one config/subscriptions change. The id is
 * fixed per event (Grok review), so a retried trigger does not queue the
 * same chain twice: create() leaves an existing job alone.
 */
export async function queueFreeChainJobs(
  db: FirebaseFirestore.Firestore,
  eventId: string,
  changed: string[],
): Promise<number> {
  let created = 0;
  for (const org of changed) {
    for (const field of ["organizationUID", "organizationId"]) {
      const id = `${eventId}_${org}_${field}`.replace(/\//g, "_").slice(0, 500);
      try {
        await db.collection(JOBS).doc(id).create({
          kind: "free_chains", org, field, cursor: null, processed: 0, done: false,
          createdAt: FieldValue.serverTimestamp(),
        });
        created++;
      } catch (e: unknown) {
        const code = typeof e === "object" && e && "code" in e ? String((e as {code?: unknown}).code) : "";
        if (code !== "6" && code !== "already-exists" && code !== "ALREADY_EXISTS") throw e;
      }
    }
  }
  return created;
}

/**
 * Codex review: Firestore reads config/subscriptions.freeChainOrgUids live
 * (isBaseChainOrg). When the list changes, every request folder of a chain
 * that was added or removed is re-synced, so a new free chain's admin loses
 * the receipt read and a removed one gets it back. The work is queued as
 * jobs (one per chain and field) and done page by page by
 * processStorageReaderJob; a deploy runbook still ends with a backfill dry
 * run that prints wouldWrite 0.
 */
export const syncFreeChainFolderReaders = retrying.firestore
  .document("config/subscriptions")
  .onWrite(async (change, context) => {
    const list = (d: FirebaseFirestore.DocumentData | undefined): Set<string> => {
      const raw: unknown = d?.freeChainOrgUids;
      return new Set(Array.isArray(raw) ? raw.filter((v): v is string => typeof v === "string") : []);
    };
    const before = list(change.before.data());
    const after = list(change.after.data());
    const changed = [...before, ...after].filter((o) => before.has(o) !== after.has(o));
    await queueFreeChainJobs(admin.firestore(), context.eventId, changed);
    return null;
  });

export const processStorageReaderJob = functions
  .runWith({failurePolicy: true, timeoutSeconds: 540})
  .firestore.document(`${JOBS}/{jobId}`)
  .onWrite(async (change, context) => {
    if (!change.after.exists) return null;
    const after = change.after.data() || {};
    if (after.done === true) return null;
    // Each run handles one page and updates the job, which triggers the next.
    // At-least-once delivery may run a page twice; the sync is idempotent.
    // Finished jobs stay as an audit trail (small docs, one per chain change).
    await processReaderJobPage(admin.firestore(), String(context.params.jobId), {
      eventAgeMs: Date.now() - Date.parse(context.timestamp),
    });
    return null;
  });
