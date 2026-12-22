/** TAS-1106: scripts/help-videos.js list edits, and the entries in the repo. */
const test = require("node:test");
const assert = require("node:assert/strict");
const {readdirSync, readFileSync} = require("fs");
const {join} = require("path");
const {upsertVideo} = require("../scripts/help-videos");

const entry = (over = {}) => ({
  id: "a", title: "عنوان", topic: "المهام", audience: "delegate", steps: ["خطوة"], durationSec: 9, youtubeId: "x", ...over,
});
const at = (day, status = "published") => ({status, now: new Date(Date.UTC(2026, 11, day)), toDate: (d) => d.toISOString().slice(0, 10)});

test("a new video goes last, and is new for 14 days", () => {
  const out = upsertVideo([{...entry({id: "z"}), order: 4}], entry(), at(1));
  assert.deepEqual(out.map((v) => v.id), ["z", "a"]);
  assert.equal(out[1].order, 5);
  assert.equal(out[1].publishedAt, "2026-12-01");
  assert.equal(out[1].newUntil, "2026-12-15");
});

test("correcting a published video keeps its dates, place and file", () => {
  const first = upsertVideo([], entry({youtubeId: undefined, videoUrl: "https://f"}), at(1));
  const [v] = upsertVideo(first, entry({title: "أحسن", youtubeId: undefined}), at(9));
  assert.deepEqual([v.title, v.publishedAt, v.order, v.videoUrl], ["أحسن", "2026-12-01", 1, "https://f"]);
});

test("a draft gets its dates when it is published", () => {
  const draft = upsertVideo([], entry(), at(1, "draft"));
  assert.equal(draft[0].publishedAt, undefined);
  assert.equal(upsertVideo(draft, entry(), at(5))[0].publishedAt, "2026-12-05");
});

test("an entry the app would skip is refused", () => {
  for (const bad of [{id: "a/b"}, {title: ""}, {audience: "hr"}, {steps: "x"}, {durationSec: 0}, {youtubeId: ""}]) {
    assert.throws(() => upsertVideo([], entry(bad), at(1)), /Bad entry/);
  }
});

test("every entry in scripts/help-videos is valid", () => {
  const dir = join(__dirname, "../scripts/help-videos");
  const files = readdirSync(dir);
  assert.ok(files.length > 0);
  for (const f of files) {
    const e = JSON.parse(readFileSync(join(dir, f), "utf8"));
    assert.equal(`${e.id}.json`, f);
    upsertVideo([], {...e, videoUrl: "https://f"}, at(1));
  }
});
