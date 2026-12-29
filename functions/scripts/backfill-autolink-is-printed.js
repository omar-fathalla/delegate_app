/**
 * TAS-1154: set isPrinted: false on auto-linked chain copies that have no
 * isPrinted field, so the card print list (isPrinted == false) finds them.
 * Copies that already have the field, and all other delegates, are untouched.
 *
 * Dry run by default; prints counts only.
 *
 *   node scripts/backfill-autolink-is-printed.js --project tashil-dev
 *   node scripts/backfill-autolink-is-printed.js --project tashil-dev --apply --rollback ./rb.json
 *   node scripts/backfill-autolink-is-printed.js --project <prod> --read-only-prod
 *   node scripts/backfill-autolink-is-printed.js --project <prod> --apply \
 *     --allow-prod-project=<prod> --rollback ./rb.json
 *
 * --org <chain id> limits the run to one chain (only Fathalla prints cards).
 *
 * --originals (TAS-1158) fixes the active delegates that are NOT auto-linked
 * instead. It needs --org, and skips (and counts) a doc whose organizationUID
 * is another chain: the print list goes by that field, not by the path.
 *
 * The rollback file lists the paths before anything is written.
 */
"use strict";

const fs = require("fs");
const {PROD_PROJECTS, normalizeProject} = require("./p0-common");

function parseArgs(argv) {
  const out = {project: "", apply: false, readOnlyProd: false, allowProd: "", rollback: "", org: "", originals: false};
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--apply") out.apply = true;
    else if (a === "--read-only-prod") out.readOnlyProd = true;
    else if (a === "--project") out.project = normalizeProject(argv[++i]);
    else if (a.startsWith("--allow-prod-project=")) out.allowProd = normalizeProject(a.slice(21));
    else if (a === "--rollback") out.rollback = argv[++i] || "";
    else if (a === "--originals") out.originals = true;
    else if (a === "--org") {
      out.org = argv[++i] || "";
      if (!/^[A-Za-z0-9][A-Za-z0-9_-]*$/.test(out.org)) throw new Error("--org needs a chain id.");
    } else throw new Error(`Unknown argument: ${a}`);
  }
  return out;
}

function assertSafe(args) {
  const p = args.project;
  if (!p) throw new Error("--project is required (no default project).");
  if (args.originals && !args.org) throw new Error("--originals needs --org <chain id>.");
  if (args.apply && !args.rollback) throw new Error("--apply needs --rollback <file>.");
  if (PROD_PROJECTS.has(p)) {
    if (args.apply && args.allowProd !== p) throw new Error("Prod writes need --allow-prod-project=<the same prod id>.");
    if (!args.apply && !args.readOnlyProd) throw new Error("Prod dry run needs --read-only-prod.");
  } else if (p !== "tashil-dev" && !/^demo-[a-z0-9-]{1,40}$/.test(p)) {
    throw new Error(`Refusing project "${p}".`);
  }
  return p;
}

const needsFlag = (d) => d.autoLinked === true && d.isPrinted === undefined;
const needsFlagOriginal = (d) => d.autoLinked !== true && d.status === "active" && d.isPrinted === undefined;
const inOrg = (path, org) => !org || path.startsWith(`organizations/${org}/`);

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const project = assertSafe(args);
  const {initializeApp} = require("firebase-admin/app");
  const {getFirestore} = require("firebase-admin/firestore");
  initializeApp({projectId: project});
  const db = getFirestore();
  const snap = await db.collectionGroup("delegates").select("autoLinked", "isPrinted", "status", "organizationUID").get();
  const needs = args.originals ? needsFlagOriginal : needsFlag;
  const found = snap.docs.filter((d) => needs(d.data()) && inOrg(d.ref.path, args.org));
  const todo = args.originals ? found.filter((d) => d.data().organizationUID === args.org) : found;
  const counts = {delegates: snap.size, toFix: todo.length, otherChainField: found.length - todo.length, active: todo.filter((d) => d.data().status === "active").length,
    written: 0, changedMeanwhile: 0};
  if (args.apply) {
    fs.writeFileSync(args.rollback, JSON.stringify({project, unset: "isPrinted", paths: todo.map((d) => d.ref.path)}, null, 1), {flag: "wx"});
    for (let i = 0; i < todo.length; i += 50) {
      const done = await Promise.allSettled(todo.slice(i, i + 50).map((d) =>
        d.ref.update({isPrinted: false}, {lastUpdateTime: d.updateTime})));
      for (const r of done) {
        if (r.status === "fulfilled") counts.written++;
        else if (r.reason.code === 9 || r.reason.code === 5) counts.changedMeanwhile++;
        else throw r.reason;
      }
    }
  }
  console.log(JSON.stringify({project, mode: args.apply ? "apply" : "dry-run", org: args.org || "all", kind: args.originals ? "originals" : "auto-linked", counts}, null, 2));
}

module.exports = {parseArgs, assertSafe, needsFlag, needsFlagOriginal, inOrg};
if (require.main === module) {
  main().catch((e) => {
    console.error(String(e.message || e));
    process.exit(1);
  });
}
