// TAS-1090: new app versions save a Firebase Installation ID (`fid`) in their
// device doc; old versions keep `token`. Functions send each with its own
// field and prune a dead FID like a dead token. TAS-1097: one firebase-admin 14
// messaging sends both (no side-by-side firebase-admin-14). In-memory
// Firestore, fake messaging, plus the real firebase-admin 14 multicast split.
const test = require("node:test");
const assert = require("node:assert/strict");
const {MemoryFirestore} = require("./helpers/memory_firestore");
const C = require("../lib/fcm_token_cleanup");

const deadFid = Object.assign(new Error("gone"), {code: "messaging/installation-id-not-registered"});
const exists = async (db, p) => (await db.doc(p).get()).exists;
async function seed(db, docs) {
  for (const [p, data] of Object.entries(docs)) await db.doc(p).set(data);
}
const payload = {notification: {title: "t", body: "b"}, data: {type: "x"}};

function fakeMessaging({fidFails = new Set(), tokenFails = new Set()} = {}) {
  const sent = [];
  const answer = (target, fails, err) => fails.has(target) ?
    {success: false, error: err} : {success: true, messageId: "m"};
  const deadToken = {code: "messaging/registration-token-not-registered"};
  // Same contract as firebase-admin 14: send() takes token or fid;
  // sendEachForMulticast answers tokens first, then fids.
  return {
    sent,
    send: async (m) => {
      sent.push({via: "send", ...m});
      if (m.fid !== undefined && fidFails.has(m.fid)) throw deadFid;
      if (m.token !== undefined && tokenFails.has(m.token)) throw Object.assign(new Error("dead"), deadToken);
      return "m";
    },
    sendEachForMulticast: async (m) => {
      sent.push({via: "multi", ...m});
      return {responses: [
        ...(m.tokens || []).map((t) => answer(t, tokenFails, deadToken)),
        ...(m.fids || []).map((f) => answer(f, fidFails, deadFid)),
      ]};
    },
  };
}

test("isDeadTokenError counts a dead FID", () => {
  assert.equal(C.isDeadTokenError(deadFid), true);
});

test("tokensForUser reads fid and token device docs and the legacy token", async () => {
  const db = new MemoryFirestore();
  await seed(db, {
    "fcm_tokens/u1": {token: "t-old-phone"},
    "fcm_tokens/u1/devices/new": {fid: "fid-new", platform: "android"},
    "fcm_tokens/u1/devices/old": {token: "t-old-phone", platform: "ios"},
  });
  const t = await C.tokensForUser(db, "u1");
  const byKind = Object.fromEntries(t.map((x) => [`${x.kind}:${x.token}`, x.refs.map((r) => r.path).sort()]));
  assert.deepEqual(byKind, {
    "fid:fid-new": ["fcm_tokens/u1/devices/new"],
    "token:t-old-phone": ["fcm_tokens/u1", "fcm_tokens/u1/devices/old"],
  });
});

test("a token and a FID with the same text are two targets", async () => {
  const db = new MemoryFirestore();
  await seed(db, {
    "fcm_tokens/u1/devices/a": {fid: "same"},
    "fcm_tokens/u2/devices/b": {token: "same"},
  });
  const t = await C.tokensForUsers(db, ["u1", "u2"]);
  assert.deepEqual(t.map((x) => `${x.kind}:${x.token}`).sort(), ["fid:same", "token:same"]);
});

test("one FID device: sent with message.fid", async () => {
  const db = new MemoryFirestore();
  await seed(db, {"fcm_tokens/u1/devices/a": {fid: "fid-a"}});
  const m = fakeMessaging();
  const n = await C.sendToUserTokens(db, m, await C.tokensForUser(db, "u1"), payload);
  assert.equal(n, 1);
  assert.deepEqual(m.sent, [{via: "send", ...payload, fid: "fid-a"}]);
});

test("one dead FID is pruned from its device doc only", async () => {
  const db = new MemoryFirestore();
  await seed(db, {
    "fcm_tokens/u1": {token: "t-other"},
    "fcm_tokens/u1/devices/a": {fid: "fid-a"},
  });
  const m = fakeMessaging({fidFails: new Set(["fid-a"])});
  const targets = (await C.tokensForUser(db, "u1")).filter((t) => t.kind === "fid");
  assert.equal(await C.sendToUserTokens(db, m, targets, payload), 0);
  assert.equal(await exists(db, "fcm_tokens/u1/devices/a"), false);
  assert.equal(await exists(db, "fcm_tokens/u1"), true);
});

test("a FID that changed since the read is not pruned", async () => {
  const db = new MemoryFirestore();
  await seed(db, {"fcm_tokens/u1/devices/a": {fid: "fid-a"}});
  const targets = await C.tokensForUser(db, "u1");
  await db.doc("fcm_tokens/u1/devices/a").set({fid: "fid-a2"});
  await C.sendToUserTokens(db, fakeMessaging({fidFails: new Set(["fid-a"])}), targets, payload);
  assert.equal((await db.doc("fcm_tokens/u1/devices/a").get()).get("fid"), "fid-a2");
});

test("mixed devices: one multicast with tokens and fids, dead ones pruned", async () => {
  const db = new MemoryFirestore();
  await seed(db, {
    "fcm_tokens/u1/devices/old": {token: "t-ok"},
    "fcm_tokens/u1/devices/olddead": {token: "t-dead"},
    "fcm_tokens/u1/devices/new": {fid: "fid-ok"},
    "fcm_tokens/u1/devices/newdead": {fid: "fid-dead"},
  });
  const m = fakeMessaging({fidFails: new Set(["fid-dead"]), tokenFails: new Set(["t-dead"])});
  const n = await C.sendToUserTokens(db, m, await C.tokensForUser(db, "u1"), payload);
  assert.equal(n, 2);
  assert.equal(m.sent.length, 1);
  assert.equal(m.sent[0].via, "multi");
  assert.deepEqual(m.sent[0].tokens.sort(), ["t-dead", "t-ok"]);
  assert.deepEqual(m.sent[0].fids.sort(), ["fid-dead", "fid-ok"]);
  assert.equal(await exists(db, "fcm_tokens/u1/devices/olddead"), false);
  assert.equal(await exists(db, "fcm_tokens/u1/devices/newdead"), false);
  assert.equal(await exists(db, "fcm_tokens/u1/devices/old"), true);
  assert.equal(await exists(db, "fcm_tokens/u1/devices/new"), true);
});

test("FIDs only: one multicast with no tokens", async () => {
  const db = new MemoryFirestore();
  await seed(db, {
    "fcm_tokens/u1/devices/a": {fid: "fid-a"},
    "fcm_tokens/u2/devices/b": {fid: "fid-b"},
  });
  const m = fakeMessaging();
  const n = await C.sendMulticastAndPrune(db, m, await C.tokensForUsers(db, ["u1", "u2"]), payload);
  assert.equal(n, 2);
  assert.deepEqual(m.sent.map((s) => s.via), ["multi"]);
  assert.deepEqual(m.sent[0].tokens, []);
  assert.deepEqual(m.sent[0].fids.sort(), ["fid-a", "fid-b"]);
});

test("another error on a FID send is rethrown, nothing pruned", async () => {
  const db = new MemoryFirestore();
  await seed(db, {"fcm_tokens/u1/devices/a": {fid: "fid-a"}});
  const m = fakeMessaging();
  m.send = async () => { throw {code: "messaging/internal-error"}; };
  await assert.rejects(C.sendToUserTokens(db, m, await C.tokensForUser(db, "u1"), payload));
  assert.equal(await exists(db, "fcm_tokens/u1/devices/a"), true);
});

test("real firebase-admin 14 splits one multicast tokens-then-fids", async () => {
  // The order sendMulticastAndPrune matches responses by comes from
  // firebase-admin itself; stub only the network call (sendEach).
  const {initializeApp} = require("firebase-admin/app");
  const {getMessaging} = require("firebase-admin/messaging");
  const app = initializeApp({projectId: "demo-tas1097"}, "tas1097-multicast");
  const messaging = getMessaging(app);
  const batches = [];
  messaging.sendEach = async (msgs) => {
    batches.push(msgs);
    return {
      successCount: 0, failureCount: msgs.length,
      responses: msgs.map((x) => (x.fid === "fid-dead" || x.token === "t-dead") ?
        {success: false, error: x.fid ? deadFid : {code: "messaging/registration-token-not-registered"}} :
        {success: true, messageId: "m"}),
    };
  };
  const db = new MemoryFirestore();
  await seed(db, {
    "fcm_tokens/u1/devices/newdead": {fid: "fid-dead"},
    "fcm_tokens/u1/devices/old": {token: "t-ok"},
    "fcm_tokens/u1/devices/new": {fid: "fid-ok"},
    "fcm_tokens/u1/devices/olddead": {token: "t-dead"},
  });
  const n = await C.sendMulticastAndPrune(db, messaging, await C.tokensForUser(db, "u1"), payload);
  assert.equal(n, 2);
  assert.equal(batches.length, 1);
  const kinds = batches[0].map((x) => (x.fid ? "fid" : "token"));
  assert.deepEqual(kinds, ["token", "token", "fid", "fid"]);
  assert.equal(await exists(db, "fcm_tokens/u1/devices/olddead"), false);
  assert.equal(await exists(db, "fcm_tokens/u1/devices/newdead"), false);
  assert.equal(await exists(db, "fcm_tokens/u1/devices/old"), true);
  assert.equal(await exists(db, "fcm_tokens/u1/devices/new"), true);
});
