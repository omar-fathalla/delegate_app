#!/usr/bin/env node
/**
 * TAS-414: fixed fake data for the company supervisor Maestro journey
 * (maestro/flows/dev-supervisor-*.yaml) on tashil-dev ONLY.
 * Account: seed-fake-supervisor-alpha (company supervisor of
 * seed-fake-co-alpha, org seed-fake-hr-org). Not the M31's org.
 *
 * Every write has a fixed id and seedTag `journey-tas414`, so a rerun resets
 * instead of adding:
 * - a journey-only fake delegate `seed-fake-tas414-del` (no Auth user, so no
 *   device ever logs in with it; an approved unbind cannot hand anyone's
 *   binding to a real device);
 * - two pending leave requests on it (one to approve, one to reject) and two
 *   pending device unbind requests (same), written whole with set() so the
 *   decision fields of the last run are gone;
 * - the server decision notifications of the last run
 *   (`leave_<id>_<status>`, `unbind_<id>_<status>`, TAS-371) are deleted, so
 *   a new run proves the trigger wrote them again;
 * - tasks the journey created (title contains `[journey-tas414]`) and the
 *   journey delegate's penalties made by createSupervisorPenalty (TAS-424)
 *   are deleted: only what the journey itself made.
 * It refuses to run if onLeaveRequestDecided / onUnbindRequestDecided are not
 * deployed on tashil-dev (the journey would then pass without the server).
 *
 * TAS-634:
 * - Fake Company Alpha is linked to the «فتح الله (تجريبي)» chain (TAS-487),
 *   so autoLinkOnDelegateWrite keeps a second copy of the journey delegate
 *   under that chain (organizations/<chain>/companies/seed-fake-co-alpha/...)
 *   and the app hides «طلب حذف» on purpose. The seed resets the status and
 *   binding fields of every copy with the same uid, not only the
 *   seed-fake-hr-org one.
 * - The journey delegate is journey-only: sweeps must not add leave requests
 *   to it. A pending or approved leave of another run on the day journey 4
 *   approves (+3) would make _leaveOverlapGate stop the approval, so the seed
 *   stops and prints its id instead of deleting someone else's fake data.
 *
 *   node scripts/seed-supervisor-journey-data.js --project tashil-dev --apply
 *   node scripts/seed-supervisor-journey-data.js --project tashil-dev --check <runStartMs>
 *     (after the journey: the 4 decision notifications exist and are newer
 *      than the run start, and no renewal request was written)
 */
"use strict";

const {initializeApp} = require("firebase-admin/app");
const {getFirestore, Timestamp} = require("firebase-admin/firestore");
const {execFileSync} = require("child_process");

const PROJECT = "tashil-dev";
const ORG = "seed-fake-hr-org";
const CO = "seed-fake-co-alpha";
const DEL = "seed-fake-tas414-del";
const DEL_NAME = "Fake Delegate TAS-414";
const TEMPLATE = "seed-fake-del-alpha-3";
const TITLE_TAG = "[journey-tas414]";
const LEAVES = ["seed-fake-tas414-leave-approve", "seed-fake-tas414-leave-reject"];
const UNBINDS = ["seed-fake-tas414-unbind-approve", "seed-fake-tas414-unbind-reject"];
const EXPECTED = [
  `leave_${LEAVES[0]}_approved`, `leave_${LEAVES[1]}_rejected`,
  `unbind_${UNBINDS[0]}_approved`, `unbind_${UNBINDS[1]}_rejected`,
];

function argValue(name) {
  const i = process.argv.indexOf(name);
  return i >= 0 ? process.argv[i + 1] : undefined;
}

function deployed(fn) {
  try {
    execFileSync("gcloud", ["functions", "describe", fn, "--project", PROJECT,
      "--region", "us-central1", "--format", "value(name)"], {stdio: "pipe"});
    return true;
  } catch (_) {
    return false;
  }
}

async function check(db, sinceMs) {
  let bad = 0;
  for (const id of EXPECTED) {
    const snap = await db.doc(`notifications/${id}`).get();
    const at = snap.exists ? snap.get("createdAt")?.toMillis?.() ?? 0 : 0;
    const ok = snap.exists && at >= sinceMs && snap.get("createdBy") === "system";
    if (!ok) bad++;
    console.log(`${ok ? "ok  " : "FAIL"} notifications/${id}${snap.exists ? "" : " missing"}`);
  }
  // Journey 7 only views renewal: no renewal request may appear in this run
  // (nothing reaches createSubscriptionCheckout / Paymob).
  const renewals = (await db.collection("delegate_subscription_requests")
    .where("companyUID", "==", CO).get()).docs.filter((d) =>
    String(d.get("type") || d.get("requestType") || "") === "renewal" &&
    (d.get("createdAt")?.toMillis?.() ?? 0) >= sinceMs);
  console.log(`${renewals.length ? "FAIL" : "ok  "} no renewal request written (${renewals.length})`);
  if (renewals.length) bad++;
  // Journey 6: the company supervisor's penalty is ISSUED at once (TAS-424).
  const pen = (await db.collection("penalties").where("targetDelegateId", "==", DEL).get()).docs
    .filter((d) => d.get("createdVia") === "createSupervisorPenalty" &&
      (d.get("createdAt")?.toMillis?.() ?? 0) >= sinceMs);
  const penOk = pen.length === 1 && pen[0].get("status") === "ISSUED" &&
    pen[0].get("createdByRole") === "company_supervisor";
  console.log(`${penOk ? "ok  " : "FAIL"} one ISSUED penalty by the company supervisor (${pen.length})`);
  if (!penOk) bad++;
  if (bad) throw new Error(`${bad} check(s) failed`);
}

async function main() {
  if (argValue("--project") !== PROJECT) {
    throw new Error(`refusing: --project must be ${PROJECT}`);
  }
  initializeApp({projectId: PROJECT});
  const db = getFirestore();

  if (process.argv.includes("--check")) {
    await check(db, Number(argValue("--check")));
    return;
  }
  if (!process.argv.includes("--apply")) {
    console.log(`dry run: would reset ${DEL}, 2 leave and 2 unbind requests, their notifications and ${TITLE_TAG} tasks`);
    return;
  }
  for (const fn of ["onLeaveRequestDecided", "onUnbindRequestDecided"]) {
    if (!deployed(fn)) throw new Error(`${fn} is not deployed on ${PROJECT}`);
  }

  const T = Timestamp;
  const now = new Date();
  const dayAt = (n, h) => {
    const d = new Date(now.getTime() + n * 86400000);
    d.setHours(h, 0, 0, 0);
    return T.fromDate(d);
  };
  const tag = {seedTag: "journey-tas414", isTestData: true, fake: true};
  const company = `organizations/${ORG}/companies/${CO}`;

  // The journey's own delegate: a copy of a seed delegate with its own ids.
  const tmpl = await db.doc(`${company}/delegates/${TEMPLATE}`).get();
  if (!tmpl.exists) throw new Error(`missing ${TEMPLATE}; run hr-web-fake-accounts.js --apply first`);
  const t = tmpl.data();
  await db.doc(`${company}/delegates/${DEL}`).set({
    ...t, ...tag, uid: DEL, firstName: "Fake", middleName: "Delegate", lastName: "TAS-414",
    fullName: DEL_NAME, displayName: DEL_NAME, email: "fake.delegate.tas414@example.com",
    emailNormalized: "fake.delegate.tas414@example.com", phoneNumber: "01000041401",
    phone: "01000041401", nationalId: "00000000041401", nationalityID: "00000000041401",
    delegatePublicId: "FAKE-TAS414", position: "Promoter", status: "active", isActive: true,
    boundDeviceId: "seed-fake-tas414-device-a", boundDeviceModel: "Fake Phone A",
    createdAt: t.createdAt ?? dayAt(-30, 10),
  });
  console.log(`delegate ${DEL}`);

  // TAS-634: the autolink copies under the company's other chains.
  const copies = await db.collectionGroup("delegates").where("uid", "==", DEL).get();
  for (const doc of copies.docs) {
    if (doc.ref.path === `${company}/delegates/${DEL}`) continue;
    await doc.ref.update({
      status: "active", isActive: true,
      boundDeviceId: "seed-fake-tas414-device-a", boundDeviceModel: "Fake Phone A",
    });
    console.log(`copy ${doc.ref.path} reset`);
  }

  // TAS-634: a pending or approved leave of another run sharing a day with
  // the leave journey 4 approves (day +3) stops the approval: _leaveOverlapGate
  // (approve only, the reject path skips it) counts pending and approved
  // (lib/features/hr/domain/leave_overlap.dart) and opens a dialog the
  // journey does not answer.
  const from = dayAt(3, 0).toMillis();
  // The gate compares calendar days (LeaveSpan._day): up to 23:59:59.999.
  const to = dayAt(4, 0).toMillis() - 1;
  const others = (await db.collection("leave_requests").where("delegateUid", "==", DEL).get())
    .docs.filter((d) => !LEAVES.includes(d.id) &&
      ["pending", "approved"].includes(d.get("status")) &&
      (d.get("startDate")?.toMillis?.() ?? 0) <= to &&
      (d.get("endDate")?.toMillis?.() ?? d.get("startDate")?.toMillis?.() ?? 0) >= from);
  if (others.length) {
    throw new Error(`pending/approved leave(s) of another run share the approve day on ${DEL}: ` +
      `${others.map((d) => d.id).join(", ")}. Move them to another delegate or ` +
      "another date (journey-only delegate, TAS-634).");
  }

  const who = {
    delegateUid: DEL, delegateName: DEL_NAME, delegatePhone: "01000041401",
    companyUID: CO, organizationUID: ORG, ...tag,
  };
  for (const [i, id] of LEAVES.entries()) {
    await db.doc(`leave_requests/${id}`).set({
      ...who, id, type: "annual", isHourly: false, hoursCount: 0,
      // 1 day to approve, 2 days to reject: the journey tells them apart by
      // length, not by date.
      startDate: dayAt(3 + i * 3, 0), endDate: dayAt(3 + i * 4, 0), daysCount: 1 + i,
      reason: `Maestro TAS-414 ${i === 0 ? "موافقة" : "رفض"}`, attachmentUrl: null,
      status: "pending", createdAt: dayAt(0, 8 + i),
    });
    console.log(`leave ${id} pending`);
  }
  for (const [i, id] of UNBINDS.entries()) {
    await db.doc(`device_unbind_requests/${id}`).set({
      ...who, id, reason: `Maestro TAS-414 ${i === 0 ? "موافقة" : "رفض"}`,
      boundDeviceId: "seed-fake-tas414-device-a", boundDeviceModel: "Fake Phone A",
      requestedDeviceId: `seed-fake-tas414-device-${i ? "c" : "b"}`,
      requestedDeviceModel: `Fake Phone ${i ? "C" : "B"}`,
      // TAS-738: the app lists requests by scopeKeys; set() over an existing
      // doc is an update, so onDeviceUnbindRequestCreated never fills them.
      scopeKeys: [`org:${ORG}`, `co:${CO}`],
      status: "pending", createdAt: dayAt(0, 8 + i), updatedAt: dayAt(0, 8 + i),
    });
    console.log(`unbind ${id} pending`);
  }
  for (const id of EXPECTED) {
    await db.doc(`notifications/${id}`).delete();
  }
  console.log(`removed ${EXPECTED.length} decision notifications of the last run`);

  // Journey 6 adds a 1 EGP ISSUED penalty on the journey delegate (TAS-424):
  // remove the ones the journey made, so each run proves a new one.
  const pens = await db.collection("penalties").where("targetDelegateId", "==", DEL).get();
  for (const doc of pens.docs) {
    if (doc.get("createdVia") === "createSupervisorPenalty") {
      await doc.ref.delete();
      console.log(`removed journey penalty ${doc.id}`);
    }
  }

  const tasks = await db.collection(`organizations/${ORG}/tasks`).get();
  for (const doc of tasks.docs) {
    if (String(doc.get("title") || "").includes(TITLE_TAG)) {
      await doc.ref.delete();
      console.log(`removed journey task ${doc.id}`);
    }
  }
  console.log(`run start ${Date.now()}`);
}

main().catch((e) => {
  console.error(`seed-supervisor-journey-data: ${e.message}`);
  process.exit(1);
});
