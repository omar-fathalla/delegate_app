/**
 * TAS-455 / TAS-460: static guard on storage.rules.
 *
 * The real Storage rules engine has no `request.resource` on get / list
 * (evaluation error "Property resource is undefined on object"), so any read
 * rule that touches it denies every caller. The emulator passes null there,
 * so emulator suites cannot catch it. This test parses every `allow` and
 * fails when a rule that covers read / get / list / delete / write uses
 * `uploadOk(` or `request.resource`. Only `create` and `update` may.
 */
"use strict";
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {readFileSync} = require("fs");
const {resolve} = require("path");

const src = readFileSync(resolve(__dirname, "../../storage.rules"), "utf8")
  .replace(/\/\/[^\n]*/g, "");

function allowStatements() {
  const out = [];
  const re = /allow\s+([a-z,\s]+?)\s*:\s*if\b([\s\S]*?);/g;
  let m;
  while ((m = re.exec(src)) !== null) {
    const ops = m[1].split(",").map((s) => s.trim()).filter(Boolean);
    const line = src.slice(0, m.index).split("\n").length;
    out.push({ops, body: m[2], line});
  }
  return out;
}

test("storage.rules has allow statements to check", () => {
  assert.ok(allowStatements().length > 20);
});

test("uploadOk / request.resource only in create, update rules", () => {
  const bad = allowStatements().filter(({ops, body}) =>
    /uploadOk\(|request\.resource\b/.test(body)
    && ops.some((o) => o !== "create" && o !== "update"));
  assert.deepEqual(
    bad.map(({ops, line}) => `line ${line}: allow ${ops.join(", ")}`),
    [],
    "a read/delete/write rule uses request.resource; split it into " +
      "`allow read, delete` and `allow create, update`",
  );
});

// TAS-522: company documents/ is read-only for every client (the commercial
// register / tax card are no longer asked for, and the old files are kept),
// so this match reads everywhere but deletes outside documents/ only. That
// needs two rules: request.method is not usable here (the emulator denies the
// read with it). The test below checks the documents/ exclusion itself.
const SPLIT_READ_DELETE = {
  "/organizations/{orgId}/companies/{compId}/{segment}/{rest=**}": "documents",
  // TAS-883: the chain admin reads web ID docs of its own chain but never deletes.
  "/organizations/{orgId}/companies/{compId}/delegates/{delegateUid}/{allPaths=**}": "chain admin read only",
};

test("every path that had a read, write + uploadOk still reads and deletes", () => {
  // Each of these matches must keep a read and a delete rule after the split.
  const paths = [
    "/organizations/{orgId}/companies/{compId}/delegates/{delegateUid}/{allPaths=**}",
    "/organizations/{orgId}/companies/{compId}/{segment}/{rest=**}",
    "/organizations/{orgId}/{segment}/{rest=**}",
    "/companies/{compId}/{allPaths=**}",
    "/companies/{fileName}",
    "/delegates/{delegateId}/{allPaths=**}",
    "/delegate_documents/{delegateUid}/{allPaths=**}",
    "/delegate_subscription_receipts/{requestId}/{allPaths=**}",
    "/staging/requests/{requestId}/{allPaths=**}",
    "/staging/{segment}/{rest=**}",
    "/guide-videos/{fileName}",
  ];
  for (const p of paths) {
    const i = src.indexOf(`match ${p} {`);
    assert.ok(i >= 0, `missing match ${p}`);
    const block = src.slice(i, src.indexOf("\n    }", i));
    if (p in SPLIT_READ_DELETE) {
      // Read and delete are two rules on purpose here (see SPLIT_READ_DELETE).
      assert.match(block, /allow read: if/, `${p} lost its read rule`);
      assert.match(block, /allow delete: if/, `${p} lost its delete rule`);
    } else {
      assert.match(block, /allow (read|get), delete: if/, `${p} lost its read/delete rule`);
    }
    assert.match(block, /allow create, update: if[\s\S]*uploadOk\(/, `${p} lost its upload caps`);
  }
});

test("TAS-522: company documents/ stays readable but has no client delete or upload", () => {
  const p = "/organizations/{orgId}/companies/{compId}/{segment}/{rest=**}";
  const i = src.indexOf(`match ${p} {`);
  const block = src.slice(i, src.indexOf("\n    }", i));
  const rule = (op) => (block.match(new RegExp(`allow ${op}: if([\\s\\S]*?);`)) || [])[1] || "";
  assert.doesNotMatch(rule("read"), /segment != 'documents'/, "documents/ must stay readable");
  assert.match(rule("delete"), /segment != 'documents'/, "documents/ must have no client delete");
  assert.match(rule("create, update"), /segment != 'documents'/, "documents/ must have no client upload");
});
