/**
 * TAS-318 emulator test for scripts/normalize-staff-roles.js.
 *   npm run test:functions:tas318-roles
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const os = require("os");
const path = require("path");
const {getApps, initializeApp} = require("firebase-admin/app");
const {getAuth} = require("firebase-admin/auth");
const {getFirestore} = require("firebase-admin/firestore");
const S = require("../scripts/normalize-staff-roles");

const live = !!process.env.FIRESTORE_EMULATOR_HOST && !!process.env.FIREBASE_AUTH_EMULATOR_HOST;
const project = process.env.GCLOUD_PROJECT || "demo-tas318";

test("dry run, apply with precondition, re-run is 0, revert only untouched docs", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: project});
  const db = getFirestore();
  const seed = {
    "u-ca": "company_admin", "u-admin": "admin", "u-cs": "company_supervisor", "u-hr": "human_resources",
    "u-tech": "technical-support", "u-del": "Delegate", "u-ok": "company-admin", "u-sup": "supervisor",
    "u-odd": "owner", "u-race": "company_hr", "u-ts": "Tech Support", "u-oa": "org-admin",
  };
  for (const [id, role] of Object.entries(seed)) await db.doc(`users/${id}`).set({role, organizationUID: "o1"});
  // Grok review (29 Nov): "Company Admin" with the company-admin claim is
  // changed only when the company members doc says company admin too.
  await db.doc("users/u-cah").set({role: "Company Admin", organizationUID: "o1", companyUID: "c1"});
  await db.doc("users/u-cam").set({role: "Company Admin", organizationUID: "o1", companyUID: "c1"});
  await db.doc("organizations/o1/companies/c1/members/u-cah").set({role: "hr", status: "active"});
  await db.doc("organizations/o1/companies/c1/members/u-cam").set({role: "company_admin", status: "active"});
  // Grok review (7 Dec): the claims must name the users doc's chain.
  // u-oax is organization admin of another chain in its claims: left alone.
  await db.doc("users/u-oax").set({role: "Organization Admin", organizationUID: "o1"});
  await db.doc("users/u-oay").set({role: "Organization Admin", organizationUID: "o1"});
  // Claims the backend granted (as the claims sync writes them). u-oa's
  // claim is not organization-admin and u-ts has no account, so both stay.
  const cl = (role, org = "", co = "") => ({role, orgId: org, organizationId: org, companyId: co});
  const claims = {"u-ca": cl("company-admin", "o1"), "u-admin": cl("company-admin", "o1"),
    "u-cs": cl("supervisor", "o1"), "u-hr": cl("hr", "o1"), "u-oa": cl("company-admin", "o1"),
    "u-cah": cl("company-admin", "o1", "c1"), "u-cam": cl("company-admin", "o1", "c1"),
    "u-oax": cl("organization-admin", "o2"), "u-oay": cl("organization-admin", "o1")};
  for (const [uid, c] of Object.entries(claims)) {
    await getAuth().createUser({uid}).catch(() => {});
    await getAuth().setCustomUserClaims(uid, c);
  }
  await db.doc("organizations/o1/members/u-ca").set({role: "company_admin"});

  const out = fs.mkdtempSync(path.join(os.tmpdir(), "tas318-"));
  const logs = [];
  const log = (m) => logs.push(m);
  const base = ["--project", project, "--out", out];

  const dry = await S.run(base, {log});
  assert.equal(dry.total, 16);
  assert.equal(dry.toChange, 9);
  assert.deepEqual(dry.unverified, {"\"Tech Support\" -> technical_support": 1,
    "\"org-admin\" -> organization-admin": 1, "\"Company Admin\" -> company-admin": 1,
    "\"Organization Admin\" -> organization-admin": 1});
  assert.deepEqual(dry.unknown, {"\"owner\"": 1});
  assert.equal(dry.members.total, 3);
  assert.equal((await db.doc("users/u-ca").get()).get("role"), "company_admin", "dry run wrote nothing");
  assert.ok(logs.every((l) => !/u-ca|u-admin/.test(l)), "no doc ids in the output");

  // u-race is promoted by an admin after the read: the precondition must skip it.
  const ap = await S.run([...base, "--apply"], {log, beforeWrite: async (r) => {
    if (r.path === "users/u-race") await db.doc("users/u-race").update({role: "company-admin", promotedBy: "x"});
  }});
  assert.equal(ap.updated, 8);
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
  assert.equal((await db.doc("users/u-ts").get()).get("role"), "Tech Support", "unverified left alone");
  assert.equal((await db.doc("users/u-oa").get()).get("role"), "org-admin", "unverified left alone");
  assert.equal((await db.doc("users/u-cah").get()).get("role"), "Company Admin", "members doc says hr");
  assert.equal((await db.doc("users/u-cam").get()).get("role"), "company-admin", "members doc agrees");
  assert.equal((await db.doc("users/u-oax").get()).get("role"), "Organization Admin", "claims name chain o2");
  assert.equal((await db.doc("users/u-oay").get()).get("role"), "organization-admin", "claims name chain o1");
  assert.equal((await db.doc("users/u-race").get()).get("role"), "company-admin");
  assert.equal((await db.doc("users/u-race").get()).get("roleBefore"), undefined);
  assert.equal((await db.doc("organizations/o1/members/u-ca").get()).get("role"), "company_admin", "members untouched");

  const again = await S.run(base, {log});
  assert.equal(again.toChange, 0);

  // Someone changes u-hr after the apply: revert must leave it alone.
  await db.doc("users/u-hr").update({role: "accountant"});
  const rv = await S.run([...base, "--revert", ap.backup], {log});
  assert.deepEqual([rv.restored, rv.conflicts, rv.missing], [7, 1, 0]);
  const back = (await db.doc("users/u-ca").get()).data();
  assert.equal(back.role, "company_admin");
  assert.equal(back.roleBefore, undefined);
  assert.equal(back.roleNormalizedBy, undefined);
  assert.equal((await db.doc("users/u-hr").get()).get("role"), "accountant");
  assert.throws(() => S.checkProject(S.parseArgs(["--project", "tashil-dev", "--apply", "--revert", ap.backup])));
});

test("a write error mid-run still leaves a backup of the docs written only", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: project});
  const db = getFirestore();
  const ids = ["e-1", "e-2", "e-3"];
  for (const id of ids) await db.doc(`users/${id}`).set({role: "technicalSupport"});
  const out = fs.mkdtempSync(path.join(os.tmpdir(), "tas318-err-"));
  let n = 0;
  await assert.rejects(S.run(["--project", project, "--out", out, "--apply"], {log: () => {},
    beforeWrite: async (r) => {
      if (!ids.some((id) => r.path === `users/${id}`)) return;
      if (++n === 2) throw Object.assign(new Error("deadline"), {code: 4});
    }}), /deadline/);
  const files = fs.readdirSync(out);
  assert.equal(files.length, 1);
  const rows = JSON.parse(fs.readFileSync(path.join(out, files[0]), "utf8")).rows
    .filter((r) => ids.some((id) => r.path === `users/${id}`));
  assert.equal(rows.length, 1, "only the doc written before the error");
  assert.equal((await db.doc(`users/${rows[0].path.split("/")[1]}`).get()).get("role"), "technical_support");
});
