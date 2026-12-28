/**
 * TAS-369: a delegate writes captured photos for itself only, and a late
 * upload is accepted until 48 h after the permission's last day. Fake data.
 *
 * npm run test:rules:tas369-photos
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {doc, setDoc, getDoc, GeoPoint, Timestamp, serverTimestamp} = require("firebase/firestore");

const ORG = "seed-fake-tas369-org";
const CO = "seed-fake-tas369-co";
const H = 3600 * 1000;
const perm = (id) => `organizations/${ORG}/companies/${CO}/photo_permissions/${id}`;
let env;
// TAS-555: a permission whose last day ended 30 h ago, with a known end.
let boundaryEnd;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas369",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const now = Date.now();
    // endDate is the permission's last day (inclusive).
    await setDoc(doc(db, perm("active")), {status: "approved", startDate: Timestamp.fromMillis(now - 48 * H),
      endDate: Timestamp.fromMillis(now + 24 * H)});
    await setDoc(doc(db, perm("ended-1d")), {status: "approved", startDate: Timestamp.fromMillis(now - 96 * H),
      endDate: Timestamp.fromMillis(now - 30 * H)});
    await setDoc(doc(db, perm("ended-5d")), {status: "approved", startDate: Timestamp.fromMillis(now - 200 * H),
      endDate: Timestamp.fromMillis(now - 120 * H)});
    await setDoc(doc(db, perm("no-dates")), {status: "approved"});
    boundaryEnd = now - 30 * H;
    await setDoc(doc(db, perm("boundary")), {status: "approved", startDate: Timestamp.fromMillis(now - 96 * H),
      endDate: Timestamp.fromMillis(boundaryEnd)});
  });
});

after(async () => env && env.cleanup());

const asDel = (uid) => env.authenticatedContext(uid, {role: "delegate", orgId: ORG, companyId: CO, delegateId: uid})
  .firestore();
const photo = (p, id, extra = {}) => doc(asDel("del-1"), `${perm(p)}/captured_photos/${id}`);
const data = (extra = {}) => ({delegateUID: "del-1", companyUID: CO, organizationUID: ORG,
  capturedAt: serverTimestamp(), ...extra});

describe("captured_photos create (TAS-369)", () => {
  test("own photo on an active permission", async () => {
    await assertSucceeds(setDoc(photo("active", "p1"), data({deviceCapturedAt: Timestamp.now()})));
  });
  // TAS-1149: the position's details; a photo with no `location` is p1 above.
  test("own photo with its position, altitude, accuracy and mock flag", async () => {
    await assertSucceeds(setDoc(photo("active", "p1-geo"), data({location: new GeoPoint(30, 31), altitude: 20,
      locationAccuracy: 8, locationMocked: true})));
  });
  test("a photo under a colleague's name is refused", async () => {
    await assertFails(setDoc(photo("active", "p2"), data({delegateUID: "del-2"})));
  });
  test("late upload within 48 h after the last day, taken during the permission", async () => {
    const shot = Timestamp.fromMillis(Date.now() - 32 * H);
    await assertSucceeds(setDoc(photo("ended-1d", "p3"), data({deviceCapturedAt: shot})));
  });
  test("late upload with a capture time after the permission is refused", async () => {
    await assertFails(setDoc(photo("ended-1d", "p4"), data({deviceCapturedAt: Timestamp.now()})));
  });
  test("upload more than 48 h after the last day is refused", async () => {
    await assertFails(setDoc(photo("ended-5d", "p5"), data({deviceCapturedAt: Timestamp.fromMillis(Date.now() - 130 * H)})));
  });
  // TAS-537: the app now sends the capture time, so a photo taken on the last
  // day and synced 30 h after it (inside the 48 h grace) passes.
  // TAS-555: the capture-time limit itself (end + 24 h), and an explicit null.
  test("capture time exactly end + 24 h passes", async () => {
    const shot = Timestamp.fromMillis(boundaryEnd + 24 * H);
    await assertSucceeds(setDoc(photo("boundary", "p8"), data({deviceCapturedAt: shot})));
  });
  test("capture time end + 24 h + 1 s is refused", async () => {
    const shot = Timestamp.fromMillis(boundaryEnd + 24 * H + 1000);
    await assertFails(setDoc(photo("boundary", "p8b"), data({deviceCapturedAt: shot})));
  });
  test("explicit deviceCapturedAt: null passes like an old client", async () => {
    await assertSucceeds(setDoc(photo("boundary", "p8c"), data({deviceCapturedAt: null})));
    await assertSucceeds(setDoc(photo("active", "p8d"), data({deviceCapturedAt: null})));
  });
  test("deviceCapturedAt that is not a timestamp is refused", async () => {
    await assertFails(setDoc(photo("active", "p9"), data({deviceCapturedAt: "x"})));
    await assertFails(setDoc(photo("active", "p10"), data({deviceCapturedAt: 123})));
    await assertFails(setDoc(photo("no-dates", "p11"), data({deviceCapturedAt: "x"})));
  });
  test("old permission without dates and an old client without deviceCapturedAt still pass", async () => {
    await assertSucceeds(setDoc(photo("no-dates", "p6"), data()));
    await assertSucceeds(setDoc(photo("active", "p7"), data()));
  });
});

// TAS-554: the app writes each photo under one fixed id. A retry's write is
// refused (no update), and the app then reads the doc to see it already
// exists: that read must fail before the create and pass after it.
describe("captured_photos fixed id retry (TAS-554)", () => {
  const id = "0b9f3c2e-6a1d-4e7b-9c3f-2a5d8e1f4b60";
  const fields = () => data({deviceCapturedAt: Timestamp.now(),
    photoPath: `organizations/${ORG}/companies/${CO}/permissions/active/photo_del-1_${id}.jpg`});
  test("reading the doc before it exists is refused for the delegate", async () => {
    await assertFails(getDoc(photo("active", id)));
  });
  test("first write passes, a second write on the same id is refused", async () => {
    await assertSucceeds(setDoc(photo("active", id), fields()));
    await assertFails(setDoc(photo("active", id), fields()));
  });
  test("after the create the delegate reads its own doc", async () => {
    const snap = await assertSucceeds(getDoc(photo("active", id)));
    if (snap.data().delegateUID !== "del-1") throw new Error("wrong owner");
  });
  test("a colleague cannot write under that id either", async () => {
    const other = doc(asDel("del-2"), `${perm("active")}/captured_photos/${id}`);
    await assertFails(setDoc(other, {...fields(), delegateUID: "del-2"}));
  });
});

// TAS-556: the app now always writes timeTrusted (true or false) next to
// deviceCapturedAt. The rules need no change: the create passes with it, and
// the doc still cannot be updated (e.g. to flip the flag later).
describe("captured_photos timeTrusted (TAS-556)", () => {
  test("create with timeTrusted true or false passes", async () => {
    await assertSucceeds(setDoc(photo("active", "t1"), data({deviceCapturedAt: Timestamp.now(), timeTrusted: true})));
    await assertSucceeds(setDoc(photo("active", "t2"), data({deviceCapturedAt: Timestamp.now(), timeTrusted: false})));
  });
  test("late upload with timeTrusted false inside the grace passes", async () => {
    const shot = Timestamp.fromMillis(Date.now() - 32 * H);
    await assertSucceeds(setDoc(photo("ended-1d", "t3"), data({deviceCapturedAt: shot, timeTrusted: false})));
  });
  test("flipping timeTrusted after the create is refused", async () => {
    await assertSucceeds(setDoc(photo("active", "t4"), data({deviceCapturedAt: Timestamp.now(), timeTrusted: false})));
    await assertFails(setDoc(photo("active", "t4"), data({deviceCapturedAt: Timestamp.now(), timeTrusted: true})));
  });
});
