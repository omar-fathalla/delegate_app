/**
 * TAS-1039: delegate copies whose mobile number the web rule of TAS-817 refuses
 * (Egyptian 01[0125] + 8 digits, or Emirati 05 + 8 digits). After the TAS-817
 * hosting goes live, the company admin cannot save that delegate's profile
 * until the number is fixed.
 *
 * Dry run (default): reads every `organizations/{o}/companies/{c}/delegates/{id}`
 * copy and prints how many numbers are refused. Never writes. On production it
 * prints counts only (no paths, no values); on tashil-dev it also prints paths.
 * A number is never printed: only its shape (digits replaced by 9).
 *
 * Apply (explicit): sets ONE delegate's number, given by the person who
 * confirmed it with the company. It never guesses a number.
 *   --apply --path organizations/{o}/companies/{c}/delegates/{id} --phone 01xxxxxxxxx
 * It writes `phoneNumber` (and `phone` when the copy has it) on every copy of
 * that delegate (same doc id or same `uid`) that still holds the same refused
 * number, `users/{uid}.phoneNumber` when it holds that number too, and one
 * audit doc with masked numbers. A rollback file (old values) is required.
 * Auth claims are not touched: the next sign-in mints them from the docs.
 *
 *   node scripts/tas1039-fix-delegate-phone.js --project tashil-dev
 *   node scripts/tas1039-fix-delegate-phone.js --project tashil-dev --apply \
 *     --path <doc path> --phone <new number> --rollback /tmp/tas1039-rollback.json
 *   # production: only with the user's written go, read first:
 *   node scripts/tas1039-fix-delegate-phone.js --project practice-firebase-72df1 \
 *     --allow-prod-project=practice-firebase-72df1
 */
const {getApp, initializeApp} = require("firebase-admin/app");
const {FieldValue, getFirestore} = require("firebase-admin/firestore");
const {parseArgs: parseCommon, assertTarget, PROD_PROJECTS, writeJsonFileNew} = require("./p0-common");

const AUDIT = "delegate_profile_audit_logs";
const SEP = /[\s\-\u2010-\u2015\u2212\u200b-\u200f\u202a-\u202e\u2066-\u2069\ufeff]/g;
const DELEGATE_PATH = /^organizations\/[^/]+\/companies\/[^/]+\/delegates\/[^/]+$/;

/** @param {string} v @return {string} Arabic/Persian digits to ASCII. */
function asciiDigits(v) {
  return v.replace(/[\u0660-\u0669\u06f0-\u06f9]/g, (d) => {
    const c = d.charCodeAt(0);
    return String(c >= 0x06f0 ? c - 0x06f0 : c - 0x0660);
  });
}

/** @param {unknown} v @return {string} */
function normalizeMobile(v) {
  return v == null || v === "" ? "" : asciiDigits(String(v)).replace(SEP, "");
}

/** Same rule as the TAS-817 web check. @param {unknown} v @return {boolean} */
function isValidMobile(v) {
  const m = normalizeMobile(v);
  return /^01[0125]\d{8}$/.test(m) || /^05\d{8}$/.test(m);
}

/** @param {unknown} v @return {string} digits replaced by 9, for logs. */
function mobileShape(v) {
  return String(v).replace(/[0-9\u0660-\u0669\u06f0-\u06f9]/g, "9").replace(/[^\x20-\x7E]/g, "?").slice(0, 24);
}

/** @param {unknown} v @return {string} */
function maskMobile(v) {
  const p = normalizeMobile(v);
  return p.length >= 7 ? `${p.slice(0, 4)}****${p.slice(-3)}` : "***";
}

/**
 * @param {Record<string, unknown>} data
 * @return {"empty"|"valid"|"refused"}
 */
function classifyMobile(data) {
  const raw = data && data.phoneNumber;
  if (raw == null || String(raw).trim() === "") return "empty";
  return isValidMobile(raw) ? "valid" : "refused";
}

/** @param {string} path @return {boolean} */
function isDelegateCopyPath(path) {
  return DELEGATE_PATH.test(path);
}

/**
 * @param {string[]} argv
 * @return {{project: string, apply: boolean, path: string, phone: string, rollback: string, isProd: boolean}}
 */
function parseArgs(argv) {
  const common = parseCommon(argv);
  const project = assertTarget(common);
  const out = {project, apply: common.apply, path: "", phone: "", rollback: "", isProd: PROD_PROJECTS.has(project)};
  const rest = common.rest;
  const val = (i) => {
    if (i >= rest.length || rest[i].startsWith("--")) throw new Error(`Missing value for ${rest[i - 1]}`);
    return rest[i];
  };
  for (let i = 0; i < rest.length; i++) {
    const a = rest[i];
    if (a === "--path") out.path = val(++i).trim();
    else if (a === "--phone") out.phone = normalizeMobile(val(++i));
    else if (a === "--rollback") out.rollback = val(++i).trim();
    else throw new Error(`Unknown option ${a}`);
  }
  if (!out.apply && (out.path || out.phone || out.rollback)) {
    throw new Error("--path/--phone/--rollback are only for --apply.");
  }
  if (out.apply) {
    if (!isDelegateCopyPath(out.path)) throw new Error("--apply needs --path organizations/{o}/companies/{c}/delegates/{id}.");
    if (!isValidMobile(out.phone)) throw new Error("--phone must be 01[0125]+8 digits or 05+8 digits.");
    if (!out.rollback) throw new Error("--apply needs --rollback <new file>.");
  }
  return out;
}

/**
 * Read-only scan.
 * @param {FirebaseFirestore.Firestore} db
 * @param {{pageSize?: number}} [opts]
 * @return {Promise<{total: number, empty: number, valid: number, refused: Array<{path: string, shape: string}>}>}
 */
async function scanRefused(db, opts = {}) {
  const pageSize = opts.pageSize || 1000;
  const out = {total: 0, empty: 0, valid: 0, refused: []};
  let last = null;
  for (;;) {
    let q = db.collectionGroup("delegates").orderBy("__name__").limit(pageSize);
    if (last) q = q.startAfter(last);
    const snap = await q.get();
    for (const d of snap.docs) {
      if (!isDelegateCopyPath(d.ref.path)) continue;
      out.total++;
      const data = d.data() || {};
      const kind = classifyMobile(data);
      if (kind === "refused") out.refused.push({path: d.ref.path, shape: mobileShape(data.phoneNumber)});
      else out[kind]++;
    }
    if (snap.size < pageSize) break;
    last = snap.docs[snap.docs.length - 1];
  }
  return out;
}

/**
 * Copies of the target delegate that still hold the same refused number.
 * @param {Array<{path: string, id: string, data: Record<string, unknown>}>} copies
 * @param {{id: string, uid: string, oldPhone: string}} target
 * @return {string[]} paths
 */
function copiesToFix(copies, target) {
  const old = normalizeMobile(target.oldPhone);
  return copies
      .filter((c) => isDelegateCopyPath(c.path))
      .filter((c) => c.id === target.id || (target.uid && String(c.data.uid || "").trim() === target.uid))
      .filter((c) => normalizeMobile(c.data.phoneNumber) === old)
      .map((c) => c.path);
}

/** @param {Record<string, unknown>} data @param {string} phone */
function phonePatch(data, phone) {
  const patch = {phoneNumber: phone};
  if (typeof data.phone === "string" && data.phone.trim()) patch.phone = phone;
  return patch;
}

/**
 * @param {FirebaseFirestore.Firestore} db
 * @param {typeof import("firebase-admin/firestore").FieldValue} FieldValue
 * @param {{path: string, phone: string, rollback: string}} args
 */
async function applyFix(db, FieldValue, args) {
  const targetSnap = await db.doc(args.path).get();
  if (!targetSnap.exists) throw new Error("Target doc does not exist.");
  const t = targetSnap.data() || {};
  if (classifyMobile(t) !== "refused") {
    throw new Error(`Target number is ${classifyMobile(t)}, not refused: nothing to fix.`);
  }
  const target = {id: targetSnap.id, uid: String(t.uid || "").trim() || targetSnap.id, oldPhone: String(t.phoneNumber)};
  const found = new Map();
  const byId = await db.collectionGroup("delegates").where("uid", "==", target.uid).get();
  for (const d of byId.docs) found.set(d.ref.path, d);
  const all = await db.collectionGroup("delegates").get();
  for (const d of all.docs) if (d.id === target.id) found.set(d.ref.path, d);
  const copies = [...found.values()].map((d) => ({path: d.ref.path, id: d.id, data: d.data() || {}}));
  const paths = copiesToFix(copies, target);
  if (!paths.includes(args.path)) paths.unshift(args.path);
  const userRef = db.collection("users").doc(target.uid);
  const userSnap = await userRef.get();
  const fixUser = userSnap.exists &&
    normalizeMobile((userSnap.data() || {}).phoneNumber) === normalizeMobile(target.oldPhone);

  const rollback = {
    ticket: "TAS-1039",
    at: new Date().toISOString(),
    copies: copies.filter((c) => paths.includes(c.path))
        .map((c) => ({path: c.path, phoneNumber: c.data.phoneNumber ?? null, phone: c.data.phone ?? null})),
    user: fixUser ? {path: userRef.path, phoneNumber: userSnap.data().phoneNumber ?? null} : null,
  };
  writeJsonFileNew(args.rollback, rollback, "rollback");

  const batch = db.batch();
  for (const c of copies.filter((x) => paths.includes(x.path))) {
    batch.update(db.doc(c.path), {...phonePatch(c.data, args.phone), updatedAt: FieldValue.serverTimestamp()});
  }
  if (fixUser) batch.set(userRef, {phoneNumber: args.phone, updatedAt: FieldValue.serverTimestamp()}, {merge: true});
  batch.set(db.collection(AUDIT).doc(), {
    type: "delegate_phone_fix_tas1039_script",
    delegateUid: target.uid,
    paths,
    oldPhoneMasked: maskMobile(target.oldPhone),
    newPhoneMasked: maskMobile(args.phone),
    at: FieldValue.serverTimestamp(),
  });
  await batch.commit();
  return {paths, userUpdated: fixUser};
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  initializeApp({projectId: args.project});
  if (getApp().options.projectId !== args.project) throw new Error("wrong project");
  const db = getFirestore();
  if (!args.apply) {
    const r = await scanRefused(db);
    console.log(`[dry-run] project=${args.project} delegate copies=${r.total} valid=${r.valid} empty=${r.empty} refused=${r.refused.length}`);
    const shapes = {};
    for (const x of r.refused) shapes[x.shape] = (shapes[x.shape] || 0) + 1;
    console.log(`refused shapes: ${Object.entries(shapes).map(([s, n]) => `${s} x${n}`).join(", ") || "-"}`);
    if (!args.isProd) for (const x of r.refused) console.log(`  ${x.path}`);
    return;
  }
  const res = await applyFix(db, FieldValue, args);
  console.log(`[apply] project=${args.project} copies updated=${res.paths.length} users updated=${res.userUpdated ? 1 : 0} rollback=${args.rollback}`);
}

if (require.main === module) {
  main().catch((e) => {
    console.error(e.message);
    process.exit(1);
  });
}

module.exports = {
  normalizeMobile, isValidMobile, mobileShape, maskMobile, classifyMobile, isDelegateCopyPath,
  parseArgs, scanRefused, copiesToFix, phonePatch, applyFix,
};
