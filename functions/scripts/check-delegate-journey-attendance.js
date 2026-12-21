#!/usr/bin/env node
/**
 * TAS-410: after maestro/flows/dev-delegate-geo-checkin.yaml, proves the
 * server wrote the session: the delegate's latest check-in (last 2 hours)
 * has source "server", verifiedInsideBranch, and a check-out written by
 * delegateCheckOut (<id>_out). tashil-dev only, read only.
 *
 *   node scripts/check-delegate-journey-attendance.js --project tashil-dev [--delegate seed-fake-del-beta-1]
 */
"use strict";

const {initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
function argValue(name) {
  const i = process.argv.indexOf(name);
  return i >= 0 ? process.argv[i + 1] : undefined;
}

async function main() {
  if (argValue("--project") !== "tashil-dev") throw new Error("refusing: --project must be tashil-dev");
  const id = argValue("--delegate") || "seed-fake-del-beta-1";
  initializeApp({ projectId: "tashil-dev" });
  const db = getFirestore();
  const since = Date.now() - 2 * 3600e3;
  const snap = await db.collection("attendance_logs").where("delegateId", "==", id).get();
  const ins = snap.docs
    .filter((d) => d.data().type === "check_in" && d.data().timestamp?.toMillis() >= since)
    .sort((a, b) => b.data().timestamp.toMillis() - a.data().timestamp.toMillis());
  if (!ins.length) throw new Error(`no check-in for ${id} in the last 2 hours`);
  const ci = ins[0];
  const d = ci.data();
  const problems = [];
  if (d.source !== "server") problems.push(`check-in source=${d.source} (expected server)`);
  if (d.verifiedInsideBranch !== true) problems.push("check-in not verified inside the branch");
  if (!d.checkOutTime) problems.push("no check-out on the session");
  const out = await db.doc(`attendance_logs/${ci.id}_out`).get();
  if (!out.exists || out.data().source !== "server") problems.push(`no server check-out ${ci.id}_out`);
  if (problems.length) throw new Error(`${ci.id}: ${problems.join("; ")}`);
  console.log(`ok: ${ci.id} in+out by the server, ${d.verifiedDistanceMeters} m from ${d.branchName || d.branchId}`);
}

main().catch((e) => {
  console.error(`check-delegate-journey-attendance: ${e.message}`);
  process.exit(1);
});
