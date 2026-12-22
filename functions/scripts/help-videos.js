/**
 * «شرح التطبيق» (TAS-1106): lists the guide videos, or adds / updates one.
 *
 *   node scripts/help-videos.js list --project tashil-dev
 *   node scripts/help-videos.js publish scripts/help-videos/<name>.json \
 *     [--file /path/video.mp4] [--draft] --project tashil-dev [--apply]
 *   node scripts/help-videos.js unpublish <id> --project tashil-dev [--apply]
 *
 * Dry run without --apply. The JSON holds the texts; `--file` uploads an mp4
 * to Storage (otherwise the entry needs `youtubeId`, or keeps the file it has).
 * Publishing a new video notifies its audience (onHelpVideosWritten).
 */
const {createHash, randomUUID} = require("crypto");
const {readFileSync} = require("fs");
const {parseArgs, assertTarget} = require("./p0-common");

const DOC = "system_config/help_videos";
const NEW_FOR_MS = 14 * 24 * 60 * 60 * 1000;
const TEXT_KEYS = ["title", "summary", "topic", "icon", "audience", "targetScreen"];

/** Throws on an entry the app would skip, or show broken. */
function checkEntry(e) {
  const bad = [];
  if (!/^[A-Za-z0-9_-]{1,80}$/.test(e.id || "")) bad.push("id");
  for (const k of ["title", "topic"]) if (typeof e[k] !== "string" || !e[k].trim()) bad.push(k);
  if (!["delegate", "supervisor"].includes(e.audience)) bad.push("audience");
  if (!Array.isArray(e.steps) || e.steps.some((s) => typeof s !== "string" || !s.trim())) bad.push("steps");
  if (!Number.isInteger(e.durationSec) || e.durationSec <= 0) bad.push("durationSec");
  if (!e.youtubeId && !e.videoUrl) bad.push("youtubeId or --file");
  if (bad.length) throw new Error(`Bad entry: ${bad.join(", ")}`);
}

/**
 * The list with `entry` added or updated in place. The dates are set when it
 * is first published, so correcting a text never marks it new again.
 * @param {object[]} list
 * @param {object} entry
 * @param {{status: string, now: Date, toDate: (d: Date) => unknown}} o
 */
function upsertVideo(list, entry, {status, now, toDate}) {
  const old = list.find((v) => v.id === entry.id);
  const next = {...old};
  for (const k of [...TEXT_KEYS, "steps", "durationSec", "ratio"]) {
    if (entry[k] !== undefined) next[k] = entry[k];
  }
  next.id = entry.id;
  if (entry.videoUrl) {
    next.videoUrl = entry.videoUrl;
    delete next.youtubeId;
  } else if (entry.youtubeId) {
    next.youtubeId = entry.youtubeId;
    delete next.videoUrl;
  }
  next.status = status;
  next.order = entry.order ?? old?.order ?? Math.max(0, ...list.map((v) => v.order || 0)) + 1;
  if (status === "published" && !next.publishedAt) {
    next.publishedAt = toDate(now);
    next.newUntil = toDate(new Date(now.getTime() + NEW_FOR_MS));
  }
  checkEntry(next);
  return old ? list.map((v) => (v.id === entry.id ? next : v)) : [...list, next];
}

async function upload(bucket, id, file) {
  const bytes = readFileSync(file);
  if (bytes.subarray(4, 8).toString("latin1") !== "ftyp") throw new Error("--file is not an mp4");
  const name = `help_videos/${id}-${createHash("sha256").update(bytes).digest("hex").slice(0, 8)}.mp4`;
  const object = bucket.file(name);
  const [exists] = await object.exists();
  let token = exists ? (await object.getMetadata())[0].metadata?.firebaseStorageDownloadTokens : "";
  if (!token) {
    token = randomUUID();
    await object.save(bytes, {
      resumable: false,
      contentType: "video/mp4",
      metadata: {
        cacheControl: "public, max-age=31536000",
        metadata: {firebaseStorageDownloadTokens: token},
      },
    });
  }
  return `https://firebasestorage.googleapis.com/v0/b/${bucket.name}/o/${encodeURIComponent(name)}?alt=media&token=${token}`;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const project = assertTarget(args);
  const fileAt = args.rest.indexOf("--file");
  const file = fileAt >= 0 ? args.rest.splice(fileAt, 2)[1] : "";
  const draft = args.rest.includes("--draft");
  const [command, target] = args.rest.filter((a) => a !== "--draft");

  const {initializeApp} = require("firebase-admin/app");
  const {getFirestore, Timestamp} = require("firebase-admin/firestore");
  const {getStorage} = require("firebase-admin/storage");
  initializeApp({projectId: project, storageBucket: `${project}.firebasestorage.app`});
  const ref = getFirestore().doc(DOC);
  const read = (snap) => snap.data()?.videos || [];

  if (command === "list") {
    for (const v of read(await ref.get())) {
      console.log([v.order, v.id, v.audience, v.status, v.youtubeId ? "youtube" : "storage", v.title].join(" | "));
    }
    return;
  }
  let change;
  if (command === "publish" && target) {
    const entry = JSON.parse(readFileSync(target, "utf8"));
    if (file) entry.videoUrl = args.apply ? await upload(getStorage().bucket(), entry.id, file) : "(uploaded on --apply)";
    const o = {status: draft ? "draft" : "published", now: new Date(), toDate: (d) => Timestamp.fromDate(d)};
    change = (list) => upsertVideo(list, entry, o);
  } else if (command === "unpublish" && target) {
    change = (list) => {
      if (!list.some((v) => v.id === target)) throw new Error(`No video "${target}"`);
      return list.map((v) => (v.id === target ? {...v, status: "draft"} : v));
    };
  } else {
    throw new Error("Use: list | publish <file.json> [--file x.mp4] [--draft] | unpublish <id>");
  }
  const next = await getFirestore().runTransaction(async (tx) => {
    const list = change(read(await tx.get(ref)));
    if (args.apply) tx.set(ref, {videos: list, updatedAt: Timestamp.now()}, {merge: true});
    return list;
  });
  console.log(`${args.apply ? "written" : "dry run"} on ${project}: ${next.map((v) => `${v.id} (${v.status})`).join(", ")}`);
}

if (require.main === module) {
  main().catch((e) => {
    console.error(e.message);
    process.exit(1);
  });
}
module.exports = {upsertVideo};
