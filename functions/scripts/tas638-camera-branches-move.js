#!/usr/bin/env node
/**
 * TAS-638 (user decision 2026-11-30): move the TAS-333 / TAS-422 camera
 * branches of org_dev_test off the M31's spot (31.2, 29.885) so delegate
 * journey 2 («أنت خارج نطاق العمل») runs on the M31 again instead of being
 * skipped by seed-delegate-journey-data.js. tashil-dev ONLY.
 *
 * Only the coordinates change (latitude, longitude, location), on both copies
 * of each branch: organizations/org_dev_test/branches/<id> and branches/<id>.
 * Name, radius, status, QR and seedTag are left as they are.
 *
 * Safety (Grok review on #754):
 * - Backup first: the whole docs, encoded with doc-backup.js toJson (GeoPoint
 *   and Timestamp kept), to
 *     qa-screens/backups/tas-638-camera-branches-before.json
 *   (Tashil-Employee folder, mode 0600). It is never overwritten.
 * - All writes go in one batch: all six or none.
 * - A rerun after a failed write keeps the existing backup and only writes the
 *   docs that are not on their target yet.
 *
 *   node scripts/tas638-camera-branches-move.js --project tashil-dev            (dry run)
 *   node scripts/tas638-camera-branches-move.js --project tashil-dev --apply
 */
"use strict";

const {initializeApp} = require("firebase-admin/app");
const {FieldValue, getFirestore} = require("firebase-admin/firestore");
const fs = require("fs");
const path = require("path");
const {toJson} = require("./doc-backup");

const PROJECT = "tashil-dev";
const ORG = "org_dev_test";
// Western Desert, next to the TAS-561 sweep branches (28.5, 30.5): >100 km
// from Cairo (br_dev_test) and from the M31 in Alexandria. About 1.5 km apart
// (0.01° each way), so a later test can still tell them apart.
const MOVES = {
  "seed-fake-tas333-dev-near": {latitude: 28.52, longitude: 30.52},
  "seed-fake-tas422-dev-near": {latitude: 28.53, longitude: 30.53},
  "seed-fake-tas422-dev-near2": {latitude: 28.54, longitude: 30.54},
};
const BACKUP = "/Users/fathalla/Tashil-Employee/qa-screens/backups/tas-638-camera-branches-before.json";

function argValue(name) {
  const i = process.argv.indexOf(name);
  return i >= 0 ? process.argv[i + 1] : undefined;
}

function copies(id) {
  return [`organizations/${ORG}/branches/${id}`, `branches/${id}`];
}

function onTarget(x, m) {
  return x.latitude === m.latitude && x.longitude === m.longitude;
}

async function main() {
  if (argValue("--project") !== PROJECT) throw new Error(`refusing: --project must be ${PROJECT}`);
  const apply = process.argv.includes("--apply");
  initializeApp({projectId: PROJECT});
  const db = getFirestore();

  const found = [];
  for (const [id, m] of Object.entries(MOVES)) {
    for (const p of copies(id)) {
      const snap = await db.doc(p).get();
      if (!snap.exists) {
        console.log(`${p}: missing, skipped`);
        continue;
      }
      const x = snap.data();
      const name = x.branchName ?? x.name;
      const done = onTarget(x, m);
      console.log(`${p} «${name}» now ${x.latitude},${x.longitude}` +
        (done ? " (already on target)" : ` -> ${m.latitude},${m.longitude}`));
      found.push({snap, m, done});
    }
  }
  if (!found.length) throw new Error("no branch found");
  const todo = found.filter((f) => !f.done);
  if (!apply) {
    console.log(`dry run: ${todo.length} to move, nothing written (add --apply)`);
    return;
  }
  if (!todo.length) {
    console.log("nothing to move: every branch is on its target");
    return;
  }

  if (fs.existsSync(BACKUP)) {
    console.log(`backup ${BACKUP} already exists: kept as it is (rerun)`);
  } else {
    fs.mkdirSync(path.dirname(BACKUP), {recursive: true});
    const body = JSON.stringify({
      project: PROJECT, script: "tas638-camera-branches-move.js", takenAt: new Date().toISOString(),
      docs: found.map(({snap}) => ({
        path: snap.ref.path,
        updateTime: snap.updateTime.toDate().toISOString(),
        data: toJson(snap.data()),
      })),
    }, null, 2);
    fs.writeFileSync(BACKUP, body, {flag: "wx", mode: 0o600});
    console.log(`backup written: ${BACKUP}`);
  }

  const batch = db.batch();
  for (const {snap, m} of todo) {
    batch.update(snap.ref, {
      latitude: m.latitude,
      longitude: m.longitude,
      location: {latitude: m.latitude, longitude: m.longitude},
      movedFor: "TAS-638",
      movedAt: FieldValue.serverTimestamp(),
    });
  }
  await batch.commit();
  for (const {snap, m} of todo) console.log(`moved ${snap.ref.path} to ${m.latitude},${m.longitude}`);
}

main().catch((e) => {
  console.error(`tas638-camera-branches-move: ${e.message}`);
  process.exit(1);
});
