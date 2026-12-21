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
 * «Maestro TAS-410 …»).
 *
 * TAS-638: the data is always reset first. Then two read-only checks, each
 * printing `skip-journey <n> <reason>` lines that run-dev-user-journeys.sh
 * reads (it skips only those journeys and lists them as failed with the
 * reason; every other journey still runs):
 * - an open check-in on the delegate, by the app's own rule
 *   (Attendance.isActive: no checkOutTime, not isAutoCheckOut /
 *   missingCheckOut, under 11.5 h old) turns journey 2 into a check-out and
 *   hides «تسجيل الحضور» in journey 7: skip 2 and 7. Never closed here (real
 *   attendance data of another test): the ticket that made it checks out
 *   from the device, or it ages out after 11.5 h;
 * - a branch of the chain (nested + root, like ChainBranchesLoader) whose
 *   allowed radius (geofenceRadius + 50 m, 150 m without one, like
 *   allowedGeofenceRadius) covers the M31's fixed spot: journey 2 would see
 *   «داخل نطاق العمل» instead of the refusal: skip 2.
 *   Only ORG's branches are checked: the app also matches a branch of any
 *   other chain the delegate belongs to (locateBranchAcrossChains,
 *   memberships), so if dlg_dev_test_1 ever joins a second chain, add its
 *   branches here too (TAS-638 review).
 * The dry run (no --apply) runs the checks only and writes nothing.
 * TAS-561 (user decision 2026-11-29): the delegate's organizationName is
 * filled from organizations/org_dev_test.name when it is empty (only then),
 * so the home shows the chain chip journey 1 taps.
 *
 *   node scripts/seed-delegate-journey-data.js --project tashil-dev
 *   node scripts/seed-delegate-journey-data.js --project tashil-dev --apply
 */
"use strict";

const {initializeApp} = require("firebase-admin/app");
const {getFirestore, Timestamp} = require("firebase-admin/firestore");
const PROJECT = "tashil-dev";
const ORG = "org_dev_test";
const CO = "co_dev_test";
const DEL = "dlg_dev_test_1";
const DEL_NAME = "مندوب تجريبي";
const STAFF = "seed-fake-supervisor-tas410";
const STAFF_NAME = "Fake Supervisor TAS-410";
// TAS-638: where the M31 lies on its desk (the camera tickets' branches
// seed-fake-tas333-dev-near / -tas422-dev-near* were put on this spot
// and later moved away by scripts/tas638-camera-branches-move.js,
// DEV-FAKE-DATA.md). The seed cannot ask the device; a GPS fix a few dozen
// metres off is covered by DEVICE_SLACK_M.
const M31_LAT = 31.2;
const M31_LNG = 29.885;
const DEVICE_SLACK_M = 100;
// Attendance auto-close / forgotten window (kAttendanceAutoCloseAfter,
// FORGOTTEN_AFTER_MS): 11.5 h.
const AUTO_CLOSE_MS = (11 * 60 + 30) * 60 * 1000;

function argValue(name) {
  const i = process.argv.indexOf(name);
  return i >= 0 ? process.argv[i + 1] : undefined;
}

function toMillis(v) {
  if (v == null) return null;
  if (typeof v.toMillis === "function") return v.toMillis();
  if (v instanceof Date) return v.getTime();
  const t = new Date(v).getTime();
  return Number.isNaN(t) ? null : t;
}

/** Same rule as Attendance.isActive in the app (TAS-638). */
function isOpenCheckIn(d, nowMs) {
  if (!d || d.type !== "check_in") return false;
  if (d.checkOutTime != null) return false;
  if (d.missingCheckOut === true || d.isAutoCheckOut === true) return false;
  const at = toMillis(d.checkInTime) ?? toMillis(d.timestamp);
  if (at == null) return false;
  return nowMs - at < AUTO_CLOSE_MS;
}

function distanceMeters(lat1, lng1, lat2, lng2) {
  const R = 6371000;
  const rad = (x) => (x * Math.PI) / 180;
  const dLat = rad(lat2 - lat1);
  const dLng = rad(lng2 - lng1);
  const a = Math.sin(dLat / 2) ** 2 +
    Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(a));
}

/** BranchModel.fromMap: coordinates, name and radius in their known shapes. */
function branchInfo(id, d) {
  const loc = d.location;
  let lat = 0;
  let lng = 0;
  if (loc && typeof loc.latitude === "number") {
    lat = loc.latitude; lng = loc.longitude;
  } else if (loc && typeof loc === "object") {
    lat = Number(loc.latitude ?? loc.lat ?? 0); lng = Number(loc.longitude ?? loc.lng ?? 0);
  } else {
    lat = Number(d.latitude ?? d.lat ?? 0); lng = Number(d.longitude ?? d.lng ?? 0);
  }
  const name = d.branchName || d.name || d.title || d.branch_name || "";
  const radius = Number(d.geofenceRadius ?? d.radius ?? d.geofence_radius ?? 100);
  return { id, name, lat, lng, radius };
}

/** Branches whose allowed radius (allowedGeofenceRadius) covers the M31. */
function branchesNearM31(branches) {
  const out = [];
  for (const b of branches) {
    if (b.lat === 0 && b.lng === 0) continue;
    const allowed = b.radius > 0 ? b.radius + 50 : 150;
    const dist = distanceMeters(M31_LAT, M31_LNG, b.lat, b.lng);
    if (dist <= allowed + DEVICE_SLACK_M) out.push({ ...b, allowed, dist });
  }
  return out;
}

async function checkJourneyPreconditions(db, nowMs) {
  const skips = [];
  // The app looks at the latest 20 sessions (getHistoryPaginated, limit 20).
  const recent = await db.collection("attendance_logs")
    .where("delegateId", "==", DEL).orderBy("timestamp", "desc").limit(20).get();
  const open = recent.docs.find((doc) => isOpenCheckIn(doc.data(), nowMs));
  if (open) {
    const d = open.data();
    const at = toMillis(d.checkInTime) ?? toMillis(d.timestamp);
    const reason = `open check-in ${open.id} on ${d.branchId || d.branchName || "?"} since ` +
      `${new Date(at).toISOString()} (counts as open until ${new Date(at + AUTO_CLOSE_MS).toISOString()}); ` +
      "check out from the device first";
    console.log(`open check-in: ${reason}`);
    skips.push([2, reason], [7, reason]);
  } else {
    console.log(`no open check-in for ${DEL}`);
  }

  const byId = new Map();
  const nested = await db.collection(`organizations/${ORG}/branches`).get();
  for (const doc of nested.docs) byId.set(doc.id, branchInfo(doc.id, doc.data()));
  const root = await db.collection("branches").where("organizationUID", "==", ORG).get();
  for (const doc of root.docs) {
    const b = branchInfo(doc.id, doc.data());
    const had = byId.get(doc.id);
    if (!had || (had.lat === 0 && had.lng === 0)) byId.set(doc.id, b);
  }
  const near = branchesNearM31([...byId.values()]);
  for (const b of near) {
    console.log(`branch near the M31: ${b.id} «${b.name}» ${Math.round(b.dist)} m ` +
      `(allowed ${b.allowed} m)`);
  }
  if (near.length) {
    skips.push([2, `${near.length} branch(es) of ${ORG} cover the M31 (${near.map((b) => b.id).join(", ")}); ` +
      "journey 2 needs the delegate outside every branch"]);
  } else {
    console.log(`no branch of ${ORG} covers the M31 (${byId.size} checked)`);
  }
  for (const [n, reason] of skips) console.log(`skip-journey ${n} ${reason}`);
}

async function main() {
  if (argValue("--project") !== PROJECT) {
    throw new Error(`refusing: --project must be ${PROJECT}`);
  }
  const apply = process.argv.includes("--apply");
  initializeApp({ projectId: PROJECT });
  const db = getFirestore();
  if (!apply) {
    console.log(`dry run: would reset 2 tasks, 1 penalty and 1 notification for ${DEL}`);
    await checkJourneyPreconditions(db, Date.now());
    return;
  }
  const T = Timestamp;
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

  // TAS-638: after the reset, so an open check-in or a near branch (journeys
  // 2 and 7 only) never keeps the tasks, penalty and notification stale.
  await checkJourneyPreconditions(db, Date.now());
}

module.exports = { isOpenCheckIn, branchesNearM31, distanceMeters, branchInfo, M31_LAT, M31_LNG };

if (require.main === module) {
  main().catch((e) => {
    console.error(`seed-delegate-journey-data: ${e.message}`);
    process.exit(1);
  });
}
