#!/usr/bin/env node
/**
 * TAS-561 (user decision 2026-11-29): move the two M31 sweep branches of
 * org_dev_test far from the M31 so journey 2 («أنت خارج نطاق العمل») can be
 * tested again. tashil-dev ONLY. Name and status are not touched.
 *
 * Before writing it saves the old coordinates to
 *   qa-screens/backups/tas-561-sweep-branches-before.json
 * (in the Tashil-Employee folder) and refuses to run if that file exists
 * (so a second run never overwrites the real backup).
 *
 *   node scripts/tas561-sweep-move.js --project tashil-dev            (dry run)
 *   node scripts/tas561-sweep-move.js --project tashil-dev --apply
 */
"use strict";

const {initializeApp} = require("firebase-admin/app");
const {FieldValue, getFirestore} = require("firebase-admin/firestore");
const fs = require("fs");
const path = require("path");

const PROJECT = "tashil-dev";
const ORG = "org_dev_test";
// Western Desert: >100 km from Cairo (br_dev_test) and Alexandria (the M31).
const MOVES = {
  "seed-fake-m31sweep-dev": { latitude: 28.5, longitude: 30.5 },
  "seed-fake-m31sweep-dev2": { latitude: 28.51, longitude: 30.51 },
};
const BACKUP = "/Users/fathalla/Tashil-Employee/qa-screens/backups/tas-561-sweep-branches-before.json";

function argValue(name) {
  const i = process.argv.indexOf(name);
  return i >= 0 ? process.argv[i + 1] : undefined;
}

async function main() {
  if (argValue("--project") !== PROJECT) throw new Error(`refusing: --project must be ${PROJECT}`);
  const apply = process.argv.includes("--apply");
  initializeApp({ projectId: PROJECT });
  const db = getFirestore();

  const backup = {};
  for (const id of Object.keys(MOVES)) {
    const snap = await db.doc(`organizations/${ORG}/branches/${id}`).get();
    if (!snap.exists) throw new Error(`missing branch ${id}`);
    const x = snap.data();
    backup[id] = { name: x.name, latitude: x.latitude, longitude: x.longitude, location: x.location };
    console.log(`${id} «${x.name}» now ${x.latitude},${x.longitude} -> ${MOVES[id].latitude},${MOVES[id].longitude}`);
  }
  if (!apply) {
    console.log("dry run: nothing written (add --apply)");
    return;
  }
  if (fs.existsSync(BACKUP)) throw new Error(`backup ${BACKUP} already exists; refusing to overwrite it`);
  fs.mkdirSync(path.dirname(BACKUP), { recursive: true });
  fs.writeFileSync(BACKUP, JSON.stringify(backup, null, 2));
  console.log(`backup written: ${BACKUP}`);

  for (const [id, m] of Object.entries(MOVES)) {
    await db.doc(`organizations/${ORG}/branches/${id}`).update({
      latitude: m.latitude,
      longitude: m.longitude,
      location: { latitude: m.latitude, longitude: m.longitude },
      movedFor: "TAS-561",
      movedAt: FieldValue.serverTimestamp(),
    });
    console.log(`moved ${id} to ${m.latitude},${m.longitude}`);
  }
}

main().catch((e) => {
  console.error(`tas561-sweep-move: ${e.message}`);
  process.exit(1);
});
