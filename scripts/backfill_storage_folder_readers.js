#!/usr/bin/env node
/**
 * TAS-447: write the read lists (readOrganizationUIDs, readCompanyUIDs,
 * requestOrganizationUIDs) on storage_upload_intents/{folderId} for every
 * delegate folder that exists today. syncDelegateFolderReaders keeps them
 * current after that; this closes the intents written before the lists
 * and the folders that never had an intent.
 *
 * Folder ids: every intent id, every nested delegate copy's uid, every
 * delegate_requests id. Same code as the trigger (functions/lib, Admin SDK).
 * Never writes companyUID. Prints counts only (no ids, no PII).
 *
 * Usage (run `npm --prefix functions run build` first; ADC credentials):
 *   node scripts/backfill_storage_folder_readers.js --project tashil-dev            # dry run
 *   node scripts/backfill_storage_folder_readers.js --project tashil-dev --apply
 * Production: dry run is allowed; --apply also needs ALLOW_PROD=1 and the
 * user's go-ahead in the session (deploy order: functions -> backfill -> rules).
 * Gate before deploying storage.rules: --apply, then a dry run that prints
 * readyForRules: true (wouldWrite 0, needsAttention 0, failed 0).
 * syncFreeChainFolderReaders re-syncs request folders when
 * config/subscriptions.freeChainOrgUids changes.
 */
"use strict";

const path = require("path");
const fnRoot = path.resolve(__dirname, "../functions");
const {initializeApp} = require(path.join(fnRoot, "node_modules/firebase-admin/lib/app"));
const {getFirestore} = require(path.join(fnRoot, "node_modules/firebase-admin/lib/firestore"));
const {syncFolderReaders} = require(path.join(fnRoot, "lib/storage_folder_readers"));

const PROD = "practice-firebase-72df1";
const args = process.argv.slice(2);
const projectIdx = args.indexOf("--project");
const projectId = projectIdx >= 0 ? args[projectIdx + 1] : "";
const apply = args.includes("--apply");

if (!projectId) {
  console.error("FAIL: --project is required (tashil-dev or practice-firebase-72df1)");
  process.exit(1);
}
if (apply && projectId === PROD && process.env.ALLOW_PROD !== "1") {
  console.error("FAIL: --apply on production needs ALLOW_PROD=1 (and the user's go-ahead)");
  process.exit(1);
}

async function main() {
  initializeApp({projectId});
  const db = getFirestore();
  const ids = new Set();
  for (const d of (await db.collection("storage_upload_intents").select().get()).docs) ids.add(d.id);
  // Copies without a uid field are found by the trigger's uid query only
  // once the field exists: count them (Grok review, TAS-447).
  let copiesWithoutUid = 0;
  for (const d of (await db.collectionGroup("delegates").select("uid").get()).docs) {
    if (d.ref.path.split("/").length !== 6) continue;
    const uid = d.get("uid");
    if (typeof uid === "string" && uid) ids.add(uid); else { copiesWithoutUid++; ids.add(d.id); }
  }
  let requestsOrgIdOnly = 0;
  for (const d of (await db.collection("delegate_requests").select("organizationUID", "organizationId").get()).docs) {
    ids.add(d.id);
    if (!d.get("organizationUID") && d.get("organizationId")) requestsOrgIdOnly++;
  }

  let wouldWrite = 0;
  let unchanged = 0;
  let failed = 0;
  let truncated = 0;
  for (const id of ids) {
    if (!id || id.includes("/")) continue;
    try {
      const r = await syncFolderReaders(db, id, {dryRun: !apply});
      if (r.wrote) wouldWrite++; else unchanged++;
      if (r.truncated) truncated++;
    } catch (e) {
      failed++;
    }
  }
  // Codex review: folders the lists cannot cover yet (a copy without a uid
  // field is not found by the uid query; more than MAX_READERS copies) are
  // reported apart, and fail the run, so the storage.rules deploy waits.
  const needsAttention = copiesWithoutUid + truncated;
  console.log(JSON.stringify({
    projectId, mode: apply ? "apply" : "dry-run",
    folders: ids.size, [apply ? "written" : "wouldWrite"]: wouldWrite, unchanged, failed,
    copiesWithoutUid, truncated, needsAttention, requestsOrgIdOnly,
    readyForRules: failed === 0 && needsAttention === 0 && (apply || wouldWrite === 0),
  }));
  if (failed) process.exit(2);
  if (needsAttention) process.exit(3);
}

main().catch((e) => {
  console.error("FAIL:", e && e.message);
  process.exit(1);
});
