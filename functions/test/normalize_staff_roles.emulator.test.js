/**
 * TAS-318 emulator test for scripts/normalize-staff-roles.js.
 *   npm run test:functions:tas318-roles
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const os = require("os");
const path = require("path");
const admin = require("firebase-admin");
const S = require("../scripts/normalize-staff-roles");

const live = !!process.env.FIRESTORE_EMULATOR_HOST;
const project = process.env.GCLOUD_PROJECT || "demo-tas318";

test("dry run, apply with precondition, re-run is 0, revert only untouched docs", {skip: !live}, async () => {
  if (!admin.apps.length) admin.initializeApp({projectId: project});
  const db = admin.firestore();
  const seed = {
    "u-ca": "company_admin", "u-admin": "admin", "u-cs": "company_supervisor", "u-hr": "human_resources",
    "u-tech": "technical-support", "u-del": "Delegate", "u-ok": "company-admin", "u-sup": "supervisor",
    "u-odd": "owner", "u-race": "company_hr",
  };
  for (const [id, role] of Object.entries(seed)) await db.doc(`users/${id}`).set({role, organizationUID: "o1"});
  await db.doc("organizations/o1/members/u-ca").set({role: "company_admin"});

  const out = fs.mkdtempSync(path.join(os.tmpdir(), "tas318-"));
  const logs = [];
  const log = (m) => logs.push(m);
  const base = ["--project", project, "--out", out];

  const dry = await S.run(base, {admin, log});
  assert.equal(dry.total, 10);
  assert.equal(dry.toChange, 7);
  assert.deepEqual(dry.unknown, {"\"owner\"": 1});
  assert.equal(dry.members.total, 1);
  assert.equal((await db.doc("users/u-ca").get()).get("role"), "company_admin", "dry run wrote nothing");
  assert.ok(logs.every((l) => !/u-ca|u-admin/.test(l)), "no doc ids in the output");

  // u-race is promoted by an admin after the read: the precondition must skip it.
  const ap = await S.run([...base, "--apply"], {admin, log, beforeWrite: async (r) => {
    if (r.path === "users/u-race") await db.doc("users/u-race").update({role: "company-admin", promotedBy: "x"});
  }});
  assert.equal(ap.updated, 6);
  assert.equal(ap.skippedChanged, 1);
  assert.equal(ap.left, 0);
  const ca = (await db.doc("users/u-ca").get()).data();
  assert.equal(ca.role, "company-admin");
  assert.equal(ca.roleBefore, "company_admin");
  assert.equal(ca.roleNormalizedBy, "TAS-318");
  assert.equal((await db.doc("users/u-admin").get()).get("role"), "company-admin");
  assert.equal((await db.doc("users/u-cs").get()).get("role"), "supervisor");
  assert.equal((await db.doc("users/u-del").get()).get("role"), "delegate");
  assert.equal((await db.doc("users/u-sup").get()).get("roleNormalizedBy"), undefined);
  assert.equal((await db.doc("users/u-odd").get()).get("role"), "owner");
  assert.equal((await db.doc("users/u-race").get()).get("role"), "company-admin");
  assert.equal((await db.doc("users/u-race").get()).get("roleBefore"), undefined);
  assert.equal((await db.doc("organizations/o1/members/u-ca").get()).get("role"), "company_admin", "members untouched");

  const again = await S.run(base, {admin, log});
  assert.equal(again.toChange, 0);

  // Someone changes u-hr after the apply: revert must leave it alone.
  await db.doc("users/u-hr").update({role: "accountant"});
  const rv = await S.run([...base, "--revert", ap.backup], {admin, log});
  assert.deepEqual([rv.restored, rv.conflicts, rv.missing], [5, 1, 0]);
  const back = (await db.doc("users/u-ca").get()).data();
  assert.equal(back.role, "company_admin");
  assert.equal(back.roleBefore, undefined);
  assert.equal(back.roleNormalizedBy, undefined);
  assert.equal((await db.doc("users/u-hr").get()).get("role"), "accountant");
  assert.throws(() => S.checkProject(S.parseArgs(["--project", "tashil-dev", "--apply", "--revert", ap.backup])));
});
