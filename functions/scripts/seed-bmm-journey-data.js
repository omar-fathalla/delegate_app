#!/usr/bin/env node
/**
 * TAS-1140: fixed fake data for the branches marketing manager Maestro
 * journey (maestro/flows/dev-bmm-2-penalties.yaml) on tashil-dev ONLY.
 *
 * Three penalties waiting for the branches marketing manager, on the
 * journey-only delegate seed-fake-tas414-del (Fake Company Alpha). Fixed ids
 * and whole-doc set(), so a rerun resets them instead of adding. Today's
 * check-ins of journey 1 come from seed-marketing-journey-data.js.
 *
 *   node scripts/seed-bmm-journey-data.js --project tashil-dev --apply
 *   node scripts/seed-bmm-journey-data.js --project tashil-dev --check
 *     (after the journey: every penalty has the status its decision saves)
 */
"use strict";

const {initializeApp} = require("firebase-admin/app");
const {getFirestore, Timestamp} = require("firebase-admin/firestore");

const PROJECT = "tashil-dev";
const ORG = "seed-fake-hr-org";
const CO = "seed-fake-co-alpha";
// [id, title, amount, status the journey must leave]
const PENALTIES = [
  ["seed-fake-tas1140-pen-approve", "رحلة TAS-1140 اعتماد مباشر", 100, "ISSUED"],
  ["seed-fake-tas1140-pen-forward", "رحلة TAS-1140 تمرير للمدير العام", 2000, "PENDING_GENERAL_MANAGER"],
  ["seed-fake-tas1140-pen-reject", "رحلة TAS-1140 تجربة الرفض", 50, "REJECTED_BRANCHES_MARKETING"],
];

async function check(db) {
  let bad = 0;
  for (const [id, , , want] of PENALTIES) {
    const snap = await db.doc(`penalties/${id}`).get();
    const got = snap.get("status");
    if (got !== want) bad++;
    console.log(`${got === want ? "ok  " : "FAIL"} penalties/${id} ${got} (want ${want})`);
    // TAS-1141: a rejection saves its reason.
    if (want.startsWith("REJECTED") && !snap.get("rejectionReason")) {
      bad++;
      console.log(`FAIL penalties/${id} has no rejectionReason`);
    }
  }
  if (bad) throw new Error(`${bad} check(s) failed`);
}

async function main() {
  const i = process.argv.indexOf("--project");
  if (i < 0 || process.argv[i + 1] !== PROJECT) {
    throw new Error(`refusing: --project must be ${PROJECT}`);
  }
  if (!process.argv.includes("--apply") && !process.argv.includes("--check")) {
    console.log(`dry run: would reset ${PENALTIES.length} pending penalties`);
    return;
  }
  initializeApp({projectId: PROJECT});
  const db = getFirestore();
  if (process.argv.includes("--check")) return check(db);

  // Newest first in the app's list: keep this order at its top.
  const now = Date.now();
  for (const [n, [id, title, fineAmount]] of PENALTIES.entries()) {
    const at = Timestamp.fromMillis(now - n * 60000);
    await db.doc(`penalties/${id}`).set({
      penaltyId: id, companyId: CO, companyUID: CO, companyName: "Fake Company Alpha",
      organizationId: ORG, organizationUID: ORG,
      createdById: "seed-fake-supervisor-alpha", createdByName: "Fake Supervisor alpha",
      createdByRole: "supervisor", title, category: "PROTOCOL_BREACH",
      incidentDescription: "مخالفة تجريبية للرحلة", fineAmount, currency: "EGP",
      status: "PENDING_BRANCHES_MARKETING", evidenceFiles: [],
      targetDelegateId: "seed-fake-tas414-del", targetDelegateName: "Fake Delegate TAS-414",
      branchId: "seed-fake-br-alpha", branchName: "Fake Branch Alpha",
      isRepeated: false, isConfidential: false, createdAt: at, updatedAt: at,
      seedTag: "journey-tas1140", isTestData: true, fake: true,
    });
    console.log(`penalty ${id} pending`);
  }
}

main().catch((e) => {
  console.error(`seed-bmm-journey-data: ${e.message}`);
  process.exit(1);
});
