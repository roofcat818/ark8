import type { Env } from "./env";

const APNS_VOIP_TOPIC = "app.kode.messenger.R2LHCCP78B.voip";
const APNS_ALERT_TOPIC = "app.kode.messenger.R2LHCCP78B";
const TOKEN_RE = /^[0-9a-f]{64,200}$/;
const IDENTITY_RE = /^[0-9a-f]{64}$/;
const CALL_ID_RE = /^[0-9a-fA-F-]{8,64}$/;
const EVENT_ID_RE = /^[A-Za-z0-9._:-]{1,64}$/;
const THREAD_ID_RE = /^[A-Za-z0-9:._-]{1,120}$/;
const ISTANBUL_OFFSET_MS = 3 * 60 * 60 * 1000;

export const PUSH_KINDS = [
  "dm",
  "voice",
  "nudge",
  "group",
  "alan",
  "mention",
  "friend_request",
  "friend_accept",
  "invite",
  "story",
  "spark",
] as const;

export type PushKind = (typeof PUSH_KINDS)[number];
const PUSH_KIND_SET = new Set<string>(PUSH_KINDS);

export interface PushPrefs {
  enabled: boolean;
  quietHours: boolean;
  notifyLikes: boolean;
  notifyMentions: boolean;
  nudgeEnabled: boolean;
  blockedSenders: string[];
  mutedSenders: Record<string, number>;
  nudgeMutedSenders: string[];
  mutedThreads: Record<string, number>;
}

let cachedJwt: { value: string; issuedAt: number } | null = null;

export function apnsConfigured(env: Env): boolean {
  return Boolean(env.APNS_KEY_ID && env.APNS_TEAM_ID && env.APNS_P8);
}

export function normalizeVoipToken(raw: string): string | null {
  const token = raw.trim().toLowerCase().replace(/[^0-9a-f]/g, "");
  return TOKEN_RE.test(token) ? token : null;
}

export function normalizePushToken(raw: string): string | null {
  return normalizeVoipToken(raw);
}

export function isIdentityHex(value: string): boolean {
  return IDENTITY_RE.test(value);
}

export function isCallID(value: string): boolean {
  return CALL_ID_RE.test(value);
}

export function isPushKind(value: string): value is PushKind {
  return PUSH_KIND_SET.has(value);
}

export function normalizeEventId(raw: unknown): string | undefined {
  if (typeof raw !== "string") return undefined;
  const trimmed = raw.trim();
  return EVENT_ID_RE.test(trimmed) ? trimmed : undefined;
}

export function normalizeThreadId(raw: unknown): string | undefined {
  if (typeof raw !== "string") return undefined;
  const trimmed = raw.trim();
  return THREAD_ID_RE.test(trimmed) ? trimmed : undefined;
}

export function normalizePushPrefs(raw: unknown): PushPrefs | null {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return null;
  const obj = raw as Record<string, unknown>;
  const enabled = typeof obj.enabled === "boolean" ? obj.enabled : true;
  const quietHours = typeof obj.quietHours === "boolean" ? obj.quietHours : false;
  const notifyLikes = typeof obj.notifyLikes === "boolean" ? obj.notifyLikes : true;
  const notifyMentions = typeof obj.notifyMentions === "boolean" ? obj.notifyMentions : true;
  const nudgeEnabled = typeof obj.nudgeEnabled === "boolean" ? obj.nudgeEnabled : true;
  const blockedSenders = normalizeIdentityList(obj.blockedSenders, 200);
  const nudgeMutedSenders = normalizeIdentityList(obj.nudgeMutedSenders, 200);
  const mutedSenders = normalizeMuteMap(obj.mutedSenders, isIdentityHex, 200);
  const mutedThreads = normalizeMuteMap(obj.mutedThreads, (k) => THREAD_ID_RE.test(k), 200);
  return {
    enabled,
    quietHours,
    notifyLikes,
    notifyMentions,
    nudgeEnabled,
    blockedSenders,
    mutedSenders,
    nudgeMutedSenders,
    mutedThreads,
  };
}

function normalizeIdentityList(raw: unknown, max: number): string[] {
  if (!Array.isArray(raw)) return [];
  const out: string[] = [];
  const seen = new Set<string>();
  for (const item of raw) {
    if (typeof item !== "string") continue;
    const id = item.trim().toLowerCase();
    if (!IDENTITY_RE.test(id) || seen.has(id)) continue;
    seen.add(id);
    out.push(id);
    if (out.length >= max) break;
  }
  return out;
}

function normalizeMuteMap(raw: unknown, keyOk: (key: string) => boolean, max: number): Record<string, number> {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return {};
  const out: Record<string, number> = {};
  let count = 0;
  for (const [rawKey, rawVal] of Object.entries(raw as Record<string, unknown>)) {
    const key = rawKey.trim();
    const normKey = IDENTITY_RE.test(key.toLowerCase()) ? key.toLowerCase() : key;
    if (!keyOk(normKey)) continue;
    const ts = typeof rawVal === "number" && Number.isFinite(rawVal) && rawVal >= 0 ? Math.floor(rawVal) : -1;
    if (ts < 0) continue;
    out[normKey] = ts;
    count += 1;
    if (count >= max) break;
  }
  return out;
}

export function isIstanbulQuietHours(nowMs: number): boolean {
  const istanbulHour = new Date(nowMs + ISTANBUL_OFFSET_MS).getUTCHours();
  return istanbulHour >= 23 || istanbulHour < 8;
}

function isMuteActive(expiresAtMs: number | undefined, nowMs: number): boolean {
  if (expiresAtMs === undefined) return false;
  return expiresAtMs === 0 || expiresAtMs > nowMs;
}

function isThreadMuted(mutedThreads: Record<string, number>, threadId: string, nowMs: number): boolean {
  if (isMuteActive(mutedThreads[threadId], nowMs)) return true;
  if (threadId.startsWith("a:")) {
    const parts = threadId.split(":");
    if (parts.length >= 2) {
      const alanPrefix = `a:${parts[1]}`;
      if (isMuteActive(mutedThreads[alanPrefix], nowMs)) return true;
    }
  }
  return false;
}

export function shouldDeliverPush(
  prefs: PushPrefs | null,
  input: { sender: string; kind: PushKind; threadId?: string; nowMs?: number },
): boolean {
  if (!prefs) return true;
  const nowMs = input.nowMs ?? Date.now();
  const sender = input.sender.toLowerCase();
  if (!prefs.enabled) return false;
  if (prefs.blockedSenders.includes(sender)) return false;
  if (prefs.quietHours && isIstanbulQuietHours(nowMs)) return false;

  switch (input.kind) {
    case "spark":
      if (!prefs.notifyLikes) return false;
      return true;
    case "mention":
      if (!prefs.notifyMentions) return false;
      return true;
    case "nudge":
      if (!prefs.nudgeEnabled) return false;
      if (prefs.nudgeMutedSenders.includes(sender)) return false;
      if (isMuteActive(prefs.mutedSenders[sender], nowMs)) return false;
      return true;
    case "group":
    case "alan":
      if (input.threadId && isThreadMuted(prefs.mutedThreads, input.threadId, nowMs)) return false;
      return true;
    case "voice":
      if (input.threadId) {
        if (isThreadMuted(prefs.mutedThreads, input.threadId, nowMs)) return false;
      } else if (isMuteActive(prefs.mutedSenders[sender], nowMs)) {
        return false;
      }
      return true;
    case "dm":
    case "story":
    case "invite":
      if (isMuteActive(prefs.mutedSenders[sender], nowMs)) return false;
      return true;
    case "friend_request":
    case "friend_accept":
      return true;
  }
}

export function alertCopyForKind(kind: PushKind): { title: string; body: string; threadId: string } {
  switch (kind) {
    case "dm":
      return { title: "KODE", body: "Yeni mesajın var", threadId: "kode-dm" };
    case "voice":
      return { title: "KODE", body: "Yeni Ses İzi mesajı", threadId: "kode-dm" };
    case "nudge":
      return { title: "KODE", body: "Sana Lightning gönderildi ⚡", threadId: "kode-nudge" };
    case "group":
      return { title: "KODE", body: "Grubunda yeni bir mesaj var", threadId: "kode-group" };
    case "alan":
      return { title: "KODE", body: "Alan'da yeni bir mesaj var", threadId: "kode-alan" };
    case "mention":
      return { title: "KODE", body: "Bir sohbette senden bahsedildi", threadId: "kode-mention" };
    case "friend_request":
      return { title: "KODE", body: "Yeni arkadaşlık isteğin var", threadId: "kode-social" };
    case "friend_accept":
      return { title: "KODE", body: "Arkadaşlık isteğin kabul edildi", threadId: "kode-social" };
    case "invite":
      return { title: "KODE", body: "Yeni bir davetin var", threadId: "kode-social" };
    case "story":
      return { title: "KODE", body: "Arkadaşın yeni bir hikâye paylaştı", threadId: "kode-story" };
    case "spark":
      return { title: "KODE", body: "Sana bir Spark gönderildi ✨", threadId: "kode-spark" };
  }
}

export async function sendVoipPush(
  env: Env,
  deviceToken: string,
  payload: { callId: string; kind: string },
): Promise<{ ok: true } | { ok: false; status: number; c: string }> {
  if (!apnsConfigured(env)) return { ok: false, status: 503, c: "apns_unconfigured" };
  const jwt = await apnsJwt(env);
  if (!jwt) return { ok: false, status: 503, c: "apns_unconfigured" };
  const host = env.APNS_HOST?.trim() || "https://api.push.apple.com";
  const response = await fetch(`${host}/3/device/${deviceToken}`, {
    method: "POST",
    headers: {
      authorization: `bearer ${jwt}`,
      "apns-topic": APNS_VOIP_TOPIC,
      "apns-push-type": "voip",
      "apns-priority": "10",
      "apns-expiration": "0",
      "content-type": "application/json",
    },
    body: JSON.stringify({
      aps: {},
      callId: payload.callId,
      kind: payload.kind,
    }),
  });
  if (response.ok) return { ok: true };
  return { ok: false, status: 502, c: "apns_rejected" };
}

export interface AlertPushPayload {
  kind: PushKind;
  eventId?: string;
  threadId?: string;
  previewCipher?: string;
  conversation?: string;
  targetType?: string;
  contactID?: string;
  groupID?: string;
  alanID?: string;
  roomID?: string;
}

const PREVIEW_CIPHER_RE = /^[A-Za-z0-9+/=]{16,3200}$/;
const PREVIEW_ID_RE = /^[A-Za-z0-9:._-]{1,180}$/;

export function normalizePreviewCipher(raw: unknown): string | undefined {
  if (typeof raw !== "string") return undefined;
  const value = raw.trim();
  return PREVIEW_CIPHER_RE.test(value) ? value : undefined;
}

export function normalizePreviewField(raw: unknown): string | undefined {
  if (typeof raw !== "string") return undefined;
  const value = raw.trim();
  return PREVIEW_ID_RE.test(value) ? value : undefined;
}

export async function sendAlertPush(
  env: Env,
  deviceToken: string,
  payload: AlertPushPayload,
): Promise<{ ok: true } | { ok: false; status: number; c: string; invalidToken?: boolean }> {
  if (!apnsConfigured(env)) return { ok: false, status: 503, c: "apns_unconfigured" };
  const jwt = await apnsJwt(env);
  if (!jwt) return { ok: false, status: 503, c: "apns_unconfigured" };
  const host = env.APNS_HOST?.trim() || "https://api.push.apple.com";
  const copy = alertCopyForKind(payload.kind);
  const expiration = Math.floor(Date.now() / 1000) + 24 * 60 * 60;
  const headers: Record<string, string> = {
    authorization: `bearer ${jwt}`,
    "apns-topic": APNS_ALERT_TOPIC,
    "apns-push-type": "alert",
    "apns-priority": "10",
    "apns-expiration": String(expiration),
    "content-type": "application/json",
  };
  if (payload.eventId) {
    headers["apns-collapse-id"] = payload.eventId;
  }
  const aps: Record<string, unknown> = {
    alert: {
      title: copy.title,
      body: copy.body,
    },
    sound: "default",
    "thread-id": payload.threadId || copy.threadId,
    "content-available": 1,
  };
  if (payload.previewCipher) {
    aps["mutable-content"] = 1;
  }
  const body: Record<string, unknown> = {
    aps,
    kodeKind: payload.kind,
  };
  if (payload.eventId) {
    body.eventId = payload.eventId;
  }
  if (payload.previewCipher) body.kodeCipher = payload.previewCipher;
  if (payload.conversation) body.kodeConversation = payload.conversation;
  if (payload.targetType) body.kodeTargetType = payload.targetType;
  if (payload.contactID) body.kodeContactID = payload.contactID;
  if (payload.groupID) body.kodeGroupID = payload.groupID;
  if (payload.alanID) body.kodeAlanID = payload.alanID;
  if (payload.roomID) body.kodeRoomID = payload.roomID;
  if (payload.threadId) body.threadId = payload.threadId;
  const response = await fetch(`${host}/3/device/${deviceToken}`, {
    method: "POST",
    headers,
    body: JSON.stringify(body),
  });
  if (response.ok) return { ok: true };
  let reason = "";
  try {
    const errBody = (await response.json()) as { reason?: string };
    reason = typeof errBody?.reason === "string" ? errBody.reason : "";
  } catch {
    /* ignore */
  }
  const invalidToken =
    response.status === 410 ||
    reason === "Unregistered" ||
    reason === "BadDeviceToken" ||
    reason === "DeviceTokenNotForTopic";
  return { ok: false, status: 502, c: "apns_rejected", invalidToken };
}

async function apnsJwt(env: Env): Promise<string | null> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedJwt && now - cachedJwt.issuedAt < 50 * 60) return cachedJwt.value;
  const keyID = env.APNS_KEY_ID?.trim() ?? "";
  const teamID = env.APNS_TEAM_ID?.trim() ?? "";
  const pem = env.APNS_P8 ?? "";
  if (!keyID || !teamID || !pem) return null;
  try {
    const key = await crypto.subtle.importKey(
      "pkcs8",
      pemToPkcs8(pem),
      { name: "ECDSA", namedCurve: "P-256" },
      false,
      ["sign"],
    );
    const header = b64url(JSON.stringify({ alg: "ES256", kid: keyID }));
    const claims = b64url(JSON.stringify({ iss: teamID, iat: now }));
    const signingInput = `${header}.${claims}`;
    const signature = await crypto.subtle.sign(
      { name: "ECDSA", hash: "SHA-256" },
      key,
      new TextEncoder().encode(signingInput),
    );
    const jwt = `${signingInput}.${b64urlBytes(new Uint8Array(signature))}`;
    cachedJwt = { value: jwt, issuedAt: now };
    return jwt;
  } catch {
    return null;
  }
}

function pemToPkcs8(pem: string): ArrayBuffer {
  const body = pem
    .replace(/-----BEGIN [^-]+-----/g, "")
    .replace(/-----END [^-]+-----/g, "")
    .replace(/\s+/g, "");
  const binary = atob(body);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes.buffer;
}

function b64url(text: string): string {
  return b64urlBytes(new TextEncoder().encode(text));
}

function b64urlBytes(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
