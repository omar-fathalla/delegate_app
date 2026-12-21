#!/usr/bin/env node
/**
 * TAS-415: fixed fake data for the supervisor delegate Maestro journey
 * (maestro/flows/dev-delegate-supervisor-*.yaml) on tashil-dev ONLY.
 * Account: seed beta-4 (seed-fake-del-beta-4 in seed-fake-co-beta), on the
 * Android emulator (docs/DEV_ENVIRONMENT.md).
 *
 * TAS-434 (user decision 2026-11-28): there is no "supervisor delegate".
 * beta-4 is now a plain delegate (position Promoter), and the journey checks
 * it is treated as one: the two photos below by beta 1 and beta 2 must NOT
 * show in its monthly report (no manager view).
 *
 * Every write has a fixed id and seedTag `journey-tas415`, so a rerun resets
 * instead of adding. It writes two field photos this month by two other beta
 * delegates on the approved fake permission seed-fake-tas392-pp3, so the
 * company has other delegates' photos this month that a plain delegate must
 * not see. Nothing is deleted.
 *
 *   node scripts/seed-supervisor-delegate-journey-data.js --project tashil-dev
 *   node scripts/seed-supervisor-delegate-journey-data.js --project tashil-dev --apply
 */
"use strict";

const {initializeApp} = require("firebase-admin/app");
const {GeoPoint, getFirestore, Timestamp} = require("firebase-admin/firestore");
const PROJECT = "tashil-dev";
const ORG = "seed-fake-hr-org";
const CO = "seed-fake-co-beta";
const SUPERVISOR = "seed-fake-del-beta-4";
const PERMISSION = "seed-fake-tas392-pp3";

function argValue(name) {
  const i = process.argv.indexOf(name);
  return i >= 0 ? process.argv[i + 1] : undefined;
}

async function main() {
  if (argValue("--project") !== PROJECT) {
    throw new Error(`refusing: --project must be ${PROJECT}`);
  }
  if (!process.argv.includes("--apply")) {
    console.log(`dry run: would write 2 field photos in ${CO} for ${SUPERVISOR}'s report`);
    return;
  }
  initializeApp({ projectId: PROJECT });
  const db = getFirestore();
  const T = Timestamp;
  const now = new Date();
  const at = (h) => {
    const d = new Date(now);
    d.setHours(h, 0, 0, 0);
    return T.fromDate(d);
  };
  const tag = { seedTag: "journey-tas415", isTestData: true, fake: true };

  const company = `organizations/${ORG}/companies/${CO}`;
  const sup = await db.doc(`${company}/delegates/${SUPERVISOR}`).get();
  if (!sup.exists) {
    throw new Error(`missing fake delegate ${SUPERVISOR}; run hr-web-fake-accounts.js --apply first`);
  }
  if (String(sup.get("position")) !== "Promoter") {
    throw new Error(`${SUPERVISOR} position is ${sup.get("position")}, expected Promoter (TAS-434); rerun hr-web-fake-accounts.js --apply`);
  }
  const pp = db.doc(`${company}/photo_permissions/${PERMISSION}`);
  const perm = await pp.get();
  if (!perm.exists) throw new Error(`missing fake permission ${PERMISSION}`);
  const p = perm.data();
  // The image is the dev photo already used by the fake data (no new upload).
  const tmpl = (await db.collectionGroup("captured_photos")
    .where("companyUID", "==", CO).limit(1).get()).docs[0]?.data();

  for (const [id, uid, name, h] of [
    ["seed-fake-tas415-photo-1", "seed-fake-del-beta-1", "Fake Delegate beta 1", 9],
    ["seed-fake-tas415-photo-2", "seed-fake-del-beta-2", "Fake Delegate beta 2", 11],
  ]) {
    await pp.collection("captured_photos").doc(id).set({
      permissionId: PERMISSION, branchId: p.branchId ?? tmpl?.branchId ?? "",
      branchName: p.branchName ?? tmpl?.branchName ?? "Fake Branch Beta",
      monthKey: now.toISOString().slice(0, 7), delegateName: name, delegateUID: uid,
      companyName: "Fake Company Beta", companyUID: CO, organizationUID: ORG,
      photoUrl: tmpl?.photoUrl ?? "", capturedAt: at(h), comment: "صورة تجريبية TAS-415",
      location: new GeoPoint(0, 0), ...tag,
    });
    console.log(`photo ${id}`);
  }
}

main().catch((e) => {
  console.error(`seed-supervisor-delegate-journey-data: ${e.message}`);
  process.exit(1);
});
