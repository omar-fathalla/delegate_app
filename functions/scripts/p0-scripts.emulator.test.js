/**
 * Emulator test for the P0 scripts (purge, revoke+reset, role counts).
 *   firebase emulators:exec --only auth,firestore --project demo-p0-scripts \
 *     "node --test functions/scripts/p0-scripts.emulator.test.js"
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const admin = require("firebase-admin");
const common = require("./p0-common");
const {purge} = require("./purge-password-fields");
const {run} = require("./revoke-and-force-reset");
const {counts} = require("./role-counts");
const usersCompany = require("./backfill-delegate-users-company");
const penaltyOrg = require("./backfill-penalty-organization-id");
const ghostCleanup = require("./cleanup-ghost-delegate-docs");
const delegateCreatedAt = require("./backfill-delegate-created-at");
const rolelessUsers = require("./cleanup-roleless-users-docs");
const docBackup = require("./doc-backup");

const live = !!process.env.FIRESTORE_EMULATOR_HOST && !!process.env.FIREBASE_AUTH_EMULATOR_HOST;

test("guards: allow-list, normalized; prod and look-alikes refused", () => {
  const t = (...a) => common.assertTarget(common.parseArgs(a));
  assert.throws(() => t(), /required/);
  for (const p of ["practice-firebase-72df1", "Practice-Firebase-72df1", " practice-firebase-72df1 ",
    "projects/practice-firebase-72df1", "123456789012", "tashil-prod", "tashil-dev2", "demo-", "other"]) {
    assert.throws(() => t("--project", p, "--apply"), /allow-list|required/, p);
  }
  assert.equal(t("--project=tashil-dev"), "tashil-dev");
  assert.equal(t("--project", " Tashil-Dev "), "tashil-dev");
  assert.equal(t("--project", "projects/tashil-dev"), "tashil-dev");
  assert.equal(t("--project", "demo-p0-scripts"), "demo-p0-scripts");
  assert.throws(() => t("--project", "practice-firebase-72df1", "--allow-prod-project=tashil-dev"), /allow-list/);
  assert.equal(t("--project", "practice-firebase-72df1", "--allow-prod-project=practice-firebase-72df1"), "practice-firebase-72df1");
  assert.equal(common.resetPriority("super_admin"), 0);
  assert.equal(common.resetPriority("hr"), 1);
  assert.equal(common.resetPriority("delegate"), -1);
});

test("purge, revoke+reset and role counts on emulators", {skip: !live}, async () => {
  admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-p0-scripts"});
  const db = admin.firestore(); const auth = admin.auth();
  await auth.createUser({uid: "sa", email: "sa@e.test"});
  await auth.createUser({uid: "hr", email: "hr@e.test"});
  await db.doc("users/sa").set({role: "super-admin", email: "sa@e.test", password: "x"});
  await db.doc("users/hr").set({role: "hr", email: "hr@e.test", temporaryPassword: "y"});
  await db.doc("users/d1").set({role: "delegate", phoneNumber: "010"});

  const dry = await purge(db, false);
  assert.equal(dry.withSecret, 2); assert.equal(dry.updated, 0);
  assert.equal((await db.doc("users/sa").get()).get("password"), "x");
  const ap = await purge(db, true);
  assert.equal(ap.updated, 2);
  assert.equal((await purge(db, false)).withSecret, 0);

  const before = (await auth.getUser("sa")).tokensValidAfterTime;
  const dr = await run(db, auth, {apply: false, superOnly: false});
  assert.deepEqual([dr.targets, dr.superAdmins, dr.revoked], [2, 1, 0]);
  const so = await run(db, auth, {apply: true, superOnly: true});
  assert.deepEqual([so.targets, so.revoked, so.resetQueued], [1, 1, 1]);
  assert.notEqual((await auth.getUser("sa")).tokensValidAfterTime, before);
  assert.equal((await db.doc("users/hr").get()).get("requireReLogin"), undefined);
  assert.equal((await db.collection("mail").get()).size, 1);

  assert.deepEqual(await counts(db), {total: 3, byRole: {"super-admin": 1, "hr": 1, "delegate": 1}});
  await Promise.all(admin.apps.map((a) => a && a.delete()));
});

// TAS-224: penalty organizationId backfill.
test("penalty org resolution: branch first, unique company, never a guess", () => {
  const {resolvePenaltyOrg: r} = penaltyOrg;
  const branchOrg = new Map([["b1", "oA"], ["bX", "oX"]]);
  const companyOrgs = new Map([["c1", new Set(["oA"])], ["cMulti", new Set(["oA", "oB"])]]);
  assert.deepEqual(r({organizationId: "oZ"}, branchOrg, companyOrgs), {org: "", how: "hasOrg"});
  assert.deepEqual(r({branchId: "b1", companyId: "cMulti"}, branchOrg, companyOrgs), {org: "oA", how: "byBranch"});
  assert.deepEqual(r({companyId: "c1"}, branchOrg, companyOrgs), {org: "oA", how: "byUniqueCompany"});
  assert.deepEqual(r({companyId: "cMulti"}, branchOrg, companyOrgs), {org: "", how: "ambiguousCompany"});
  assert.deepEqual(r({branchId: "bX", companyId: "c1"}, branchOrg, companyOrgs), {org: "", how: "branchCompanyMismatch"});
  assert.deepEqual(r({companyId: "nowhere"}, branchOrg, companyOrgs), {org: "", how: "unresolved"});
});

test("penalty org backfill on the emulator: dry run writes nothing, apply fills only the gap", {skip: !live}, async () => {
  if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-p0-scripts"});
  const db = admin.firestore();
  await db.doc("organizations/oA/companies/c1").set({name: "fake"});
  await db.doc("organizations/oA/companies/cM").set({name: "fake"});
  await db.doc("organizations/oB/companies/cM").set({name: "fake"});
  await db.doc("branches/b1").set({organizationUID: "oB", companyUID: "cM"});
  await db.doc("penalties/p-unique").set({companyId: "c1", title: "fake"});
  await db.doc("penalties/p-branch").set({companyId: "cM", branchId: "b1", title: "fake"});
  await db.doc("penalties/p-ambig").set({companyId: "cM", title: "fake"});
  await db.doc("penalties/p-has").set({companyId: "c1", organizationId: "oKeep", title: "fake"});

  const dry = await penaltyOrg.backfill(db, false);
  assert.equal(dry.updated, 0);
  assert.equal((await db.doc("penalties/p-unique").get()).get("organizationId"), undefined);

  const run = await penaltyOrg.backfill(db, true);
  assert.equal(run.updated, 2);
  assert.equal(run.ambiguousCompany, 1);
  assert.equal((await db.doc("penalties/p-unique").get()).get("organizationId"), "oA");
  assert.equal((await db.doc("penalties/p-branch").get()).get("organizationId"), "oB");
  assert.equal((await db.doc("penalties/p-ambig").get()).get("organizationId"), undefined);
  assert.equal((await db.doc("penalties/p-has").get()).get("organizationId"), "oKeep");
  assert.equal((await db.doc("penalties/p-unique").get()).get("title"), "fake");

  const again = await penaltyOrg.backfill(db, true);
  assert.equal(again.updated, 0, "second run is a no-op");
});

// TAS-225: companyUID backfill on delegate users docs.
test("users company resolution: one company only, field roles only", () => {
  const {resolveUserCompany: r} = usersCompany;
  const one = {companies: new Set(["c1"]), orgs: new Set(["oA"])};
  const twoOrgs = {companies: new Set(["c1"]), orgs: new Set(["oA", "oB"])};
  const twoCos = {companies: new Set(["c1", "c2"]), orgs: new Set(["oA"])};
  assert.deepEqual(r({role: "hr"}, one), {how: "notDelegate", patch: {}});
  assert.deepEqual(r({role: "delegate", companyUID: "cX"}, one), {how: "hasCompany", patch: {}});
  assert.deepEqual(r({role: "delegate"}, one), {how: "filled", patch: {companyUID: "c1", organizationUID: "oA"}});
  assert.deepEqual(r({role: "Promoter", organizationUID: "oZ"}, one), {how: "filled", patch: {companyUID: "c1"}});
  assert.deepEqual(r({role: "delegate"}, twoOrgs), {how: "filled", patch: {companyUID: "c1"}});
  assert.deepEqual(r({role: "delegate"}, twoCos), {how: "severalCompanies", patch: {}});
  assert.deepEqual(r({role: "delegate"}, undefined), {how: "noDelegateDoc", patch: {}});
});

test("users company backfill on the emulator: dry run writes nothing, apply fills only the gap", {skip: !live}, async () => {
  if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-p0-scripts"});
  const db = admin.firestore();
  await db.doc("organizations/oA/companies/c1/delegates/u-fill").set({fullName: "fake"});
  await db.doc("organizations/oA/companies/c1/delegates/u-multi").set({fullName: "fake"});
  await db.doc("organizations/oA/companies/c2/delegates/u-multi").set({fullName: "fake"});
  await db.doc("users/u-fill").set({role: "delegate", phoneNumber: "0100000000x"});
  await db.doc("users/u-multi").set({role: "delegate"});
  await db.doc("users/u-keep").set({role: "delegate", companyUID: "cKeep"});
  await db.doc("users/u-orphan").set({role: "promoter"});
  await db.doc("users/u-staff").set({role: "hr"});

  const dry = await usersCompany.backfill(db, false);
  assert.equal(dry.updated, 0);
  assert.equal((await db.doc("users/u-fill").get()).get("companyUID"), undefined);

  const run = await usersCompany.backfill(db, true);
  assert.equal(run.updated, 1);
  assert.equal(run.severalCompanies, 1);
  assert.ok(run.noDelegateDoc >= 1, "u-orphan (and earlier tests' users) have no delegate doc");
  const filled = (await db.doc("users/u-fill").get()).data();
  assert.equal(filled.companyUID, "c1");
  assert.equal(filled.organizationUID, "oA");
  assert.equal(filled.phoneNumber, "0100000000x");
  assert.equal((await db.doc("users/u-multi").get()).get("companyUID"), undefined);
  assert.equal((await db.doc("users/u-keep").get()).get("companyUID"), "cKeep");
  assert.equal((await db.doc("users/u-staff").get()).get("companyUID"), undefined);
  assert.equal((await usersCompany.backfill(db, true)).updated, 0, "second run is a no-op");
});

// TAS-230: server createdAt for nested delegates with no start date.
test("delegate date classification: only docs with no date get createdAt", () => {
  const {classifyDelegateDate: c, needsCreatedAt: n} = delegateCreatedAt;
  assert.equal(c({createdAt: "x"}), "hasCreatedAt");
  assert.equal(c({hiredAt: "x"}), "hasOtherDate");
  assert.equal(c({subscription: {startDate: "x"}}), "hasOtherDate");
  assert.equal(c({documents: [{uploadedAt: "2026-01-02"}]}), "fromUploadedAt");
  assert.equal(c({documents: []}), "noDate");
  assert.equal(c({}), "noDate");
  assert.deepEqual(["hasCreatedAt", "hasOtherDate", "fromUploadedAt", "noDate"].map(n), [false, false, true, true]);
});

test("delegate createdAt backfill on the emulator: dry run writes nothing, apply uses createTime", {skip: !live}, async () => {
  if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-p0-scripts"});
  const db = admin.firestore();
  const base = "organizations/oD/companies/cD/delegates";
  await db.doc(`${base}/d-none`).set({fullName: "fake"});
  await db.doc(`${base}/d-upload`).set({fullName: "fake", documents: [{uploadedAt: "2020-01-01T00:00:00.000"}]});
  const keep = admin.firestore.Timestamp.fromDate(new Date("2024-05-05T00:00:00Z"));
  await db.doc(`${base}/d-keep`).set({fullName: "fake", createdAt: keep});
  await db.doc(`${base}/d-hired`).set({fullName: "fake", hiredAt: "2024-01-01"});
  await db.doc("delegates/top-level").set({fullName: "fake"});

  const dry = await delegateCreatedAt.backfill(db, false);
  assert.equal(dry.updated, 0);
  assert.equal((await db.doc(`${base}/d-none`).get()).get("createdAt"), undefined);

  const run = await delegateCreatedAt.backfill(db, true);
  // Earlier tests leave undated delegate docs in the same emulator: the
  // apply writes exactly what the dry run counted.
  assert.ok(dry.noDate >= 1 && dry.fromUploadedAt >= 1);
  assert.equal(run.updated, dry.noDate + dry.fromUploadedAt);
  const none = await db.doc(`${base}/d-none`).get();
  assert.ok(none.get("createdAt") instanceof admin.firestore.Timestamp);
  assert.equal(none.get("createdAt").toMillis(), none.createTime.toMillis());
  assert.ok((await db.doc(`${base}/d-upload`).get()).get("createdAt") instanceof admin.firestore.Timestamp);
  assert.equal((await db.doc(`${base}/d-keep`).get()).get("createdAt").toMillis(), keep.toMillis());
  assert.equal((await db.doc(`${base}/d-hired`).get()).get("createdAt"), undefined);
  assert.equal((await db.doc("delegates/top-level").get()).get("createdAt"), undefined);
  assert.equal((await delegateCreatedAt.backfill(db, true)).updated, 0, "second run is a no-op");
});

// TAS-251: ghost delegate link docs cleanup.
test("ghost classification: identity, then state, else ghost; field lists match delegate_identity.ts", () => {
  const {classifyDelegateDoc: c} = ghostCleanup;
  assert.equal(c({fullName: "x"}), "real");
  assert.equal(c({phone: "010"}), "real");
  assert.equal(c({idNumber: "123"}), "real");
  assert.equal(c({status: "active", boundDeviceId: "d"}), "hasState");
  assert.equal(c({approvedRequestId: "r"}), "hasState");
  assert.equal(c({subscription: {periodCode: "x"}}), "hasState");
  assert.equal(c({boundDeviceId: "d", createdAt: "x", fullName: "  "}), "ghost");
  assert.equal(c({}), "ghost");
  const src = require("fs").readFileSync(require("path").join(__dirname, "../src/delegate_identity.ts"), "utf8");
  const list = (name) => JSON.parse(src.match(new RegExp(`${name} = (\\[[^\\]]*\\])`))[1].replace(/\s+/g, " ").replace(/,\s*]/, "]"));
  assert.deepEqual(ghostCleanup.NAME_FIELDS, list("DELEGATE_NAME_FIELDS"));
  assert.deepEqual(ghostCleanup.NATIONAL_ID_FIELDS, list("DELEGATE_NATIONAL_ID_FIELDS"));
  assert.deepEqual(ghostCleanup.PHONE_FIELDS, list("DELEGATE_PHONE_FIELDS"));
});

test("ghost cleanup on the emulator: dry run deletes nothing, apply backs up then deletes ghosts only", {skip: !live}, async () => {
  if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-p0-scripts"});
  const db = admin.firestore();
  const base = "organizations/oG/companies/cG/delegates";
  await db.doc(`${base}/g-1`).set({boundDeviceId: "dev1", createdAt: admin.firestore.Timestamp.now()});
  await db.doc(`${base}/g-2`).set({deviceModel: "M31"});
  await db.doc(`${base}/real`).set({fullName: "Fake", status: "active"});
  await db.doc(`${base}/state`).set({status: "pending", boundDeviceId: "d"});
  await db.doc("delegates/top-ghost").set({boundDeviceId: "d"});

  const dry = await ghostCleanup.cleanup(db, {apply: false});
  assert.ok(dry.toDelete >= 2);
  assert.equal(dry.deleted, 0);
  assert.ok((await db.doc(`${base}/g-1`).get()).exists);
  await assert.rejects(ghostCleanup.cleanup(db, {apply: true}), /backup/);
  assert.ok((await db.doc(`${base}/g-1`).get()).exists, "no delete without a backup");

  const file = require("path").join(require("os").tmpdir(), `ghost-backup-${Date.now()}.json`);
  const run = await ghostCleanup.cleanup(db, {apply: true, backup: file, project: "demo"});
  assert.equal(run.deleted, dry.toDelete);
  const saved = JSON.parse(require("fs").readFileSync(file, "utf8"));
  assert.equal(saved.docs.length, run.deleted);
  assert.ok(saved.docs.some((d) => d.path === `${base}/g-1` && d.data.boundDeviceId === "dev1"));
  assert.equal((await db.doc(`${base}/g-1`).get()).exists, false);
  assert.equal((await db.doc(`${base}/g-2`).get()).exists, false);
  assert.ok((await db.doc(`${base}/real`).get()).exists);
  assert.ok((await db.doc(`${base}/state`).get()).exists);
  assert.ok((await db.doc("delegates/top-ghost").get()).exists);
  assert.equal((await ghostCleanup.cleanup(db, {apply: false})).toDelete, 0, "nothing left");
  require("fs").unlinkSync(file);
});

// TAS-440: per-doc guarded delete, honest counts, rollback.
test("ghost cleanup: a doc changed after the read is skipped and counted; rollback restores without overwriting", {skip: !live}, async () => {
  if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-p0-scripts"});
  const db = admin.firestore();
  const base = "organizations/oR/companies/cR/delegates";
  const ts = admin.firestore.Timestamp.fromMillis(1700000000000);
  await db.doc(`${base}/r-1`).set({boundDeviceId: "d1", createdAt: ts, loc: new admin.firestore.GeoPoint(30, 31)});
  await db.doc(`${base}/r-2`).set({boundDeviceId: "d2"});
  const [s1, s2] = await Promise.all([db.doc(`${base}/r-1`).get(), db.doc(`${base}/r-2`).get()]);
  await db.doc(`${base}/r-2`).update({boundDeviceId: "d2b"}); // changed after the read
  const del = await docBackup.deleteGuarded(db, [s1, s2]);
  assert.deepEqual([del.deleted, del.skippedChanged, del.failed], [1, 1, 0]);
  assert.ok((await db.doc(`${base}/r-2`).get()).exists, "changed doc kept");

  const os = require("os"); const fs = require("fs"); const p = require("path");
  const file = p.join(os.tmpdir(), `ghost-rb-${Date.now()}.json`);
  const run = await ghostCleanup.cleanup(db, {apply: true, backup: file, project: "demo"});
  assert.ok(run.deleted >= 1);
  assert.throws(() => docBackup.writeBackup(file, {script: "x", docs: []}), /overwrite/);
  await db.doc(`${base}/r-2`).set({boundDeviceId: "came back"});
  const dryRb = await ghostCleanup.rollback(db, {file, apply: false, project: "demo"});
  assert.equal(dryRb.restored, 0);
  assert.equal((await db.doc(`${base}/r-2`).get()).get("boundDeviceId"), "came back");
  await assert.rejects(rolelessUsers.rollback(db, {file, apply: true, project: "demo"}), /written by/);
  await assert.rejects(ghostCleanup.rollback(db, {file, apply: true, project: "other"}), /project/);
  const rb = await ghostCleanup.rollback(db, {file, apply: true, project: "demo"});
  assert.equal(rb.existsNow, 1, "r-2 exists again and is not overwritten");
  assert.equal(rb.restored, rb.missing);
  assert.equal((await db.doc(`${base}/r-2`).get()).get("boundDeviceId"), "came back");
  fs.unlinkSync(file);
});

// TAS-439: role-less users docs left by old builds' profile-photo upload.
test("roleless users classification: allow-list, photo vs delegate doc, roles kept", () => {
  const c = rolelessUsers.classifyUsersDoc;
  const photos = new Set(["https://x/p1"]);
  assert.equal(c({role: "delegate", photoURL: "https://x/p1"}, photos), "hasRole");
  assert.equal(c({role: "hr"}, undefined), "hasRole");
  assert.equal(c({updatedAt: 1}, undefined), "onlyTimestamp");
  assert.equal(c({role: "", updatedAt: 1, uid: "u"}, undefined), "onlyTimestamp");
  assert.equal(c({photoURL: "https://x/p1", profileImageUrl: "https://x/p1", personalPhotoURL: "https://x/p1", updatedAt: 1}, photos), "photoMatches");
  assert.equal(c({photoURL: "https://x/p2", updatedAt: 1}, photos), "photoDiffers");
  assert.equal(c({photoURL: "https://x/p1", personalPhotoURL: "https://x/p2"}, photos), "photoDiffers");
  assert.equal(c({photoURL: "https://x/p1"}, undefined), "noDelegateDoc");
  for (const k of ["displayName", "fullName", "phoneNumber", "fcmToken", "email"]) {
    assert.equal(c({photoURL: "https://x/p1", [k]: "v"}, photos), "extraKeys", k);
  }
  assert.equal(c({role: null, photoURL: "https://x/p1"}, photos), "extraKeys", "odd role value is kept");
  assert.ok(rolelessUsers.isRoleless(undefined) && rolelessUsers.isRoleless("") && rolelessUsers.isRoleless(3));
  assert.deepEqual([...rolelessUsers.delegatePhotos({photoURL: "a", documents: [
    {documentKey: "personalPhoto", documentURL: "b"}, {documentKey: "idFront", documentURL: "c"}]})].sort(), ["a", "b"]);
});

test("roleless users cleanup on the emulator: dry run, backup, delete only safe docs, rollback", {skip: !live}, async () => {
  if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-p0-scripts"});
  const db = admin.firestore();
  const now = admin.firestore.Timestamp.now();
  const del = (co, id, data) => db.doc(`organizations/oU/companies/${co}/delegates/${id}`).set(data);
  await del("c1", "u-match", {fullName: "A", photoURL: "https://x/a"});
  await del("c1", "u-docs", {fullName: "B", documents: [{documentKey: "personalPhoto", documentURL: "https://x/b"}]});
  await del("c1", "u-differs", {fullName: "C", photoURL: "https://x/old"});
  await del("c2", "other-id", {fullName: "D", uid: "u-byfield", personalPhotoURL: "https://x/d"});
  const users = {
    "u-match": {photoURL: "https://x/a", profileImageUrl: "https://x/a", personalPhotoURL: "https://x/a", updatedAt: now},
    "u-docs": {photoURL: "https://x/b", profileImageUrl: "https://x/b", updatedAt: now},
    "u-byfield": {personalPhotoURL: "https://x/d", updatedAt: now},
    "u-tsonly": {updatedAt: now},
    "u-differs": {photoURL: "https://x/new", updatedAt: now},
    "u-nodelegate": {photoURL: "https://x/e", updatedAt: now},
    "u-name": {photoURL: "https://x/a", displayName: "Fake", updatedAt: now},
    "u-fcm": {fcmToken: "t", updatedAt: now},
    "u-delegate": {role: "delegate", photoURL: "https://x/a"},
    "u-staff": {role: "hr", updatedAt: now},
  };
  for (const [id, d] of Object.entries(users)) await db.doc(`users/${id}`).set(d);

  const dry = await rolelessUsers.cleanup(db, {apply: false, listKept: true});
  assert.equal(dry.deleted, 0);
  assert.equal(dry.toDelete, 4);
  assert.deepEqual([dry.photoMatches, dry.onlyTimestamp, dry.photoDiffers, dry.noDelegateDoc, dry.extraKeys], [3, 1, 1, 1, 2]);
  assert.deepEqual(dry.kept.photoDiffers, ["u-differs"]);
  assert.deepEqual(dry.kept.noDelegateDoc, ["u-nodelegate"]);
  assert.ok((await db.doc("users/u-match").get()).exists);
  await assert.rejects(rolelessUsers.cleanup(db, {apply: true}), /backup/);

  const fs = require("fs"); const file = require("path").join(require("os").tmpdir(), `roleless-${Date.now()}.json`);
  const run = await rolelessUsers.cleanup(db, {apply: true, backup: file, project: "demo"});
  assert.deepEqual([run.deleted, run.skippedChanged, run.failed], [4, 0, 0]);
  assert.equal((fs.statSync(file).mode & 0o777), 0o600);
  const saved = JSON.parse(fs.readFileSync(file, "utf8"));
  assert.deepEqual(saved.docs.map((d) => d.path).sort(), ["users/u-byfield", "users/u-docs", "users/u-match", "users/u-tsonly"]);
  for (const id of ["u-match", "u-docs", "u-byfield", "u-tsonly"]) assert.equal((await db.doc(`users/${id}`).get()).exists, false, id);
  for (const id of ["u-differs", "u-nodelegate", "u-name", "u-fcm", "u-delegate", "u-staff"]) assert.ok((await db.doc(`users/${id}`).get()).exists, id);
  assert.ok((await db.doc("organizations/oU/companies/c1/delegates/u-match").get()).exists, "delegate docs untouched");
  assert.equal((await rolelessUsers.cleanup(db, {apply: false})).toDelete, 0, "second run is a no-op");

  const rb = await rolelessUsers.rollback(db, {file, apply: true, project: "demo"});
  assert.deepEqual([rb.inBackup, rb.restored, rb.existsNow, rb.failed], [4, 4, 0, 0]);
  const back = await db.doc("users/u-match").get();
  assert.equal(back.get("photoURL"), "https://x/a");
  assert.equal(back.get("updatedAt").toMillis(), now.toMillis(), "timestamp restored as a Timestamp");
  fs.unlinkSync(file);
});

// TAS-440 review: a live copy without `uid` keeps its ghost; deleted log; --expect.
test("ghost classification by live copies: none, live with uid, live without uid", () => {
  const g = ghostCleanup.classifyGhost;
  assert.equal(g("d1", []), "ghost");
  assert.equal(g("d1", [{id: "d1", data: {fullName: "x", status: "deleted"}}]), "ghost", "deleted copy is not live");
  assert.equal(g("d1", [{id: "d1", data: {boundDeviceId: "x"}}]), "ghost", "another ghost is not live");
  assert.equal(g("d1", [{id: "d1", data: {fullName: "x", uid: "d1"}}]), "ghostLiveByUid");
  assert.equal(g("d1", [{id: "d1", data: {fullName: "x"}}]), "ghostLiveNoUid");
  assert.equal(g("d1", [{id: "d1", data: {fullName: "x"}}, {id: "d1", data: {phone: "0", uid: "d1"}}]), "ghostLiveByUid");
  assert.doesNotThrow(() => docBackup.checkExpect({apply: true, project: "tashil-dev", count: 3}));
  assert.throws(() => docBackup.checkExpect({apply: true, project: "practice-firebase-72df1", count: 3}), /needs --expect/);
  assert.throws(() => docBackup.checkExpect({apply: true, project: "tashil-dev", expect: "2", count: 3}), /does not match/);
  assert.throws(() => docBackup.checkExpect({apply: true, project: "tashil-dev", expect: "3x", count: 3}), /does not match/);
  assert.doesNotThrow(() => docBackup.checkExpect({apply: true, project: "practice-firebase-72df1", expect: "3", count: 3}));
});

test("ghost cleanup on the emulator: live copy without uid is kept; related docs backed up; rollback only what this run deleted", {skip: !live}, async () => {
  if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-p0-scripts"});
  const db = admin.firestore();
  const fs = require("fs"); const p = require("path"); const os = require("os");
  const A = "organizations/oL/companies/cA/delegates"; const B = "organizations/oL/companies/cB/delegates";
  await db.doc(`${A}/moved`).set({fullName: "Moved", phoneNumber: "010", status: "active"}); // live, no uid
  await db.doc(`${B}/moved`).set({boundDeviceId: "old"}); // ghost of it
  await db.doc(`${A}/byuid`).set({fullName: "By uid", uid: "byuid", status: "active"});
  await db.doc(`${B}/byuid`).set({boundDeviceId: "old"});
  await db.doc(`${B}/alone`).set({boundDeviceId: "old"});
  await db.doc("users/alone").set({role: "delegate", fcmToken: "t"});
  await db.doc("deviceBindings/alone").set({deviceId: "aid_x"});

  const dry = await ghostCleanup.cleanup(db, {apply: false, listKept: true});
  assert.deepEqual(dry.keptLiveNoUid, [`${B}/moved`]);
  assert.ok(dry.ghostLiveNoUid >= 1 && dry.ghostLiveByUid >= 1);
  const file = p.join(os.tmpdir(), `ghost-live-${Date.now()}.json`);
  await assert.rejects(ghostCleanup.cleanup(db, {apply: true, backup: file, project: "demo", expect: String(dry.toDelete + 1)}), /does not match/);
  assert.equal(fs.existsSync(file), false, "a wrong --expect writes nothing");
  assert.ok((await db.doc(`${B}/alone`).get()).exists);

  const run = await ghostCleanup.cleanup(db, {apply: true, backup: file, project: "demo", expect: String(dry.toDelete)});
  assert.equal(run.deleted, dry.toDelete);
  assert.ok((await db.doc(`${B}/moved`).get()).exists, "ghost of a live copy without uid is kept");
  assert.equal((await db.doc(`${B}/byuid`).get()).exists, false);
  assert.equal((await db.doc(`${B}/alone`).get()).exists, false);
  const saved = JSON.parse(fs.readFileSync(file, "utf8"));
  assert.deepEqual(saved.related.map((r) => r.path).filter((x) => x.endsWith("/alone")).sort(), ["deviceBindings/alone", "users/alone"]);
  const log = fs.readFileSync(`${file}.deleted`, "utf8").split("\n").filter(Boolean);
  assert.equal(log.length, run.deleted);

  // What the trigger would do on dev; then rollback with --include-related.
  await db.doc("users/alone").delete(); await db.doc("deviceBindings/alone").delete();
  const rb = await ghostCleanup.rollback(db, {file, apply: true, project: "demo", includeRelated: true});
  assert.equal(rb.failed, 0);
  assert.ok((await db.doc(`${B}/alone`).get()).exists);
  assert.equal((await db.doc("users/alone").get()).get("fcmToken"), "t");
  assert.equal((await db.doc("deviceBindings/alone").get()).get("deviceId"), "aid_x");
  fs.unlinkSync(file); fs.unlinkSync(`${file}.deleted`);
});

test("guarded delete: a doc someone else deleted first is alreadyGone and rollback does not bring it back", {skip: !live}, async () => {
  if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-p0-scripts"});
  const db = admin.firestore();
  const fs = require("fs"); const p = require("path"); const os = require("os");
  const base = "organizations/oN/companies/cN/delegates";
  await db.doc(`${base}/n-1`).set({boundDeviceId: "a"});
  await db.doc(`${base}/n-2`).set({boundDeviceId: "b"});
  const snaps = await Promise.all([db.doc(`${base}/n-1`).get(), db.doc(`${base}/n-2`).get()]);
  const file = p.join(os.tmpdir(), `gone-${Date.now()}.json`);
  const abs = docBackup.writeBackup(file, {project: "demo", script: "cleanup-ghost-delegate-docs", docs: snaps});
  await db.doc(`${base}/n-2`).delete(); // HR delete before the script got to it
  const del = await docBackup.deleteGuarded(db, snaps, abs);
  assert.deepEqual([del.deleted, del.alreadyGone, del.skippedChanged, del.failed], [1, 1, 0, 0]);
  const rb = await ghostCleanup.rollback(db, {file, apply: true, project: "demo"});
  assert.deepEqual([rb.deletedByScript, rb.notDeletedByScript, rb.restored], [1, 1, 1]);
  assert.ok((await db.doc(`${base}/n-1`).get()).exists);
  assert.equal((await db.doc(`${base}/n-2`).get()).exists, false, "not restored: this run did not delete it");
  fs.unlinkSync(file); fs.unlinkSync(`${file}.deleted`);
});

// TAS-440 follow-ups (Grok 13:43): related only for deleted ghosts, non-nested
// live copies, a failed log append.
test("ghost follow-ups: related restored only for deleted ghosts; non-nested live copy keeps the ghost; log failure is reported", {skip: !live}, async () => {
  if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-p0-scripts"});
  const db = admin.firestore();
  const fs = require("fs"); const p = require("path"); const os = require("os");
  const B = "organizations/oF/companies/cF/delegates";
  // Non-nested live copy without uid: its nested ghost is kept.
  await db.doc("delegates/top-live").set({fullName: "Top", status: "active"});
  await db.doc(`${B}/top-live`).set({boundDeviceId: "old"});
  const dry = await ghostCleanup.cleanup(db, {apply: false, listKept: true});
  assert.ok(dry.keptLiveNoUid.includes(`${B}/top-live`));

  // Two ghosts with related docs; one changes before the delete (kept).
  for (const id of ["f-del", "f-kept"]) {
    await db.doc(`${B}/${id}`).set({boundDeviceId: "old"});
    await db.doc(`users/${id}`).set({role: "delegate"});
    await db.doc(`deviceBindings/${id}`).set({deviceId: `aid_${id}`});
  }
  const snaps = await Promise.all(["f-del", "f-kept"].map((id) => db.doc(`${B}/${id}`).get()));
  const related = [];
  for (const s of snaps) {
    for (const x of [`users/${s.id}`, `deviceBindings/${s.id}`]) related.push({snap: await db.doc(x).get(), for: [s.ref.path]});
  }
  const file = p.join(os.tmpdir(), `ghost-rel-${Date.now()}.json`);
  const abs = docBackup.writeBackup(file, {project: "demo", script: "cleanup-ghost-delegate-docs", docs: snaps, related});
  await db.doc(`${B}/f-kept`).update({boundDeviceId: "changed"});
  const del = await docBackup.deleteGuarded(db, snaps, abs);
  assert.deepEqual([del.deleted, del.skippedChanged, del.logFailed], [1, 1, 0]);
  for (const x of ["users/f-del", "deviceBindings/f-del", "users/f-kept", "deviceBindings/f-kept"]) await db.doc(x).delete();
  const rb = await ghostCleanup.rollback(db, {file, apply: true, project: "demo", includeRelated: true});
  assert.equal(rb.relatedForDeleted, 2);
  assert.ok((await db.doc("users/f-del").get()).exists);
  assert.ok((await db.doc("deviceBindings/f-del").get()).exists);
  assert.equal((await db.doc("deviceBindings/f-kept").get()).exists, false, "kept ghost's binding does not come back");
  assert.equal((await db.doc("users/f-kept").get()).exists, false);
  fs.unlinkSync(file); fs.unlinkSync(`${file}.deleted`);

  // The log cannot be written: the doc is still deleted and reported, not "failed".
  await db.doc(`${B}/f-log`).set({boundDeviceId: "old"});
  const s3 = await db.doc(`${B}/f-log`).get();
  const file2 = p.join(os.tmpdir(), `ghost-log-${Date.now()}.json`);
  const abs2 = docBackup.writeBackup(file2, {project: "demo", script: "cleanup-ghost-delegate-docs", docs: [s3]});
  fs.chmodSync(`${abs2}.deleted`, 0o400);
  const del2 = await docBackup.deleteGuarded(db, [s3], abs2);
  assert.deepEqual([del2.deleted, del2.failed, del2.logFailed], [1, 0, 1]);
  assert.deepEqual(del2.logFailedPaths, [`${B}/f-log`]);
  fs.chmodSync(`${abs2}.deleted`, 0o600); fs.unlinkSync(file2); fs.unlinkSync(`${file2}.deleted`);
});
