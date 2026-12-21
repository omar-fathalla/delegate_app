#!/usr/bin/env node
// TAS-921: register the receipt codes older delegates already carry in the one
// registry `used_receipt_codes`, so a new request (web or app) cannot reuse them.
//
//   node scripts/receipt_codes_backfill.js --project tashil-dev            dry run (default): report only
//   node scripts/receipt_codes_backfill.js --project tashil-dev --apply    create the missing registry docs
//
// Safe by construction:
// - it only creates a registry doc that does not exist (`create()`), never
//   overwrites or deletes one;
// - a code found on two different people is NOT written: it is listed in the
//   report for a person to review;
// - production needs the user's yes for each run (CLAUDE.md), and the project is
//   always named.
"use strict";
const path = require("path");
const {initializeApp} = require(path.join(__dirname, "..", "functions", "node_modules", "firebase-admin", "lib", "app"));
const {FieldValue, getFirestore} = require(path.join(__dirname, "..", "functions", "node_modules", "firebase-admin", "lib", "firestore"));

const args = process.argv.slice(2);
const projectId = args[args.indexOf("--project") + 1];
const apply = args.includes("--apply");
if (!args.includes("--project") || !projectId || projectId.startsWith("--")) {
  console.error("usage: --project <id> [--apply]");
  process.exit(2);
}

const ARABIC = "٠١٢٣٤٥٦٧٨٩";
const EASTERN = "۰۱۲۳۴۵۶۷۸۹";
function normalize(raw) {
  if (raw === null || raw === undefined) return null;
  let out = "";
  for (const ch of String(raw).trim()) {
    const a = ARABIC.indexOf(ch);
    const e = EASTERN.indexOf(ch);
    out += a >= 0 ? String(a) : e >= 0 ? String(e) : ch;
  }
  return out && !out.includes("/") ? out : null;
}

function codesOf(d) {
  const raw = [d.receiptCode];
  if (Array.isArray(d.allReceiptCodes)) raw.push(...d.allReceiptCodes);
  for (const doc of Array.isArray(d.documents) ? d.documents : []) raw.push(doc && doc.receiptCode);
  for (const r of Array.isArray(d.lostIdReceipts) ? d.lostIdReceipts : []) raw.push(r && r.receiptCode);
  return [...new Set(raw.map(normalize).filter(Boolean))];
}

module.exports = { normalize, codesOf };

async function main() {
  initializeApp({ projectId });
  const db = getFirestore();
  const snap = await db.collectionGroup("delegates").get();

  // code -> Map(personKey -> one copy of the delegate)
  const byCode = new Map();
  for (const doc of snap.docs) {
    const d = doc.data();
    const segs = doc.ref.path.split("/");
    if (segs[0] !== "organizations" || segs.length !== 6) continue; // organizations/{o}/companies/{c}/delegates/{id}
    // One person can have a copy per chain: the same id or the same national ID.
    const person = String(d.nationalityID || d.uid || doc.id);
    for (const code of codesOf(d)) {
      if (!byCode.has(code)) byCode.set(code, new Map());
      const people = byCode.get(code);
      if (!people.has(person)) {
        people.set(person, {
          delegateUID: String(d.uid || doc.id),
          organizationUID: segs[1],
          companyUID: segs[3],
          status: String(d.status || ""),
          latestRequestId: d.latestRequestId ? String(d.latestRequestId) : "",
          path: doc.ref.path,
        });
      }
    }
  }

  const codes = [...byCode.keys()].sort();
  const existing = new Set();
  for (let i = 0; i < codes.length; i += 300) {
    const refs = codes.slice(i, i + 300).map((c) => db.collection("used_receipt_codes").doc(c));
    const docs = await db.getAll(...refs);
    docs.forEach((s) => s.exists && existing.add(s.id));
  }

  const conflicts = [];
  const toCreate = [];
  for (const code of codes) {
    const people = [...byCode.get(code).values()];
    if (people.length > 1) {
      conflicts.push({ code, people: people.map((p) => p.path) });
      continue;
    }
    if (existing.has(code)) continue;
    toCreate.push({ code, ...people[0] });
  }

  console.log(JSON.stringify({
    project: projectId,
    mode: apply ? "apply" : "dry-run",
    delegateCopies: snap.size,
    distinctCodes: codes.length,
    alreadyInRegistry: existing.size,
    toCreate: toCreate.length,
    conflicts: conflicts.length,
  }, null, 1));
  if (conflicts.length) {
    console.log("\nCodes on more than one person (not written, review by hand):");
    for (const c of conflicts) console.log(` ${c.code}: ${c.people.join(" | ")}`);
  }
  if (!apply) return;

  let created = 0;
  let skipped = 0;
  for (const t of toCreate) {
    const pending = t.status === "pending";
    try {
      await db.collection("used_receipt_codes").doc(t.code).create({
        receiptCode: t.code,
        requestId: pending ? t.latestRequestId : "",
        delegateUID: t.delegateUID,
        companyUID: t.companyUID,
        organizationUID: t.organizationUID,
        status: pending ? "reserved" : "approved",
        source: "backfill-tas921",
        createdAt: FieldValue.serverTimestamp(),
      });
      created += 1;
    } catch (e) {
      if (e && e.code === 6) skipped += 1; // ALREADY_EXISTS: someone took it meanwhile
      else throw e;
    }
  }
  console.log(JSON.stringify({ created, skippedAlreadyExists: skipped }));
}

if (require.main === module) {
  main().catch((e) => {
    console.error("ERR", e.message);
    process.exit(1);
  });
}
