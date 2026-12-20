// TAS-1039: fix a delegate mobile number the TAS-817 web rule refuses.
// Pure logic, the production guard, and dry-run/apply on an in-memory store.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const os = require("os");
const path = require("path");
const s = require("../scripts/tas1039-fix-delegate-phone");

/** Minimal in-memory Firestore: collectionGroup scan/where, doc get, batch. */
function fakeDb(initial) {
  const docs = new Map(Object.entries(initial));
  let auto = 0;
  const snapOf = (p) => ({
    id: p.split("/").pop(), exists: docs.has(p), data: () => (docs.has(p) ? {...docs.get(p)} : undefined),
    ref: {path: p},
  });
  const group = (name, filter) => {
    const make = (opts) => ({
      orderBy: () => make(opts),
      limit: (n) => make({...opts, limit: n}),
      startAfter: (d) => make({...opts, after: d.ref.path}),
      where: (f, op, v) => make({...opts, where: [f, v]}),
      get: async () => {
        let list = [...docs.keys()].filter((p) => {
          const parts = p.split("/");
          return parts.length % 2 === 0 && parts[parts.length - 2] === name;
        }).sort();
        if (opts.where) list = list.filter((p) => docs.get(p)[opts.where[0]] === opts.where[1]);
        if (opts.after) list = list.filter((p) => p > opts.after);
        if (opts.limit) list = list.slice(0, opts.limit);
        const out = list.map(snapOf);
        return {docs: out, size: out.length};
      },
    });
    return make(filter || {});
  };
  const writes = [];
  return {
    docs, writes,
    collectionGroup: (n) => group(n),
    doc: (p) => ({path: p, get: async () => snapOf(p)}),
    collection: (c) => ({doc: (id) => {
      const p = `${c}/${id || `auto${++auto}`}`;
      return {path: p, get: async () => snapOf(p)};
    }}),
    batch: () => {
      const ops = [];
      return {
        update: (ref, v) => ops.push(["update", ref.path, v]),
        set: (ref, v) => ops.push(["set", ref.path, v]),
        commit: async () => {
          for (const [kind, p, v] of ops) {
            if (kind === "update" && !docs.has(p)) throw new Error(`no doc ${p}`);
            docs.set(p, {...(docs.get(p) || {}), ...v});
            writes.push([kind, p]);
          }
        },
      };
    },
  };
}
const FV = {serverTimestamp: () => "TS"};
const P = (o, c, id) => `organizations/${o}/companies/${c}/delegates/${id}`;

test("mobile rule matches TAS-817 (Egyptian 01[0125], Emirati 05)", () => {
  assert.ok(s.isValidMobile("01012345678"));
  assert.ok(s.isValidMobile("0155 123 4567"));
  assert.ok(s.isValidMobile("٠١٠١٢٣٤٥٦٧٨"));
  assert.ok(s.isValidMobile("0501234567"));
  assert.ok(!s.isValidMobile("1012345678")); // 10 digits, leading 0 missing
  assert.ok(!s.isValidMobile("0131234567"));
  assert.ok(!s.isValidMobile("013123456789"));
  assert.equal(s.classifyMobile({phoneNumber: ""}), "empty");
  assert.equal(s.classifyMobile({}), "empty");
  assert.equal(s.classifyMobile({phoneNumber: "1012345678"}), "refused");
  assert.equal(s.mobileShape("1012345678"), "9999999999");
  assert.equal(s.maskMobile("01012345678"), "0101****678");
});

test("production needs the allow flag; apply needs path, valid phone and rollback", () => {
  assert.throws(() => s.parseArgs(["--project", "practice-firebase-72df1"]), /Refusing project/);
  const prod = s.parseArgs(["--project", "practice-firebase-72df1", "--allow-prod-project=practice-firebase-72df1"]);
  assert.equal(prod.isProd, true);
  assert.equal(prod.apply, false);
  assert.throws(() => s.parseArgs([]), /--project is required/);
  assert.throws(() => s.parseArgs(["--project", "tashil-dev", "--path", P("o", "c", "d")]), /only for --apply/);
  assert.throws(() => s.parseArgs(["--project", "tashil-dev", "--apply"]), /--path/);
  assert.throws(() => s.parseArgs(["--project", "tashil-dev", "--apply", "--path", P("o", "c", "d"),
    "--phone", "1012345678", "--rollback", "/tmp/x"]), /--phone/);
  assert.throws(() => s.parseArgs(["--project", "tashil-dev", "--apply", "--path", P("o", "c", "d"),
    "--phone", "01012345678"]), /--rollback/);
  assert.throws(() => s.parseArgs(["--project", "tashil-dev", "--apply", "--path", "users/d",
    "--phone", "01012345678", "--rollback", "/tmp/x"]), /--path/);
  const ok = s.parseArgs(["--project", "tashil-dev", "--apply", "--path", P("o", "c", "d"),
    "--phone", "0101 234 5678", "--rollback", "/tmp/x"]);
  assert.equal(ok.phone, "01012345678");
});

test("dry-run scan counts refused numbers, pages, skips non-nested copies, writes nothing", async () => {
  const db = fakeDb({
    [P("o1", "c1", "a")]: {phoneNumber: "01012345678"},
    [P("o1", "c1", "b")]: {phoneNumber: "1012345678"},
    [P("o1", "c1", "e")]: {phoneNumber: ""},
    [P("o2", "c1", "b")]: {phoneNumber: "1012345678", uid: "b"},
    "companies/c1/delegates/x": {phoneNumber: "1"},
  });
  const r = await s.scanRefused(db, {pageSize: 2});
  assert.equal(r.total, 4);
  assert.equal(r.valid, 1);
  assert.equal(r.empty, 1);
  assert.deepEqual(r.refused.map((x) => x.path), [P("o1", "c1", "b"), P("o2", "c1", "b")]);
  assert.equal(r.refused[0].shape, "9999999999");
  assert.equal(db.writes.length, 0);
});

test("copiesToFix keeps only the same delegate still holding the same old number", () => {
  const copies = [
    {path: P("o1", "c1", "b"), id: "b", data: {phoneNumber: "1012345678"}},
    {path: P("o2", "c1", "b"), id: "b", data: {phoneNumber: "1012345678", uid: "b"}},
    {path: P("o3", "c2", "z"), id: "z", data: {phoneNumber: "1012345678", uid: "b"}},
    {path: P("o4", "c3", "b"), id: "b", data: {phoneNumber: "01099999999"}}, // already fixed / other person
    {path: P("o5", "c3", "q"), id: "q", data: {phoneNumber: "1012345678"}}, // other delegate, same number
  ];
  assert.deepEqual(s.copiesToFix(copies, {id: "b", uid: "b", oldPhone: "1012345678"}),
      [P("o1", "c1", "b"), P("o2", "c1", "b"), P("o3", "c2", "z")]);
});

test("apply fixes the delegate's copies + users doc, writes audit and rollback, refuses re-run", async () => {
  const db = fakeDb({
    [P("o1", "c1", "b")]: {phoneNumber: "1012345678", phone: "1012345678", fullName: "x"},
    [P("o2", "c1", "b")]: {phoneNumber: "1012345678", uid: "b"},
    [P("o5", "c3", "q")]: {phoneNumber: "1012345678"},
    "users/b": {phoneNumber: "1012345678"},
  });
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "tas1039-"));
  const rb = path.join(dir, "rb.json");
  const res = await s.applyFix(db, FV, {path: P("o1", "c1", "b"), phone: "01012345678", rollback: rb});
  assert.deepEqual(res.paths.sort(), [P("o1", "c1", "b"), P("o2", "c1", "b")].sort());
  assert.equal(res.userUpdated, true);
  assert.equal(db.docs.get(P("o1", "c1", "b")).phoneNumber, "01012345678");
  assert.equal(db.docs.get(P("o1", "c1", "b")).phone, "01012345678");
  assert.equal(db.docs.get(P("o2", "c1", "b")).phoneNumber, "01012345678");
  assert.equal(db.docs.get(P("o2", "c1", "b")).phone, undefined);
  assert.equal(db.docs.get(P("o5", "c3", "q")).phoneNumber, "1012345678");
  assert.equal(db.docs.get("users/b").phoneNumber, "01012345678");
  const audit = [...db.docs.entries()].find(([p]) => p.startsWith("delegate_profile_audit_logs/"))[1];
  assert.equal(audit.newPhoneMasked, "0101****678");
  assert.ok(!JSON.stringify(audit).includes("1012345678"));
  const saved = JSON.parse(fs.readFileSync(rb, "utf8"));
  assert.equal(saved.copies.length, 2);
  assert.equal(saved.user.phoneNumber, "1012345678");
  await assert.rejects(
      s.applyFix(db, FV, {path: P("o1", "c1", "b"), phone: "01012345678", rollback: path.join(dir, "rb2.json")}),
      /not refused/);
  await assert.rejects(
      s.applyFix(db, FV, {path: P("o9", "c1", "nope"), phone: "01012345678", rollback: path.join(dir, "rb3.json")}),
      /does not exist/);
});
