/**
 * TAS-541: get delegates ready for the dlg_<sha256(id)> Auth uid, one by one.
 *
 * A build that sends uidScheme "dlg" signs the delegate in as
 * delegateAuthUid(id, "dlg"). delegateLoginV2 already inherits the legacy
 * device binding and moves the phone on that first login. This script does
 * the same ahead of time, so the first dlg_ login, a hold (applyHoldChange
 * revokes both uids) and a phone change (sibling claims) all find the new
 * account:
 *   1. deviceBindings/{dlg_} <- copy of deviceBindings/{legacy uid}, only when
 *      the dlg_ doc does not exist (never overwritten). The legacy doc stays,
 *      so builds without uidScheme keep signing in on the same device.
 *   2. Auth user dlg_ created when missing, with the legacy user's custom
 *      claims (set again when an existing dlg_ user has no delegate role,
 *      e.g. a run that stopped between createUser and setCustomUserClaims). No phone number: the login moves it (ensure_auth_user).
 *   3. --disable-legacy (off by default) disables the legacy Auth user. That
 *      breaks every build without uidScheme (v1.14.2 compares
 *      authUser.uid == del.uid), so it is refused unless
 *      --min-version-enforced is passed too, after TAS-66 min_app_version
 *      blocks those builds. Not for tashil-dev tests of old builds.
 *
 * Dry run is the default. --apply needs --ids (comma list of delegate doc
 * ids) and writes a backup file first (new path each run, never
 * overwritten). --revert --backup=<file> [--apply] undoes a run: deletes the
 * dlg_ bindings and dlg_ users this script created (a dlg_ user that has
 * signed in since is kept and listed) and re-enables legacy users it
 * disabled.
 *
 * Console and backup: ids, uids, device ids and claim keys only; never
 * names, phones or national IDs (claims are kept in the backup because the
 * revert and the new user need them; phone claims are dropped).
 *
 *   node scripts/migrate-delegate-dlg-uid.js --project tashil-dev --ids=a,b
 *   node scripts/migrate-delegate-dlg-uid.js --project tashil-dev --ids=a,b --apply --backup=<file>
 *   node scripts/migrate-delegate-dlg-uid.js --project tashil-dev --revert --backup=<file> [--apply]
 * Production also needs --allow-prod-project=practice-firebase-72df1 and the
 * user's written approval, after the store release that sends uidScheme.
 * Requires `npm run build` in functions/ first.
 */
"use strict";

const {getApps, initializeApp} = require("firebase-admin/app");
const {getAuth} = require("firebase-admin/auth");
const {getFirestore} = require("firebase-admin/firestore");
const fs = require("fs");
const path = require("path");
const common = require("./p0-common");

const BINDINGS = "deviceBindings";
const MARK = "tas541-migrate";
const PHONE_CLAIMS = new Set(["phones", "phone", "phoneNumber"]);

function loadLogic() {
  const lib = path.join(__dirname, "../lib");
  if (!fs.existsSync(path.join(lib, "delegate_login_logic.js"))) {
    throw new Error("Missing functions/lib — run npm run build in functions/ first.");
  }
  return require("../lib/delegate_login_logic");
}

function parseArgs(argv) {
  const c = common.parseArgs(argv);
  const out = {
    project: c.project, apply: c.apply, allowProd: c.allowProd,
    ids: [], backup: "", revert: false, disableLegacy: false, minVersionEnforced: false,
  };
  for (const a of c.rest) {
    if (a === "--revert") out.revert = true;
    else if (a === "--disable-legacy") out.disableLegacy = true;
    else if (a === "--min-version-enforced") out.minVersionEnforced = true;
    else if (a.startsWith("--ids=")) out.ids = [...new Set(a.slice(6).split(",").map((s) => s.trim()).filter(Boolean))];
    else if (a.startsWith("--backup=")) out.backup = a.slice(9);
    else throw new Error(`Unknown argument: ${a}`);
  }
  if (out.disableLegacy && !out.minVersionEnforced) {
    throw new Error("--disable-legacy breaks builds without uidScheme; " +
      "pass --min-version-enforced only after min_app_version blocks them.");
  }
  if (!out.revert && out.ids.length === 0) throw new Error("--ids=<doc id>[,<doc id>] is required.");
  if ((out.apply || out.revert) && !out.backup) throw new Error("--backup=<file> is required with --apply / --revert.");
  return out;
}

/** Custom claims without phone values (backup and new user stay phone-free). */
function safeClaims(claims) {
  const out = {};
  for (const [k, v] of Object.entries(claims || {})) if (!PHONE_CLAIMS.has(k)) out[k] = v;
  return out;
}

async function getUser(auth, uid) {
  try {
    return await auth.getUser(uid);
  } catch (e) {
    if (e && e.code === "auth/user-not-found") return null;
    throw e;
  }
}

/**
 * Pure: what the migration does for one delegate, from what was read.
 * @return {{actions: string[], skip: string}}
 */
function planDelegate(s, opts) {
  if (!s.docExists) return {actions: [], skip: "delegate_not_found"};
  const actions = [];
  if (s.legacyBinding && !s.dlgBindingExists) actions.push("copy_binding");
  if (!s.dlgUser) {
    if (!s.legacyUser) return {actions, skip: actions.length ? "" : "no_legacy_user"};
    actions.push("create_dlg_user");
  } else if (s.dlgUser.role !== "delegate" && s.legacyUser) {
    // A run that created the user but failed on the claims: finish it.
    actions.push("set_claims");
  }
  if (opts.disableLegacy && s.legacyUser && !s.legacyUser.disabled) actions.push("disable_legacy");
  return {actions, skip: ""};
}

async function readState(db, auth, L, id) {
  const legacyUid = L.stableDelegateAuthUid(id);
  const dlgUid = L.delegateAuthUid(id, "dlg");
  const copies = await db.collectionGroup("delegates").where("uid", "==", id).limit(1).get();
  const [legacyB, dlgB] = await Promise.all([
    db.collection(BINDINGS).doc(legacyUid).get(),
    db.collection(BINDINGS).doc(dlgUid).get(),
  ]);
  const [legacyUser, dlgUser] = await Promise.all([getUser(auth, legacyUid), getUser(auth, dlgUid)]);
  return {
    id, legacyUid, dlgUid,
    docExists: !copies.empty,
    legacyBinding: legacyB.exists ? legacyB.data() : null,
    dlgBindingExists: dlgB.exists,
    legacyUser: legacyUser ? {disabled: !!legacyUser.disabled, claims: legacyUser.customClaims || {}} : null,
    dlgUser: dlgUser ? {disabled: !!dlgUser.disabled, role: String((dlgUser.customClaims || {}).role || "")} : null,
  };
}

async function migrate(args, db, auth, L) {
  const {FieldValue} = require("firebase-admin/firestore");
  const entries = [];
  const counts = {copy_binding: 0, create_dlg_user: 0, set_claims: 0, disable_legacy: 0, skipped: 0, nothing: 0};
  for (const id of args.ids) {
    const s = await readState(db, auth, L, id);
    const plan = planDelegate(s, args);
    if (plan.skip) counts.skipped++;
    else if (plan.actions.length === 0) counts.nothing++;
    for (const a of plan.actions) counts[a]++;
    console.log(JSON.stringify({id, dlgUid: s.dlgUid, actions: plan.actions, skip: plan.skip || undefined,
      bound: !!s.legacyBinding}));
    entries.push({
      id, legacyUid: s.legacyUid, dlgUid: s.dlgUid, actions: plan.actions, skip: plan.skip,
      legacyBinding: s.legacyBinding ? {deviceId: String(s.legacyBinding.deviceId || "")} : null,
      legacyDisabledBefore: s.legacyUser ? s.legacyUser.disabled : null,
      legacyClaims: s.legacyUser ? safeClaims(s.legacyUser.claims) : null,
      done: [],
    });
  }
  console.log(JSON.stringify({mode: args.apply ? "apply" : "dry-run", project: args.project, ...counts}));
  if (!args.apply) return;

  const backup = {kind: MARK, project: args.project, at: new Date().toISOString(), entries};
  common.writeJsonFileNew(args.backup, backup, "backup");
  for (const e of entries) {
    for (const a of e.actions) {
      if (a === "copy_binding") {
        const ref = db.collection(BINDINGS).doc(e.dlgUid);
        const copied = await db.runTransaction(async (tx) => {
          const [dst, src] = await Promise.all([tx.get(ref), tx.get(db.collection(BINDINGS).doc(e.legacyUid))]);
          if (dst.exists || !src.exists) return false;
          tx.set(ref, {...src.data(), inheritedFromUid: e.legacyUid, migratedBy: MARK,
            migratedAt: FieldValue.serverTimestamp()});
          return true;
        });
        if (copied) e.done.push(a);
      } else if (a === "create_dlg_user") {
        try {
          await auth.createUser({uid: e.dlgUid});
          await auth.setCustomUserClaims(e.dlgUid, e.legacyClaims || {});
          e.done.push(a);
        } catch (err) {
          if (!(err && err.code === "auth/uid-already-exists")) throw err;
        }
      } else if (a === "set_claims") {
        await auth.setCustomUserClaims(e.dlgUid, e.legacyClaims || {});
        e.done.push(a);
      } else if (a === "disable_legacy") {
        await auth.updateUser(e.legacyUid, {disabled: true});
        e.done.push(a);
      }
    }
    common.writeJsonFilePartial(args.backup, backup);
  }
  console.log(JSON.stringify({applied: entries.reduce((n, e) => n + e.done.length, 0), backup: args.backup}));
}

async function revert(args, db, auth) {
  const backup = JSON.parse(fs.readFileSync(args.backup, "utf8"));
  if (backup.kind !== MARK || backup.project !== args.project) throw new Error("Backup is not from this script / project.");
  for (const e of backup.entries) {
    const steps = [];
    if (e.done.includes("copy_binding")) {
      const snap = await db.collection(BINDINGS).doc(e.dlgUid).get();
      if (snap.exists && (snap.data() || {}).migratedBy === MARK) steps.push("delete_dlg_binding");
    }
    if (e.done.includes("create_dlg_user")) {
      const u = await getUser(auth, e.dlgUid);
      if (u && !u.metadata.lastSignInTime) steps.push("delete_dlg_user");
      else if (u) steps.push("keep_dlg_user_signed_in");
    }
    if (e.done.includes("disable_legacy") && e.legacyDisabledBefore === false) steps.push("enable_legacy");
    console.log(JSON.stringify({id: e.id, steps, mode: args.apply ? "apply" : "dry-run"}));
    if (!args.apply) continue;
    for (const st of steps) {
      if (st === "delete_dlg_binding") await db.collection(BINDINGS).doc(e.dlgUid).delete();
      if (st === "delete_dlg_user") await auth.deleteUser(e.dlgUid);
      if (st === "enable_legacy") await auth.updateUser(e.legacyUid, {disabled: false});
    }
  }
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  args.project = common.assertTarget(args);
  const L = loadLogic();
  if (!getApps().length) initializeApp({projectId: args.project});
  const db = getFirestore();
  const auth = getAuth();
  if (args.revert) await revert(args, db, auth);
  else await migrate(args, db, auth, L);
}

if (require.main === module) {
  main().catch((e) => {
    console.error(String(e && e.message ? e.message : e));
    process.exit(1);
  });
}

module.exports = {parseArgs, planDelegate, safeClaims};
