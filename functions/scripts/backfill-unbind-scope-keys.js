/**
 * TAS-738: give old device_unbind_requests their `scopeKeys` (`org:<id>` /
 * `co:<id>` for every chain and company of the delegate), so the app, which
 * now lists requests by `scopeKeys array-contains`, still shows them. New
 * requests get the field from delegateLoginV2 or onDeviceUnbindRequestCreated.
 *
 * The keys come from the request's own organizationUID / companyUID plus
 * delegate_memberships (the doc whose delegateIds holds the request's
 * delegateUid). Only requests without the field are touched, and only that
 * field is written.
 *
 * Default: dry run, prints COUNTS ONLY (no ids, no names).
 *   node scripts/backfill-unbind-scope-keys.js --project tashil-dev
 *   node scripts/backfill-unbind-scope-keys.js --project tashil-dev --apply
 * Prod needs --allow-prod-project=<id> and the user's written approval, after
 * the rules / index / function deploy and before the app release.
 */
const {initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const {parseArgs, assertTarget} = require("./p0-common");
const {unbindScopeKeys, readScopeKeys} = require("../lib/device_unbind_notify_logic");

function str(v) {
  return typeof v === "string" ? v.trim() : "";
}

/**
 * @param {Record<string, unknown>} req the request doc
 * @param {Map<string, {orgIds: string[], companyIds: string[]}>} byDelegate
 * @return {string[]} the keys to write, empty when nothing is known
 */
function keysForRequest(req, byDelegate) {
  const m = byDelegate.get(str(req.delegateUid)) || {orgIds: [], companyIds: []};
  return unbindScopeKeys(
    [str(req.organizationUID) || str(req.organizationId), ...m.orgIds],
    [str(req.companyUID) || str(req.companyId), ...m.companyIds],
  );
}

async function loadMemberships(db) {
  const byDelegate = new Map();
  (await db.collection("delegate_memberships").get()).docs.forEach((d) => {
    const data = d.data() || {};
    const entry = {
      orgIds: Array.isArray(data.orgIds) ? data.orgIds : [],
      companyIds: Array.isArray(data.companyIds) ? data.companyIds : [],
    };
    for (const id of Array.isArray(data.delegateIds) ? data.delegateIds : [d.id]) {
      if (typeof id === "string" && id) byDelegate.set(id, entry);
    }
  });
  return byDelegate;
}

async function backfill(db, apply) {
  const byDelegate = await loadMemberships(db);
  const counts = {scanned: 0, hasKeys: 0, multiChain: 0, noScope: 0, updated: 0};
  const snap = await db.collection("device_unbind_requests").get();
  let batch = db.batch(); let pending = 0;
  for (const doc of snap.docs) {
    counts.scanned++;
    const data = doc.data();
    if (readScopeKeys(data).length > 0) { counts.hasKeys++; continue; }
    const keys = keysForRequest(data, byDelegate);
    if (keys.length === 0) { counts.noScope++; continue; }
    if (keys.filter((k) => k.startsWith("org:")).length > 1) counts.multiChain++;
    if (!apply) continue;
    batch.update(doc.ref, {scopeKeys: keys});
    pending++; counts.updated++;
    if (pending === 400) { await batch.commit(); batch = db.batch(); pending = 0; }
  }
  if (apply && pending) await batch.commit();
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
module.exports = {backfill, keysForRequest};
