#!/usr/bin/env node
/**
 * TAS-707: turn tracking back on for delegate_tracking docs that a check-out
 * from an app before 1.15.0 (e00c88a2) left with `isTrackingEnabled: false`.
 * A pause the supervisor made stays (user decision 6 Dec 2026: a pause lasts
 * until the supervisor turns tracking back on).
 *
 *   node scripts/dev/tas707-restore-tracking-switch.js                    # dry run on tashil-dev
 *   node scripts/dev/tas707-restore-tracking-switch.js --apply            # write on tashil-dev
 *   node scripts/dev/tas707-restore-tracking-switch.js --project <id>     # another project (prod: only with the user's yes)
 *   node scripts/dev/tas707-restore-tracking-switch.js --self-test        # the rules below, no Firestore
 *
 * Every doc with `isTrackingEnabled == false` (any currentStatus) goes in one
 * of three lists:
 *   restore  no `trackingUpdatedAt`: no supervisor ever touched the switch,
 *            so an old check-out wrote it. Or the supervisor's last action
 *            turned it on.
 *   keep     the supervisor's last action (toggle for this delegate, or a
 *            bulk toggle by the same supervisor within 10 s) turned it off.
 *   manual   `trackingUpdatedAt` without a matching audit (the toggle writes
 *            the doc before the audit), or a missing time. Never written.
 *
 * A restore writes `isTrackingEnabled: true` only (not a supervisor action,
 * so no trackingUpdatedBy/At) and one audit row `type: tas707_restore`.
 * Prints `verifiedAt` before and after every write, to show the trigger
 * onDelegateTrackingWritten changed nothing. Needs ADC. Prints no secrets.
 */
"use strict";
const path = require("path");
const assert = require("assert");

const BULK_WINDOW_MS = 10 * 1000;

const ms = (v) => {
  if (!v) return null;
  if (typeof v.toMillis === "function") return v.toMillis();
  if (v instanceof Date) return v.getTime();
  if (typeof v === "string") {
    const t = Date.parse(v);
    return Number.isNaN(t) ? null : t;
  }
  return null;
};

/**
 * The list a paused doc goes in.
 * @param {object} doc the delegate_tracking data (isTrackingEnabled false)
 * @param {string} delegateId
 * @param {object[]} audits security_audit_logs rows of type
 *   geofence_tracking_toggle / geofence_tracking_bulk_toggle
 * @return {{list: "restore"|"keep"|"manual", why: string}}
 */
function classify(doc, delegateId, audits) {
  if (doc.trackingUpdatedAt == null) {
    return {list: "restore", why: "no supervisor action on record"};
  }
  const at = ms(doc.trackingUpdatedAt);
  if (at == null) return {list: "manual", why: "trackingUpdatedAt unreadable"};
  const by = doc.trackingUpdatedBy;
  const matches = audits.filter((a) => {
    const t = ms(a.timestamp) ?? ms(a.createdAt);
    if (t == null) return false;
    if (a.type === "geofence_tracking_toggle") {
      return a.delegateId === delegateId && Math.abs(t - at) <= BULK_WINDOW_MS;
    }
    if (a.type === "geofence_tracking_bulk_toggle") {
      return by != null && a.supervisorId === by && Math.abs(t - at) <= BULK_WINDOW_MS;
    }
    return false;
  });
  if (matches.length === 0) return {list: "manual", why: "no audit matches trackingUpdatedAt"};
  const latest = matches.reduce((a, b) =>
    (ms(a.timestamp) ?? ms(a.createdAt)) >= (ms(b.timestamp) ?? ms(b.createdAt)) ? a : b);
  if (latest.enabled === false) return {list: "keep", why: `supervisor paused (${latest.type})`};
  if (latest.enabled === true) {
    return {list: "restore", why: `supervisor turned it on (${latest.type}), an old check-out turned it off`};
  }
  return {list: "manual", why: "audit without enabled"};
}

function selfTest() {
  const t = (s) => new Date(s);
  const at = t("2026-12-06T10:00:00Z");
  assert.strictEqual(classify({}, "d1", []).list, "restore");
  assert.strictEqual(classify({trackingUpdatedAt: at, trackingUpdatedBy: "s1"}, "d1", []).list, "manual");
  assert.strictEqual(classify({trackingUpdatedAt: at, trackingUpdatedBy: "s1"}, "d1", [
    {type: "geofence_tracking_toggle", delegateId: "d1", enabled: false, timestamp: t("2026-12-06T10:00:02Z")},
  ]).list, "keep");
  assert.strictEqual(classify({trackingUpdatedAt: at, trackingUpdatedBy: "s1"}, "d1", [
    {type: "geofence_tracking_toggle", delegateId: "d1", enabled: true, timestamp: t("2026-12-06T10:00:01Z")},
  ]).list, "restore");
  // A bulk pause has no delegateId: matched by supervisor and time.
  assert.strictEqual(classify({trackingUpdatedAt: at, trackingUpdatedBy: "s1"}, "d1", [
    {type: "geofence_tracking_bulk_toggle", supervisorId: "s1", enabled: false, timestamp: t("2026-12-06T10:00:03Z")},
  ]).list, "keep");
  // Another supervisor's bulk, or another delegate's toggle, is no match.
  assert.strictEqual(classify({trackingUpdatedAt: at, trackingUpdatedBy: "s1"}, "d1", [
    {type: "geofence_tracking_bulk_toggle", supervisorId: "s2", enabled: false, timestamp: at},
    {type: "geofence_tracking_toggle", delegateId: "d2", enabled: false, timestamp: at},
  ]).list, "manual");
  // Far from trackingUpdatedAt: no match.
  assert.strictEqual(classify({trackingUpdatedAt: at, trackingUpdatedBy: "s1"}, "d1", [
    {type: "geofence_tracking_toggle", delegateId: "d1", enabled: false, timestamp: t("2026-12-06T11:00:00Z")},
  ]).list, "manual");
  console.log("self-test ok");
}

async function main() {
  const args = process.argv.slice(2);
  if (args.includes("--self-test")) return selfTest();
  const pi = args.indexOf("--project");
  const project = pi >= 0 ? args[pi + 1] : "tashil-dev";
  const apply = args.includes("--apply");
  const adminPath = process.env.FIREBASE_ADMIN_PATH ||
    path.resolve(__dirname, "../../functions/node_modules/firebase-admin");
  const {initializeApp} = require(path.join(adminPath, "lib/app"));
  const {FieldValue, getFirestore} = require(path.join(adminPath, "lib/firestore"));
  initializeApp({projectId: project});
  const db = getFirestore();

  const paused = await db.collection("delegate_tracking").where("isTrackingEnabled", "==", false).get();
  const audits = (await db.collection("security_audit_logs")
    .where("type", "in", ["geofence_tracking_toggle", "geofence_tracking_bulk_toggle"]).get())
    .docs.map((d) => d.data());

  const lists = {restore: [], keep: [], manual: []};
  for (const d of paused.docs) {
    const r = classify(d.data(), d.id, audits);
    lists[r.list].push({id: d.id, status: d.data().currentStatus ?? "-", why: r.why,
      trackingUpdatedAt: d.data().trackingUpdatedAt ?? null});
  }
  console.log(`project ${project}, ${apply ? "APPLY" : "dry run"}: ${paused.size} paused docs`);
  for (const name of ["restore", "keep", "manual"]) {
    console.log(`\n${name} (${lists[name].length})`);
    for (const x of lists[name]) console.log(`  ${x.id}  [${x.status}]  ${x.why}`);
  }
  if (!apply) return;

  for (const x of lists.restore) {
    const ref = db.collection("delegate_tracking").doc(x.id);
    const snap = await ref.get();
    const before = snap.get("verifiedAt");
    // TAS-707 review 3: only if nothing changed since the list was read
    // (a supervisor pausing meanwhile wins), and it is still off.
    if (snap.get("isTrackingEnabled") !== false ||
        ms(snap.get("trackingUpdatedAt")) !== ms(x.trackingUpdatedAt)) {
      console.log(`  skipped ${x.id}: changed since the list was read`);
      continue;
    }
    try {
      await ref.update({isTrackingEnabled: true}, {lastUpdateTime: snap.updateTime});
    } catch (e) {
      console.log(`  skipped ${x.id}: changed while writing`);
      continue;
    }
    await db.collection("security_audit_logs").add({
      type: "tas707_restore",
      action: "restore_tracking_switch",
      delegateId: x.id,
      reason: x.why,
      timestamp: FieldValue.serverTimestamp(),
    });
    await new Promise((r) => setTimeout(r, 1500));
    const after = (await ref.get()).get("verifiedAt");
    const same = ms(before) === ms(after);
    console.log(`  wrote ${x.id}: verifiedAt ${same ? "unchanged" : "CHANGED"}`);
  }
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
