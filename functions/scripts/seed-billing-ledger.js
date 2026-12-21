/**
 * TAS-519: seed billing_ledger before config/billing.serverCountsDelegates
 * is turned on, so a web delegate the web already counted (and charged) this
 * period is not counted again by countBilledDelegateActivation on its next
 * return. Groups and exclusions: seedGroupFor (lib/billing_counter_logic).
 *
 * Dry-run by default (reads only, prints counts per group and per skip
 * reason). --apply needs --rollback <file>: the file lists every ledger the
 * run will create and is written before the first write. An existing
 * ledger is never overwritten. --revert --rollback <file> deletes the
 * ledgers that file lists, only while they still carry the seed's
 * lastEventId (a later real count is kept).
 *
 *   node scripts/seed-billing-ledger.js --project tashil-dev
 *   node scripts/seed-billing-ledger.js --project tashil-dev --apply --rollback ./seed-rollback.json
 *   node scripts/seed-billing-ledger.js --project tashil-dev --revert --rollback ./seed-rollback.json
 *
 * Production (practice-firebase-72df1) only with the user's written go for
 * that step, through --allow-prod-project=practice-firebase-72df1.
 * Requires `npm run build` in functions/ first. The report holds paths and
 * uids only (no names, phones or national IDs).
 */
"use strict";

const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const fs = require("fs");
const path = require("path");
const {parseArgs: parseCommonArgs, assertTarget, PROD_PROJECTS} = require("./p0-common");

function parseArgs(argv) {
  const common = parseCommonArgs(argv);
  const out = {
    project: common.project,
    apply: common.apply,
    allowProd: common.allowProd,
    revert: false,
    rollback: "",
    report: "",
    pageSize: 200,
  };
  const rest = common.rest;
  for (let i = 0; i < rest.length; i++) {
    const a = rest[i];
    if (a === "--revert") out.revert = true;
    else if (a === "--rollback") out.rollback = rest[++i] || "";
    else if (a.startsWith("--rollback=")) out.rollback = a.slice(11);
    else if (a === "--report") out.report = rest[++i] || "";
    else if (a.startsWith("--report=")) out.report = a.slice(9);
    else if (a === "--page-size") out.pageSize = Number(rest[++i]);
    else if (a === "--help" || a === "-h") {
      console.log("See file header for usage.");
      process.exit(0);
    } else {
      throw new Error(`Unknown argument: ${a}`);
    }
  }
  if (out.apply && !out.rollback) throw new Error("--apply needs --rollback <file>");
  if (out.revert && !out.rollback) throw new Error("--revert needs --rollback <file>");
  if (out.apply && out.revert) throw new Error("--apply and --revert are exclusive");
  if (!Number.isFinite(out.pageSize) || out.pageSize < 1) out.pageSize = 200;
  return out;
}

function loadLib() {
  const compiled = path.join(__dirname, "../lib/billing_ledger_seed.js");
  if (!fs.existsSync(compiled)) {
    throw new Error("Missing functions/lib/billing_ledger_seed.js — run npm run build in functions/ first.");
  }
  return {
    seed: require("../lib/billing_ledger_seed"),
    logic: require("../lib/billing_counter_logic"),
  };
}

/** Plans every delegate doc. One ledger per company and person (the first doc wins, active first). */
async function planAll(db, lib, args, now) {
  const counts = {scanned: 0, seed: {}, skip: {}};
  const plans = new Map();
  const ctx = {resetMsByOrg: new Map()};
  let last = null;
  for (;;) {
    let q = db.collectionGroup("delegates").orderBy("__name__").limit(args.pageSize);
    if (last) q = q.startAfter(last);
    const page = await q.get();
    if (page.empty) break;
    for (const doc of page.docs) {
      counts.scanned++;
      const data = doc.data() || {};
      const plan = await lib.seed.planLedgerSeed(db, doc.ref.path, data, now, ctx);
      if (plan.action !== "seed") {
        counts.skip[plan.reason] = (counts.skip[plan.reason] || 0) + 1;
        continue;
      }
      const prev = plans.get(plan.ledgerPath);
      if (prev && !(prev.group !== "active" && plan.group === "active")) {
        counts.skip.same_person_company = (counts.skip.same_person_company || 0) + 1;
        continue;
      }
      if (prev) counts.seed[prev.group]--;
      plans.set(plan.ledgerPath, plan);
      counts.seed[plan.group] = (counts.seed[plan.group] || 0) + 1;
    }
    last = page.docs[page.docs.length - 1];
    if (page.size < args.pageSize) break;
  }
  return {counts, plans: [...plans.values()]};
}

async function runSeed(db, lib, args) {
  const now = new Date();
  const {counts, plans} = await planAll(db, lib, args, now);
  const report = {mode: args.apply ? "apply" : "dry-run", project: args.project, at: now.toISOString(), counts,
    ledgers: plans.map((p) => ({ledgerPath: p.ledgerPath, group: p.group, sourcePath: p.ledger.sourcePath,
      targetPath: p.ledger.targetPath}))};
  if (!args.apply) return report;
  fs.writeFileSync(args.rollback, JSON.stringify({project: args.project, at: report.at,
    eventId: lib.logic.SEED_EVENT_ID, ledgers: plans.map((p) => p.ledgerPath)}, null, 2));
  let written = 0;
  let existed = 0;
  for (const p of plans) {
    try {
      await db.doc(p.ledgerPath).create(p.ledger); // never over a real count written meanwhile
      written++;
    } catch (e) {
      if (e && (e.code === 6 || /already exists/i.test(String(e.message)))) existed++;
      else throw e;
    }
  }
  report.written = written;
  report.existedMeanwhile = existed;
  return report;
}

async function runRevert(db, lib, args) {
  const file = JSON.parse(fs.readFileSync(args.rollback, "utf8"));
  if (file.project !== args.project) throw new Error(`Rollback file is for ${file.project}, not ${args.project}`);
  let deleted = 0;
  let kept = 0;
  for (const p of file.ledgers || []) {
    const ref = db.doc(p);
    const done = await db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      if (!snap.exists || snap.get("lastEventId") !== lib.logic.SEED_EVENT_ID) return false;
      tx.delete(ref);
      return true;
    });
    if (done) deleted++;
    else kept++;
  }
  return {mode: "revert", project: args.project, deleted, keptOrGone: kept};
}

async function main(argv = process.argv.slice(2), opts = {}) {
  const args = parseArgs(argv);
  const project = assertTarget(args);
  if (project !== "tashil-dev" && !/^demo-/.test(project) &&
      !(PROD_PROJECTS.has(project) && args.allowProd === project)) {
    throw new Error(`Refusing project "${project}"`);
  }
  args.project = project;
  if (!getApps().length) {
    initializeApp({
      projectId: project,
      serviceAccountId: project === "tashil-dev" ?
        "firebase-adminsdk-fbsvc@tashil-dev.iam.gserviceaccount.com" : undefined,
    });
  }
  const db = opts.db || getFirestore();
  const lib = loadLib();
  const report = args.revert ? await runRevert(db, lib, args) : await runSeed(db, lib, args);
  if (opts.quiet) return report;
  if (args.report) {
    fs.writeFileSync(args.report, JSON.stringify(report, null, 2));
    console.log(`wrote report ${args.report}`);
  }
  const {ledgers, ...summary} = report;
  console.log(JSON.stringify(summary, null, 2));
  if (ledgers) console.log(`ledgers planned: ${ledgers.length}`);
  return report;
}

module.exports = {parseArgs, main};

if (require.main === module) {
  main().catch((e) => {
    console.error(e && e.message ? e.message : e);
    process.exit(1);
  });
}
