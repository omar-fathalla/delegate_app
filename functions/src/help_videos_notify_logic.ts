/**
 * «New guide video» notifications (TAS-1106). `system_config/help_videos`
 * holds the whole list; a video is announced in the write that turns it
 * published, once per audience. Company supervisors see the delegates' videos
 * too, so those are announced to them as well.
 */
export type HelpAudience = "delegate" | "supervisor";

export interface HelpNotification {
  /** Deterministic: a retried event, or a video published again, is one doc. */
  id: string;
  /** FCM topic; only app versions that have the page subscribe to it. */
  topic: string;
  doc: Record<string, unknown>;
  data: Record<string, string>;
  /**
   * Written only when this one is new too: a delegate video announced before
   * is not news for the supervisors when it is hidden and published again.
   */
  onlyWith?: string;
}

interface Video {
  id: string;
  title: string;
  audience: HelpAudience;
}

/** `delegateUid` of the shared notification each audience's list reads. */
const TARGET: Record<HelpAudience, string> = {delegate: "delegates", supervisor: "supervisor"};

function publishedVideos(doc: Record<string, unknown> | undefined): Video[] {
  const raw = doc?.videos;
  if (!Array.isArray(raw)) return [];
  const out: Video[] = [];
  for (const v of raw) {
    if (!v || typeof v !== "object") continue;
    const {id, title, audience, status} = v as Record<string, unknown>;
    if (status !== "published") continue;
    if (typeof id !== "string" || !/^[A-Za-z0-9_-]{1,80}$/.test(id)) continue;
    if (typeof title !== "string" || !title.trim()) continue;
    if (audience !== "delegate" && audience !== "supervisor") continue;
    out.push({id, title: title.trim(), audience});
  }
  return out;
}

export function helpVideoNotifications(
  before: Record<string, unknown> | undefined,
  after: Record<string, unknown> | undefined,
): HelpNotification[] {
  const known = new Set(publishedVideos(before).map((v) => v.id));
  const fresh = publishedVideos(after).filter((v) => !known.has(v.id));
  const out: HelpNotification[] = [];
  for (const audience of ["delegate", "supervisor"] as const) {
    const videos = fresh.filter((v) => v.audience === audience);
    if (videos.length === 0) continue;
    const one = videos.length === 1;
    const videoId = one ? videos[0].id : "";
    const n: HelpNotification = {
      // Several at once: one notification that opens the page.
      id: one ? `help_video_${videoId}` : `help_videos_${audience}_${videos.map((v) => v.id).sort().join("_")}`.slice(0, 500),
      topic: `help_videos_${audience}`,
      doc: {
        delegateUid: TARGET[audience],
        organizationId: "",
        companyId: "",
        type: "help_video",
        title: one ? "فيديو جديد في شرح التطبيق" : "فيديوهات جديدة في شرح التطبيق",
        body: videos.map((v) => v.title).join("، "),
        ...(one ? {videoId} : {}),
        isRead: false,
      },
      data: {type: "help_video", ...(one ? {videoId} : {})},
    };
    out.push(n);
    if (audience === "delegate") {
      out.push({
        ...n,
        // ":" is not allowed in a video id, so this never meets another one.
        id: `${n.id}:supervisor`,
        topic: "help_videos_supervisor",
        doc: {
          ...n.doc,
          delegateUid: TARGET.supervisor,
          title: one ? "فيديو جديد للمندوب في شرح التطبيق" : "فيديوهات جديدة للمندوب في شرح التطبيق",
        },
        onlyWith: n.id,
      });
    }
  }
  return out;
}
