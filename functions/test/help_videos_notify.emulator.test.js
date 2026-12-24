/**
 * Emulator test (TAS-1106): a published guide video writes one notification
 * and pushes once; the same event again does neither.
 *
 *   npm run test:rules:tas1106-help-videos
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

test("announced once; a failed push keeps the notification", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas1106"});
  const {announceHelpVideos} = require("../lib/help_videos_notify");
  const db = getFirestore();
  const after = {videos: [{id: "tas1106-a", title: "فيديو", audience: "delegate", status: "published"}]};
  const sent = [];
  // Both documents are there before the first push: a run stopped while
  // pushing never leaves the supervisors' copy behind.
  const send = async (m) => {
    const id = `help_video_${m.data.videoId}`;
    if (m.topic === "help_videos_delegate") {
      assert.ok((await db.doc(`notifications/${id}:supervisor`).get()).exists);
      pushedAfterBoth = true;
    }
    sent.push(m);
  };
  let pushedAfterBoth = false;

  assert.deepEqual(await announceHelpVideos(db, send, undefined, after), ["help_video_tas1106-a", "help_video_tas1106-a:supervisor"]);
  assert.deepEqual(await announceHelpVideos(db, send, undefined, after), [], "retry");
  assert.deepEqual(sent.map((m) => m.topic), ["help_videos_delegate", "help_videos_supervisor"]);
  assert.ok(pushedAfterBoth);
  const doc = (await db.doc("notifications/help_video_tas1106-a").get()).data();
  assert.equal(doc.delegateUid, "delegates");
  assert.ok(doc.createdAt);
  const copy = (await db.doc("notifications/help_video_tas1106-a:supervisor").get()).data();
  assert.equal(copy.delegateUid, "supervisor");
  assert.equal(copy.type, "help_video");

  // Announced to the delegates before supervisors were told: published again
  // is still silent for both.
  await db.doc("notifications/help_video_tas1106-old").create({delegateUid: "delegates"});
  const old = {videos: [{id: "tas1106-old", title: "فيديو", audience: "delegate", status: "published"}]};
  assert.deepEqual(await announceHelpVideos(db, send, undefined, old), []);

  const b = {videos: [{id: "tas1106-b", title: "فيديو", audience: "supervisor", status: "published"}]};
  const fail = async () => { throw new Error("offline"); };
  assert.deepEqual(await announceHelpVideos(db, fail, undefined, b), ["help_video_tas1106-b"]);
});
