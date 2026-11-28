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
import * as functions from "firebase-functions";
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

/** Recompute and store the read lists for one folder. Returns true if it wrote. */
export async function syncFolderReaders(
  db: FirebaseFirestore.Firestore,
  folderId: string,
  opts: {dryRun?: boolean} = {},
): Promise<{wrote: boolean; readers: ReturnType<typeof computeFolderReaders>}> {
  const [copiesSnap, reqSnap, intentSnap, cfgSnap] = await Promise.all([
    db.collectionGroup("delegates").where("uid", "==", folderId).limit(MAX_READERS).get(),
    db.collection("delegate_requests").doc(folderId).get(),
    db.collection("storage_upload_intents").doc(folderId).get(),
    db.collection("config").doc("subscriptions").get(),
  ]);
  const free = cfgSnap.data()?.freeChainOrgUids;
  const copies: DelegateCopy[] = [];
  for (const d of copiesSnap.docs) {
    const c = copyFromPath(d.ref.path);
    if (c) copies.push(c);
  }
  const readers = computeFolderReaders(copies, reqSnap.exists ? (reqSnap.data() || {}) : null,
    Array.isArray(free) ? free.filter((v): v is string => typeof v === "string") : []);
  const empty = readers.readOrganizationUIDs.length === 0 && readers.readCompanyUIDs.length === 0
    && readers.requestOrganizationUIDs.length === 0;
  if ((empty && !intentSnap.exists) || sameReaders(intentSnap.data(), readers)) {
    return {wrote: false, readers};
  }
  if (!opts.dryRun) {
    await intentSnap.ref.set({
      ...readers,
      readersSyncedAt: FieldValue.serverTimestamp(),
    }, {merge: true});
  }
  return {wrote: true, readers};
}

async function syncLogged(folderId: string, source: string): Promise<null> {
  if (!folderId || folderId.includes("/")) return null;
  try {
    await syncFolderReaders(admin.firestore(), folderId);
  } catch (e) {
    functions.logger.error("syncFolderReaders failed", {folderId, source, message: String(e)});
    throw e;
  }
  return null;
}

export const syncDelegateFolderReaders = functions.firestore
  .document("organizations/{orgId}/companies/{companyId}/delegates/{delegateId}")
  .onWrite(async (change, context) => {
    const before = change.before.exists ? (change.before.data() || {}) : {};
    const after = change.after.exists ? (change.after.data() || {}) : {};
    // The lists depend on the copy's path (fixed) and its uid only: an
    // update that keeps the uid changes nothing (saves the query + 3 gets
    // on a path many triggers write to).
    if (change.before.exists && change.after.exists && str(before.uid) === str(after.uid)) return null;
    const ids = new Set([str(before.uid), str(after.uid), str(context.params.delegateId)].filter(Boolean));
    for (const id of ids) await syncLogged(id, "delegate");
    return null;
  });

export const syncRequestFolderReaders = functions.firestore
  .document("delegate_requests/{requestId}")
  .onWrite(async (change, context) => {
    const before = change.before.exists ? (change.before.data() || {}) : {};
    const after = change.after.exists ? (change.after.data() || {}) : {};
    const same = (k: string) => JSON.stringify(before[k] ?? null) === JSON.stringify(after[k] ?? null);
    if (change.before.exists && change.after.exists
      && same("organizationUID") && same("organizationId")) {
      return null;
    }
    return syncLogged(str(context.params.requestId), "request");
  });
