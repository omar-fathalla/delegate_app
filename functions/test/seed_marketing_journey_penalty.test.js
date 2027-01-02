// TAS-1203: the marketing journey finds its seeded penalty in a list sorted
// newest first that grows with every run, so the seed must date it "now".
// Runs the real script against an in-memory Firestore (no network).
const {test} = require("node:test");
const assert = require("node:assert/strict");
const Module = require("node:module");

test("the seeded journey penalty is dated at the time of the run", async () => {
  const written = new Map();
  const ref = (path) => ({
    get: async () => ({exists: true, data: () => ({}), docs: []}),
    set: async (data) => void written.set(path, data),
    update: async () => {},
  });
  const db = {
    doc: ref,
    collection: (path) => ({
      doc: (id) => ref(`${path}/${id}`),
      limit: () => ({get: async () => ({docs: []})}),
    }),
  };
  const fakes = {
    "firebase-admin/app": {initializeApp: () => {}},
    "firebase-admin/firestore": {
      getFirestore: () => db,
      GeoPoint: class {},
      Timestamp: {fromDate: (d) => d.getTime()},
    },
  };
  const script = require.resolve("../scripts/seed-marketing-journey-data.js");
  const load = Module._load;
  const argv = process.argv;
  const startedAt = Date.now();
  try {
    Module._load = (id, ...rest) => fakes[id] ?? load(id, ...rest);
    process.argv = [argv[0], script, "--project", "tashil-dev", "--apply"];
    delete require.cache[script];
    require(script);
    const last = "notifications/seed-fake-tas393-notif-2";
    for (let i = 0; i < 200 && !written.has(last); i++) {
      await new Promise((r) => setImmediate(r));
    }
  } finally {
    Module._load = load;
    process.argv = argv;
  }
  const penalty = written.get("penalties/seed-fake-tas393-pen-1");
  assert.ok(penalty, "the seed wrote the journey penalty");
  for (const field of ["createdAt", "issuedAt", "updatedAt"]) {
    assert.ok(penalty[field] >= startedAt, `${field} is not older than the run`);
    assert.ok(penalty[field] <= Date.now(), `${field} is not in the future`);
  }
});
