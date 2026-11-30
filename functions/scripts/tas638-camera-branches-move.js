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
 * Before writing it saves the old values to
 *   qa-screens/backups/tas-638-camera-branches-before.json
 * (in the Tashil-Employee folder) and refuses to run if that file exists
 * (a second run never overwrites the real backup).
 *
 *   node scripts/tas638-camera-branches-move.js --project tashil-dev            (dry run)
 *   node scripts/tas638-camera-branches-move.js --project tashil-dev --apply
 */
"use strict";

const fs = require("fs");
const path = require("path");

const PROJECT = "tashil-dev";
const ORG = "org_dev_test";
// Western Desert, next to the TAS-561 sweep branches (28.5, 30.5): >100 km
// from Cairo (br_dev_test) and from the M31 in Alexandria. A few hundred
// metres apart so a later QR test can still tell them apart.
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

async function main() {
  if (argValue("--project") !== PROJECT) throw new Error(`refusing: --project must be ${PROJECT}`);
  const apply = process.argv.includes("--apply");
  const admin = require("firebase-admin");
  admin.initializeApp({projectId: PROJECT});
  const db = admin.firestore();

  const backup = {};
  for (const [id, m] of Object.entries(MOVES)) {
    for (const p of copies(id)) {
      const snap = await db.doc(p).get();
      if (!snap.exists) {
        console.log(`${p}: missing, skipped`);
        continue;
      }
      const x = snap.data();
      backup[p] = {name: x.name, latitude: x.latitude, longitude: x.longitude, location: x.location ?? null};
      console.log(`${p} «${x.name}» now ${x.latitude},${x.longitude} -> ${m.latitude},${m.longitude}`);
    }
  }
  if (!Object.keys(backup).length) throw new Error("no branch found");
  if (!apply) {
    console.log("dry run: nothing written (add --apply)");
    return;
  }
  if (fs.existsSync(BACKUP)) throw new Error(`backup ${BACKUP} already exists; refusing to overwrite it`);
  fs.mkdirSync(path.dirname(BACKUP), {recursive: true});
  fs.writeFileSync(BACKUP, JSON.stringify(backup, null, 2));
  console.log(`backup written: ${BACKUP}`);

  for (const [id, m] of Object.entries(MOVES)) {
    for (const p of copies(id)) {
      if (!backup[p]) continue;
      await db.doc(p).update({
        latitude: m.latitude,
        longitude: m.longitude,
        location: {latitude: m.latitude, longitude: m.longitude},
        movedFor: "TAS-638",
        movedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      console.log(`moved ${p} to ${m.latitude},${m.longitude}`);
    }
  }
}

main().catch((e) => {
  console.error(`tas638-camera-branches-move: ${e.message}`);
  process.exit(1);
});
