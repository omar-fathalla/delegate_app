/**
 * TAS-543: one-time backfill of the lock doc doc_reupload_open/{delegateUid}
 * from the doc_reupload requests that are still pending, so the
 * onDelegateDirectDocWrite trigger and the callables join a request opened
 * before TAS-543 (its pointer sat on one delegate copy only). Run it before
 * the first deploy of the trigger. The functions also find such a request by
 * existingDelegateUid when no lock exists; the lock makes it one read.
 *
 * A lock that already points to a pending request is left as it is. With
 * more than one pending request for one delegate (should not happen) the
 * newest (createdAt) gets the lock and the count is printed.
 *
 * Default: dry run, prints COUNTS ONLY (no ids, no names).
 *   node scripts/backfill-doc-reupload-locks.js --project tashil-dev
 *   node scripts/backfill-doc-reupload-locks.js --project tashil-dev --apply
 * Prod needs --allow-prod-project=<id> and the user's written approval.
 */
const {initializeApp} = require("firebase-admin/app");
const {FieldValue, getFirestore} = require("firebase-admin/firestore");
const {parseArgs, assertTarget} = require("./p0-common");

function str(v) {
  return typeof v === "string" ? v.trim() : "";
}

async function backfill(db, apply) {
  const counts = {pending: 0, delegates: 0, duplicates: 0, lockOk: 0, written: 0, noDelegate: 0};
  const snap = await db.collection("delegate_requests")
    .where("requestType", "==", "doc_reupload")
    .where("status", "==", "pending")
    .get();
  const newest = new Map();
  for (const d of snap.docs) {
    counts.pending++;
    const uid = str(d.get("existingDelegateUid"));
    if (!uid || uid.includes("/")) { counts.noDelegate++; continue; }
    const prev = newest.get(uid);
    if (prev) counts.duplicates++;
    if (!prev || str(d.get("createdAt")) > str(prev.get("createdAt"))) newest.set(uid, d);
  }
  counts.delegates = newest.size;
  const pendingIds = new Set(snap.docs.map((d) => d.id));
  for (const [uid, req] of newest) {
    const lockRef = db.collection("doc_reupload_open").doc(uid);
    const lock = await lockRef.get();
    if (lock.exists && pendingIds.has(str(lock.get("requestId")))) { counts.lockOk++; continue; }
    counts.written++;
    if (!apply) continue;
    await lockRef.set({
      requestId: req.id,
      delegateUid: uid,
      backfilledBy: "TAS-543",
      updatedAt: FieldValue.serverTimestamp(),
    });
  }
  return counts;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const project = assertTarget(args);
  initializeApp({projectId: project});
  const c = await backfill(getFirestore(), args.apply);
  console.log(JSON.stringify({mode: args.apply ? "apply" : "dry-run", project, ...c}));
}

if (require.main === module) main().catch((e) => { console.error(e.message); process.exit(1); });
module.exports = {backfill};
