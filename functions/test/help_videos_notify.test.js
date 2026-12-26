/** TAS-1106: which guide videos are announced, to whom, and where a tap goes. */
const test = require("node:test");
const assert = require("node:assert/strict");
const {helpVideoNotifications} = require("../lib/help_videos_notify_logic");

const video = (id, over = {}) => ({id, title: `فيديو ${id}`, audience: "delegate", status: "published", ...over});
const doc = (...videos) => ({videos});

test("a new published video is announced once, to its audience", () => {
  const [n, ...rest] = helpVideoNotifications(doc(video("a")), doc(video("a"), video("b", {audience: "supervisor"})));
  assert.equal(rest.length, 0);
  assert.equal(n.id, "help_video_b");
  assert.equal(n.topic, "help_videos_supervisor");
  assert.equal(n.doc.delegateUid, "supervisor");
  assert.equal(n.doc.body, "فيديو b");
  assert.deepEqual(n.data, {type: "help_video", videoId: "b"});
});

test("the first write of the document announces both audiences", () => {
  const out = helpVideoNotifications(undefined, doc(video("a"), video("b", {audience: "supervisor"})));
  assert.deepEqual(out.map((n) => [n.id, n.doc.delegateUid]), [
    ["help_video_a", "delegates"], ["help_video_a:supervisor", "supervisor"], ["help_video_b", "supervisor"],
  ]);
});

test("a delegate video is announced to the supervisors too, as the delegates' video", () => {
  const [own, copy, ...rest] = helpVideoNotifications(doc(), doc(video("a")));
  assert.equal(rest.length, 0);
  assert.equal(own.topic, "help_videos_delegate");
  assert.equal(copy.topic, "help_videos_supervisor");
  assert.equal(copy.onlyWith, own.id);
  assert.match(copy.doc.title, /للمندوب/);
  assert.equal(copy.doc.body, "فيديو a");
  assert.deepEqual(copy.data, {type: "help_video", videoId: "a"});
});

test("a draft is silent, and announced when it is published", () => {
  const draft = doc(video("a", {status: "draft"}));
  assert.deepEqual(helpVideoNotifications(undefined, draft), []);
  assert.equal(helpVideoNotifications(draft, doc(video("a")))[0].id, "help_video_a");
});

test("editing, reordering, unpublishing and deleting announce nothing", () => {
  const before = doc(video("a"), video("b"));
  assert.deepEqual(helpVideoNotifications(before, doc(video("b"), video("a", {title: "عنوان جديد"}))), []);
  assert.deepEqual(helpVideoNotifications(before, doc(video("a", {status: "draft"}))), []);
  assert.deepEqual(helpVideoNotifications(before, undefined), []);
});

test("several for one audience: one notification that opens the page", () => {
  const out = helpVideoNotifications(doc(), doc(video("b"), video("a")));
  assert.deepEqual(out.map((n) => n.id), ["help_videos_delegate_a_b", "help_videos_delegate_a_b:supervisor"]);
  assert.deepEqual(out[0].data, {type: "help_video"});
  assert.equal("videoId" in out[0].doc, false);
});

test("malformed entries are skipped", () => {
  const bad = [null, "x", {}, video("a/b"), video("c", {audience: "all"}), video("d", {title: " "}), video(5)];
  assert.deepEqual(helpVideoNotifications(undefined, {videos: bad}), []);
  assert.deepEqual(helpVideoNotifications(undefined, {videos: "x"}), []);
});
