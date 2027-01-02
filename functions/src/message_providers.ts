import {createHash} from "crypto";
import {existsSync, readFileSync} from "fs";
import {join} from "path";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import {PhoneChannel} from "./phone_invite_logic";

/**
 * TAS-1192: one interface for sending to a phone, over SMS or WhatsApp.
 *
 * Which provider runs is a non-secret line in functions/.env.<project>:
 *   SMS_PROVIDER=smsmisr | fake          (anything else: channel is off)
 *   WHATSAPP_PROVIDER=whatsapp_cloud | fake
 * Keys live in Secret Manager only, and are bound (messageSecrets) only when
 * the provider that needs them is on, so a project without keys still deploys.
 * The fake provider sends nothing: it writes the text to
 * `fake_outbound_messages` (closed to clients) and works only on tashil-dev
 * and the emulators.
 */
export interface PhoneMessage {
  /** E.164. */
  to: string;
  kind: "invite" | "code";
  /** Full text, used by SMS and by the fake provider. */
  text: string;
  /** WhatsApp template body values, in order (invite: company, link; code: code). */
  params: string[];
  /** Same key = same message, so a retry is not sent twice. */
  key: string;
}

export type SendFailure = "not_configured" | "rejected" | "unavailable";
export type SendResult = {ok: true; providerId: string} | {ok: false; reason: SendFailure; code: string};
export type Env = Record<string, string | undefined>;
export type Fetch = (url: string, init: RequestInit) => Promise<Response>;

const SMSMISR_SECRETS = ["SMSMISR_CLIENT_ID", "SMSMISR_API_KEY"];
const WHATSAPP_SECRETS = ["WHATSAPP_TOKEN"];
export const FAKE_MESSAGES_COLLECTION = "fake_outbound_messages";
const TIMEOUT_MS = 10_000;

export function fakeAllowed(env: Env): boolean {
  const project = env.GCLOUD_PROJECT || env.GCP_PROJECT || "";
  return project === "tashil-dev" || project.startsWith("demo-");
}

/**
 * The provider lines as a deploy must see them. While the Firebase CLI lists
 * the functions (FUNCTIONS_CONTROL_API) it does not pass the values of
 * functions/.env.<project>, so they are read from the file here; otherwise no
 * key would ever be bound. At run time process.env has them.
 */
export function providerEnv(env: Env = process.env, dir = join(__dirname, "..")): Env {
  if (env.FUNCTIONS_CONTROL_API !== "true") return env;
  const file = join(dir, `.env.${env.GCLOUD_PROJECT || ""}`);
  if (!existsSync(file)) return env;
  const out: Env = {...env};
  for (const line of readFileSync(file, "utf8").split("\n")) {
    const m = /^\s*(SMS_PROVIDER|WHATSAPP_PROVIDER)\s*=\s*"?([\w-]*)"?\s*$/.exec(line);
    if (m) out[m[1]] = m[2];
  }
  return out;
}

/** Secret names to bind on a function that sends, for this project's providers. */
export function messageSecrets(env: Env = providerEnv()): string[] {
  return [
    ...(env.SMS_PROVIDER === "smsmisr" ? SMSMISR_SECRETS : []),
    ...(env.WHATSAPP_PROVIDER === "whatsapp_cloud" ? WHATSAPP_SECRETS : []),
  ];
}

/** The API wants a UUID for its idempotency key. */
export function uuidFromKey(key: string): string {
  const h = createHash("sha256").update(key, "utf8").digest("hex");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

/** https://beta.smsmisr.com/developers/messaging (API v2, read 2 Jan 2027). */
export function smsMisrRequest(m: PhoneMessage, env: Env): {url: string; init: RequestInit} | null {
  const id = env.SMSMISR_CLIENT_ID;
  const apiKey = env.SMSMISR_API_KEY;
  const sender = env.SMSMISR_SENDER;
  if (!id || !apiKey || !sender) return null;
  return {
    url: `${env.SMSMISR_BASE_URL || "https://api.smsmisr.com/api/v2"}/messages`,
    init: {
      method: "POST",
      headers: {
        "X-Client-Id": id.trim(),
        "Authorization": `Bearer ${apiKey.trim()}`,
        "Accept": "application/json",
        "Content-Type": "application/json; charset=utf-8",
        "Idempotency-Key": uuidFromKey(m.key),
      },
      body: JSON.stringify({sender, destination: m.to, body: m.text}),
    },
  };
}

/** WhatsApp Cloud API template message (business-initiated text must be a template). */
export function whatsAppRequest(m: PhoneMessage, env: Env): {url: string; init: RequestInit} | null {
  const token = env.WHATSAPP_TOKEN;
  const from = env.WHATSAPP_PHONE_NUMBER_ID;
  const template = m.kind === "code" ? env.WHATSAPP_CODE_TEMPLATE : env.WHATSAPP_INVITE_TEMPLATE;
  if (!token || !from || !template) return null;
  const text = (t: string) => ({type: "text", text: t});
  const components: unknown[] = [{type: "body", parameters: m.params.map(text)}];
  // An authentication template carries the code again in its copy-code button.
  if (m.kind === "code") {
    components.push({type: "button", sub_type: "url", index: "0", parameters: [text(m.params[0])]});
  }
  return {
    url: `https://graph.facebook.com/${env.WHATSAPP_API_VERSION || "v27.0"}/${from}/messages`,
    init: {
      method: "POST",
      headers: {"Authorization": `Bearer ${token.trim()}`, "Content-Type": "application/json"},
      body: JSON.stringify({
        messaging_product: "whatsapp", recipient_type: "individual", to: m.to, type: "template",
        template: {name: template, language: {code: env.WHATSAPP_TEMPLATE_LANG || "ar"}, components},
      }),
    },
  };
}

function pick(body: unknown, paths: string[][]): string {
  for (const path of paths) {
    let v: unknown = body;
    for (const k of path) v = v && typeof v === "object" ? (v as Record<string, unknown>)[k] : undefined;
    if (typeof v === "string" || typeof v === "number") return String(v).slice(0, 80);
  }
  return "";
}

async function post(req: {url: string; init: RequestInit} | null, idPaths: string[][], doFetch: Fetch): Promise<SendResult> {
  if (!req) return {ok: false, reason: "not_configured", code: "missing_settings"};
  let res: Response;
  try {
    res = await doFetch(req.url, {...req.init, signal: AbortSignal.timeout(TIMEOUT_MS)});
  } catch {
    return {ok: false, reason: "unavailable", code: "network"};
  }
  const body = await res.json().catch(() => null) as unknown;
  if (res.ok) return {ok: true, providerId: pick(body, idPaths)};
  // Only the provider's error code is kept: its message can repeat the number.
  const code = pick(body, [["error", "code"], ["code"]]) || `http_${res.status}`;
  return {ok: false, reason: res.status >= 500 || res.status === 429 ? "unavailable" : "rejected", code};
}

async function fakeSend(channel: PhoneChannel, m: PhoneMessage, env: Env): Promise<SendResult> {
  if (!fakeAllowed(env)) return {ok: false, reason: "not_configured", code: "fake_not_allowed"};
  // A number ending in 0000 is refused, to try the failed state by hand.
  if (m.to.endsWith("0000")) return {ok: false, reason: "rejected", code: "fake_rejected"};
  const ref = await getFirestore().collection(FAKE_MESSAGES_COLLECTION).add({
    channel, to: m.to, kind: m.kind, text: m.text, params: m.params, key: m.key,
    createdAt: FieldValue.serverTimestamp(),
  });
  return {ok: true, providerId: ref.id};
}

export async function sendPhoneMessage(
  channel: PhoneChannel, m: PhoneMessage, env: Env = process.env, doFetch: Fetch = fetch,
): Promise<SendResult> {
  const provider = channel === "sms" ? env.SMS_PROVIDER : env.WHATSAPP_PROVIDER;
  if (provider === "fake") return fakeSend(channel, m, env);
  if (channel === "sms" && provider === "smsmisr") return post(smsMisrRequest(m, env), [["data", "id"]], doFetch);
  if (channel === "whatsapp" && provider === "whatsapp_cloud") {
    return post(whatsAppRequest(m, env), [["messages", "0", "id"]], doFetch);
  }
  return {ok: false, reason: "not_configured", code: "channel_off"};
}

/** Tries each channel in order until one accepts the message. */
export async function sendOnFirst(
  channels: PhoneChannel[], m: PhoneMessage, env: Env = process.env, doFetch: Fetch = fetch,
): Promise<{result: SendResult; channel: PhoneChannel}> {
  let first: {result: SendResult; channel: PhoneChannel} | null = null;
  for (const channel of channels) {
    const result = await sendPhoneMessage(channel, m, env, doFetch);
    if (result.ok) return {result, channel};
    // The real refusal matters more than "the other channel is off".
    if (!first || (!first.result.ok && first.result.reason === "not_configured")) first = {result, channel};
  }
  return first as {result: SendResult; channel: PhoneChannel};
}
