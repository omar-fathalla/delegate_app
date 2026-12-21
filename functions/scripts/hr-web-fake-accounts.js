/**
 * Create or delete FAKE HR-web test accounts on Firebase project tashil-dev.
 *
 * Not imported by index.js. Not part of deploy. Dry-run is the default.
 * Refuses every project except tashil-dev, including practice-firebase-72df1.
 * --apply also refuses unless the credentials' project is tashil-dev.
 *
 * Passwords are generated at runtime and written only to
 * scripts/.hr-web-fake-accounts.local.json. They are never printed.
 *
 *   cd functions
 *   node scripts/hr-web-fake-accounts.js --project tashil-dev
 *   node scripts/hr-web-fake-accounts.js --project tashil-dev --apply
 *   node scripts/hr-web-fake-accounts.js --project tashil-dev --cleanup
 *   node scripts/hr-web-fake-accounts.js --project tashil-dev --cleanup --apply
 *   node scripts/hr-web-fake-accounts.js --project tashil-dev --reset-device-bindings --apply
 *     (clears the device lock of every fake delegate)
 *   node scripts/hr-web-fake-accounts.js --project tashil-dev --reset-device-bindings \
 *     --only-uid seed-fake-del-beta-4 [--only-phone 01000000018] --apply
 *     (TAS-531: only those delegates; the Maestro runner and the mac-gate use this)
 */

const fs = require("fs");
const path = require("path");
const {applicationDefault, getApp, getApps, initializeApp} = require("firebase-admin/app");
const {getAuth} = require("firebase-admin/auth");
const {FieldValue, getFirestore} = require("firebase-admin/firestore");
const lib = require("./hr-web-fake-accounts-lib");

const PASSWORD_FILE = path.join(__dirname, lib.PASSWORD_FILE_NAME);

/**
 * @param {NodeJS.ProcessEnv} env
 * @return {Promise<string>}
 */
async function lookupCredentialProject(env) {
  return lib.resolveCredentialProject({
    env,
    readFile: (filePath) => fs.readFileSync(filePath, "utf8"),
    lookup: async () => {
      const {GoogleAuth} = require("google-auth-library");
      const auth = new GoogleAuth();
      return auth.getProjectId();
    },
  });
}

function adapters() {
  const db = getFirestore();
  const auth = getAuth();
  return {
    db: {
      get: async (docPath) => {
        const snap = await db.doc(docPath).get();
        return snap.exists ? snap.data() : null;
      },
      set: async (docPath, data, opts) => {
        lib.assertNoSecretKeys(data);
        await db.doc(docPath).set(data, opts);
      },
      delete: async (docPath) => {
        await db.doc(docPath).delete();
      },
    },
    auth: {
      getUser: async (uid) => {
        try {
          const user = await auth.getUser(uid);
          return {email: user.email || "", displayName: user.displayName, customClaims: user.customClaims || {}};
        } catch (error) {
          if (error && error.code === "auth/user-not-found") return null;
          throw error;
        }
      },
      createUser: async (user) => {
        await auth.createUser(user);
      },
      updateUser: async (uid, patch) => {
        await auth.updateUser(uid, patch);
      },
      // TAS-473: fake delegates need role "delegate" (merged, never replaced).
      setCustomUserClaims: async (uid, claims) => {
        await auth.setCustomUserClaims(uid, claims);
      },
      deleteUser: async (uid) => {
        await auth.deleteUser(uid);
      },
    },
    serverTimestamp: () => FieldValue.serverTimestamp(),
  };
}

/**
 * @param {string[]} argv
 * @param {NodeJS.ProcessEnv} [env]
 */
async function main(argv, env = process.env, deps = {}) {
  const args = lib.parseArgs(argv);
  const project = lib.assertDevProject(args.project);
  const readFile = deps.readFile || ((filePath) => fs.readFileSync(filePath, "utf8"));
  lib.assertLocalCredentialSignals(env, readFile);
  const plan = lib.buildPlan();

  if (args.resetDeviceBindings && !args.apply) {
    const targets = lib.deviceResetTargets(plan, {onlyUids: args.onlyUids, onlyPhones: args.onlyPhones});
    console.log(`reset-device-bindings dry-run: ${targets.length} fake delegate(s)\n` +
      targets.map((t) => `  ${t.uid} phone=${t.phone}`).join("\n"));
    return {mode: "reset-device-bindings-dry-run", project};
  }

  if (!args.apply) {
    const text = args.cleanup ? lib.formatCleanupDryRun(plan) : lib.formatDryRun(plan);
    console.log(text);
    return {mode: args.cleanup ? "cleanup-dry-run" : "dry-run", project};
  }

  const credentialProject = await (deps.lookupCredentialProject || lookupCredentialProject)(env);
  lib.assertCredentialProject(credentialProject);
  if (lib.normalizeProject(credentialProject) !== project) {
    throw new Error("credentials project does not match --project.");
  }

  if (getApps().length === 0) {
    (deps.initializeApp || initializeApp)({
      credential: applicationDefault(),
      projectId: project,
    });
  }
  const appProject = getApp().options.projectId;
  lib.assertDevProject(appProject);
  lib.assertCredentialProject(appProject);

  const io = adapters();
  if (args.resetDeviceBindings) {
    const report = await lib.resetDeviceBindings({
      plan, db: io.db, apply: true, onlyUids: args.onlyUids, onlyPhones: args.onlyPhones,
    });
    console.log(JSON.stringify({
      mode: "reset-device-bindings",
      project,
      cleared: report.cleared.length,
      // TAS-473: this mode stops here; run --apply on its own to seed and set claims.
      seeded: false,
    }, null, 2));
    return report;
  }
  if (args.cleanup) {
    const report = await lib.cleanupSeed({plan, db: io.db, auth: io.auth});
    lib.assertNoSecretKeys(report);
    console.log(JSON.stringify({
      mode: "cleanup",
      project,
      seedTag: plan.seedTag,
      deletedDocs: report.deletedDocs.length,
      deletedAuth: report.deletedAuth.length,
      skippedDocs: report.skippedDocs,
      skippedAuth: report.skippedAuth,
    }, null, 2));
    return report;
  }

  const passwordFile = deps.passwordFile || PASSWORD_FILE;
  lib.assertPasswordFilePath(passwordFile);
  const previousLedger = lib.readPasswordLedger(passwordFile);
  const result = await lib.applySeed({
    plan,
    db: io.db,
    auth: io.auth,
    rotatePasswords: args.rotatePasswords,
    generatePassword: lib.generatePassword,
    previousLedger,
    serverTimestamp: io.serverTimestamp,
    onProgress: (ledger) => lib.writePasswordLedger(passwordFile, ledger),
  });
  lib.writePasswordLedger(passwordFile, result.ledger);
  const summary = {...result.summary, passwordFile};
  console.log(lib.formatApplySummary(summary));
  return summary;
}

module.exports = {main, PASSWORD_FILE};

if (require.main === module) {
  main(process.argv.slice(2)).catch((error) => {
    const message = error instanceof Error ? error.message : "seed failed";
    console.error(message);
    process.exitCode = 1;
  });
}
