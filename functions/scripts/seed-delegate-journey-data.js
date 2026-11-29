#!/usr/bin/env node
/**
 * TAS-410: fixed fake data for the delegate Maestro journey
 * (maestro/flows/dev-delegate-[1-5]-*.yaml) on tashil-dev ONLY.
 * Account: the M31 delegate dlg_dev_test_1 (org_dev_test / co_dev_test).
 *
 * Every write has a fixed id and seedTag `journey-tas410`, so a rerun resets
 * instead of adding:
 * - a shared task (assignedTo "all") back to pending, and the delegate's own
 *   progress on it (tasks/<id>/completions/dlg_dev_test_1) removed, so
 *   «ابدأ» works on every run (TAS-368);
 * - an own task back to pending;
 * - one issued penalty on the delegate («مخالفاتي»);
 * - one unread notification.
 * It also removes pending requests a failed run left behind (reason
 * «Maestro TAS-410 …»), and refuses to run while the delegate has an open check-in today
 * (journey 2 expects «خارج النطاق», TAS-361), and prints it.
 * TAS-561 (user decision 2026-11-29): the delegate's organizationName is
 * filled from organizations/org_dev_test.name when it is empty (only then),
 * so the home shows the chain chip journey 1 taps.
 *
 *   node scripts/seed-delegate-journey-data.js --project tashil-dev
 *   node scripts/seed-delegate-journey-data.js --project tashil-dev --apply
 */
"use strict";

const PROJECT = "tashil-dev";
const ORG = "org_dev_test";
const CO = "co_dev_test";
const DEL = "dlg_dev_test_1";
const DEL_NAME = "مندوب تجريبي";
const STAFF = "seed-fake-supervisor-tas410";
const STAFF_NAME = "Fake Supervisor TAS-410";

function argValue(name) {
  const i = process.argv.indexOf(name);
  return i >= 0 ? process.argv[i + 1] : undefined;
}

async function main() {
  if (argValue("--project") !== PROJECT) {
    throw new Error(`refusing: --project must be ${PROJECT}`);
  }
  const apply = process.argv.includes("--apply");
  if (!apply) {
    console.log(`dry run: would reset 2 tasks, 1 penalty and 1 notification for ${DEL}`);
    return;
  }
  const admin = require("firebase-admin");
  admin.initializeApp({ projectId: PROJECT });
  const db = admin.firestore();
  const T = admin.firestore.Timestamp;
  const now = new Date();
  const dayAt = (n, h) => {
    const d = new Date(now.getTime() + n * 86400000);
    d.setHours(h, 0, 0, 0);
    return T.fromDate(d);
  };
  const tag = { seedTag: "journey-tas410", isTestData: true, fake: true };

  const del = await db.doc(`organizations/${ORG}/companies/${CO}/delegates/${DEL}`).get();
  if (!del.exists) throw new Error(`missing fake delegate ${DEL}`);

  if (!String(del.data().organizationName || "").trim()) {
    const org = await db.doc(`organizations/${ORG}`).get();
    const name = String((org.data() || {}).name || "").trim();
    if (!name) throw new Error(`organizations/${ORG} has no name`);
    await del.ref.update({ organizationName: name });
    console.log(`filled ${DEL} organizationName «${name}» (was empty, TAS-561)`);
  }

  // An open check-in would turn journey 2 into a check-out; never close it
  // here (that is real attendance data), just stop with a clear reason.
  const recent = await db.collection("attendance_logs")
    .where("delegateId", "==", DEL).orderBy("timestamp", "desc").limit(1).get();
  const last = recent.docs[0];
  if (last && last.data().type === "check_in" && !last.data().checkOutTime) {
    throw new Error(`open check-in ${last.id} for ${DEL}; check out first`);
  }

  // Requests a failed journey run left pending (journeys 4 and 8 cancel
  // their own at the end). Only the journey's own ones: pending, reason
  // starting with "Maestro TAS-410"; the delegate may delete these itself.
  const left = await db.collection("leave_requests").where("delegateUid", "==", DEL).get();
  for (const r of left.docs) {
    const x = r.data();
    if (x.status === "pending" && String(x.reason || "").startsWith("Maestro TAS-410")) {
      await r.ref.delete();
      console.log(`removed leftover journey request ${r.id}`);
    }
  }

  const tasks = [
    ["seed-fake-tas410-shared", "مهمة للكل (تجريبي TAS-410)",
      "مهمة مشتركة لكل مناديب الشركة. كل مندوب بيعلّم تقدّمه لوحده.", "all", "الكل"],
    ["seed-fake-tas410-own", "مهمتي (تجريبي TAS-410)",
      "مهمة فردية للمندوب التجريبي.", DEL, DEL_NAME],
  ];
  for (const [id, title, description, assignedTo, assignedToName] of tasks) {
    const ref = db.doc(`organizations/${ORG}/tasks/${id}`);
    await ref.set({
      uid: id, title, description, priority: "medium", status: "pending",
      assignedTo, assignedToName, companyId: CO, createdBy: STAFF,
      createdByName: STAFF_NAME, dueDate: dayAt(3, 17), createdAt: dayAt(-1, 10),
      completedAt: null, completedBy: null, notes: null, ...tag,
    });
    await ref.collection("completions").doc(DEL).delete();
    // Journey 10 adds a proof photo every run (3 at most): start empty.
    await ref.collection("proofs").doc(DEL).delete();
    console.log(`task ${id} pending`);
  }

  await db.doc("penalties/seed-fake-tas410-pen-1").set({
    penaltyId: "seed-fake-tas410-pen-1", companyId: CO, companyUID: CO,
    companyName: "شركة تجريبية DEV", organizationId: ORG, organizationUID: ORG,
    createdById: STAFF, createdByName: STAFF_NAME, createdByRole: "supervisor",
    title: "تأخير عن الشيفت (تجريبي TAS-410)", category: "PROTOCOL_BREACH",
    incidentDescription: "مخالفة تجريبية لرحلة المندوب", fineAmount: 50,
    currency: "EGP", status: "ISSUED", evidenceFiles: [],
    targetDelegateId: DEL, targetDelegateName: DEL_NAME,
    branchName: "فرع تجريبي DEV", isRepeated: false, isConfidential: false,
    createdAt: dayAt(-2, 10), issuedAt: dayAt(-2, 10), updatedAt: dayAt(-2, 10), ...tag,
  });
  console.log("penalty seed-fake-tas410-pen-1");

  await db.doc("notifications/seed-fake-tas410-notif-1").set({
    delegateUid: DEL, organizationId: ORG, organizationUID: ORG, companyId: CO,
    companyUID: CO, type: "announcement", title: "إعلان تجريبي TAS-410",
    body: "ده إشعار تجريبي لرحلة المندوب.", message: "ده إشعار تجريبي لرحلة المندوب.",
    isRead: false, createdAt: dayAt(0, 9), timestamp: dayAt(0, 9), deletedBy: [],
    createdBy: STAFF, senderName: STAFF_NAME, ...tag,
  });
  console.log("notification seed-fake-tas410-notif-1");
}

main().catch((e) => {
  console.error(`seed-delegate-journey-data: ${e.message}`);
  process.exit(1);
});
