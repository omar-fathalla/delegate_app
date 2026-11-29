#!/usr/bin/env node
/**
 * TAS-455 / TAS-460: run storage.rules through Google's REAL rules engine
 * (firebaserules projects/<project>:test). It only evaluates the file with
 * mocked firestore.get / exists; nothing is deployed or changed.
 *
 * Why: the Storage emulator passes request.resource = null on get/list, but
 * the real engine has no request.resource there ("Property resource is
 * undefined on object"), so a read rule that touches it denies everyone and
 * every emulator suite still passes. Run this before any storage rules deploy.
 *
 * Usage: node scripts/storage_rules_engine_test.js [rules file] [project]
 *   defaults: storage.rules, tashil-dev. Needs `gcloud auth login`.
 * Exit code 0 = every case matched its expectation.
 */
"use strict";
const {readFileSync} = require("fs");
const {execFileSync} = require("child_process");

const file = process.argv[2] || "storage.rules";
const project = process.argv[3] || "tashil-dev";
if (project !== "tashil-dev") {
  console.error("refusing: only tashil-dev (the :test call is read-only, but keep prod out)");
  process.exit(2);
}
const src = readFileSync(file, "utf8");
const B = `/b/${project}.firebasestorage.app/o/`;
const T = "2026-01-01T00:00:00Z";

// Users: dlgA = delegate folder owner of coA; caA = company admin of coA;
// caB = company admin of another company; sa = super admin.
const users = {
  dlgA: {role: "delegate", companyUID: "coA"},
  sa: {role: "super_admin"},
  caA: {role: "admin", companyUID: "coA", organizationUID: "o1"},
  caB: {role: "admin", companyUID: "coB", organizationUID: "o2"},
};
// TAS-447: chain admins of o1 / o2 (not in the folder matrix below).
const chainAdmins = {
  oaA: {role: "organization_admin", companyUID: "", organizationUID: "o1"},
  oaB: {role: "organization_admin", companyUID: "", organizationUID: "o2"},
  mkChain: {role: "marketing", companyUID: "", organizationUID: "o1"},
  mkOtherCo: {role: "marketing", companyUID: "coB", organizationUID: "o1"},
  // Grok review: company only in the companyId claim (callerCompany()).
  mkClaimOnly: {role: "marketing", companyUID: "", organizationUID: "o1"},
};
const intent = "/databases/(default)/documents/storage_upload_intents/dlgA";
const mocks = [
  ...Object.entries({...users, ...chainAdmins}).map(([u, data]) => ({
    function: "firestore.get",
    args: [{exactValue: `/databases/(default)/documents/users/${u}`}],
    result: {value: {data}},
  })),
  {function: "firestore.exists", args: [{exactValue: intent}], result: {value: true}},
  // TAS-447: the read lists syncDelegateFolderReaders writes.
  {function: "firestore.get", args: [{exactValue: intent}], result: {value: {data: {companyUID: "coA",
    readOrganizationUIDs: ["o1"], readCompanyUIDs: ["coA"], requestOrganizationUIDs: ["o1"]}}}},
  {function: "firestore.exists", args: [{anyValue: {}}], result: {value: false}},
  {function: "firestore.get", args: [{anyValue: {}}], result: {value: {data: {}}}},
];
function auth(uid) {
  const token = {firebase: {sign_in_provider: "password"}};
  if (uid === "dlgA") Object.assign(token, {role: "delegate", delegateId: "dlgA", companyId: "coA"});
  if (uid === "mkClaimOnly") Object.assign(token, {companyId: "coB"});
  return {uid, token};
}
const res = {name: "x", bucket: `${project}.firebasestorage.app`, size: 100, contentType: "image/png", metadata: {}};

const cases = [];
function add(label, expectation, uid, path, method, reqResource) {
  const request = {auth: auth(uid), path: B + path, method, time: T};
  if (reqResource) request.resource = reqResource;
  const c = {expectation, request, functionMocks: mocks};
  if (!["create", "list"].includes(method)) c.resource = res;
  // TAS-481: a create of a new object has resource == null in the real
  // service (feedback_screenshots relies on it); the API needs it explicit.
  if (method === "create") c.resource = null;
  cases.push({label, c});
}

const folders = {
  "delegate_documents/dlgA": ["dlgA", "caA", "sa"],
  "organizations/o1/companies/coA/delegates/dlgA": ["dlgA", "caA", "sa"],
  "organizations/o1/companies/coA/documents": ["caA", "sa"],
  "companies/coA": ["caA", "sa"],
  "delegate_subscription_receipts/dlgA": ["dlgA", "caA", "sa"],
  "staging/requests/dlgA": ["dlgA", "caA", "sa"],
};
for (const [folder, allowed] of Object.entries(folders)) {
  for (const uid of Object.keys(users)) {
    const exp = allowed.includes(uid) ? "ALLOW" : "DENY";
    for (const method of ["get", "list", "delete", "create"]) {
      const p = method === "list" ? folder : `${folder}/x.png`;
      // TAS-481: company documents are deleted by the Admin SDK; only the
      // global roles keep a client delete (web organization deletion).
      const e = method === "delete" && folder.endsWith("/documents") && uid !== "sa" ? "DENY" : exp;
      add(`${method} ${uid} ${p}`, e, uid, p, method, method === "create" ? res : null);
    }
  }
}
// TAS-481: overwriting an existing company document is a create with a
// resource; it is denied for everyone, so a reviewed file cannot be swapped.
for (const uid of ["caA", "sa"]) {
  const p = "organizations/o1/companies/coA/documents/taxCard/x.png";
  add(`overwrite ${uid} ${p}`, "DENY", uid, p, "create", res);
  cases[cases.length - 1].c.resource = res;
}
// TAS-447 on the real engine: the request chain's admin reads the delegate
// photo and the receipt through the intent's read lists; another chain's
// admin does not; the lists never grant a write or a delete.
add("get oaA delegate photo (readOrganizationUIDs)", "ALLOW", "oaA", "delegate_documents/dlgA/x.png", "get");
add("get oaA receipt (requestOrganizationUIDs)", "ALLOW", "oaA", "delegate_subscription_receipts/dlgA/x.png", "get");
add("get oaB delegate photo", "DENY", "oaB", "delegate_documents/dlgA/x.png", "get");
add("get oaB receipt", "DENY", "oaB", "delegate_subscription_receipts/dlgA/x.png", "get");
add("delete oaA delegate photo", "DENY", "oaA", "delegate_documents/dlgA/x.png", "delete");
// Codex review: chain-wide marketing reads; marketing bound to another
// company in the chain does not (no copy of the delegate in coB).
add("get mkChain delegate photo", "ALLOW", "mkChain", "delegate_documents/dlgA/x.png", "get");
add("get mkOtherCo delegate photo", "DENY", "mkOtherCo", "delegate_documents/dlgA/x.png", "get");
add("get mkClaimOnly delegate photo (company from the claim)", "DENY", "mkClaimOnly", "delegate_documents/dlgA/x.png", "get");
add("create oaA delegate photo", "DENY", "oaA", "delegate_documents/dlgA/y.png", "create", res);
// Top-level listings would show every tenant's folder ids.
add("list caB delegate_documents", "DENY", "caB", "delegate_documents", "list");
add("list caA companies", "DENY", "caA", "companies", "list");
add("list sa delegate_documents", "ALLOW", "sa", "delegate_documents", "list");
// Upload caps still hold on create.
add("create dlgA svg", "DENY", "dlgA", "delegate_documents/dlgA/x.svg", "create",
  {...res, contentType: "image/svg+xml"});
add("create caA html", "DENY", "caA", "companies/coA/x.html", "create",
  {...res, contentType: "text/html"});
add("create dlgA 21MB", "DENY", "dlgA", "delegate_documents/dlgA/big.png", "create",
  {...res, size: 21 * 1024 * 1024});

(async () => {
  const token = execFileSync("gcloud", ["auth", "print-access-token"]).toString().trim();
  const r = await fetch(`https://firebaserules.googleapis.com/v1/projects/${project}:test`, {
    method: "POST",
    headers: {
      "Authorization": `Bearer ${token}`,
      "x-goog-user-project": project,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      source: {files: [{name: "storage.rules", content: src}]},
      testSuite: {testCases: cases.map((x) => x.c)},
    }),
  });
  if (!r.ok) {
    console.error(`HTTP ${r.status}: ${(await r.text()).slice(0, 1500)}`);
    process.exit(2);
  }
  const out = await r.json();
  const errors = (out.issues || []).filter((i) => i.severity === "ERROR");
  if (errors.length) {
    console.error("compile errors:", JSON.stringify(errors).slice(0, 1500));
    process.exit(2);
  }
  let fail = 0;
  (out.testResults || []).forEach((tr, i) => {
    if (tr.state !== "SUCCESS") {
      fail++;
      console.log(`FAIL ${cases[i].label} -> expected ${cases[i].c.expectation} | ` +
        (tr.debugMessages || []).join("; ").slice(0, 200));
    }
  });
  console.log(`${file} on ${project}: ${cases.length - fail}/${cases.length} as expected`);
  process.exit(fail ? 1 : 0);
})();
