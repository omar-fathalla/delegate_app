#!/usr/bin/env node
/**
 * TAS-415: fixed fake data for the supervisor delegate Maestro journey
 * (maestro/flows/dev-delegate-supervisor-*.yaml) on tashil-dev ONLY.
 * Account: seed beta-4 (seed-fake-del-beta-4, position Supervisor in
 * seed-fake-co-beta), on the Android emulator (docs/DEV_ENVIRONMENT.md).
 *
 * Every write has a fixed id and seedTag `journey-tas415`, so a rerun resets
 * instead of adding. It writes two field photos this month by two other beta
 * delegates on the approved fake permission seed-fake-tas392-pp3, so the
 * monthly photo report shows the manager view (active delegates, «حسب
 * المندوب») with more than one delegate. Nothing is deleted.
 *
 *   node scripts/seed-supervisor-delegate-journey-data.js --project tashil-dev
 *   node scripts/seed-supervisor-delegate-journey-data.js --project tashil-dev --apply
 */
"use strict";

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
  const admin = require("firebase-admin");
  admin.initializeApp({ projectId: PROJECT });
  const db = admin.firestore();
  const T = admin.firestore.Timestamp;
  const now = new Date();
  const at = (h) => {
    const d = new Date(now);
    d.setHours(h, 0, 0, 0);
    return T.fromDate(d);
  };
  const tag = { seedTag: "journey-tas415", isTestData: true, fake: true };

  const company = `organizations/${ORG}/companies/${CO}`;
  const sup = await db.doc(`${company}/delegates/${SUPERVISOR}`).get();
  if (!sup.exists || String(sup.get("position")) !== "Supervisor") {
    throw new Error(`missing fake supervisor ${SUPERVISOR}; run hr-web-fake-accounts.js --apply first`);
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
      location: new admin.firestore.GeoPoint(0, 0), ...tag,
    });
    console.log(`photo ${id}`);
  }
}

main().catch((e) => {
  console.error(`seed-supervisor-delegate-journey-data: ${e.message}`);
  process.exit(1);
});
