import type { Env } from "./env";
import { TokenBucket } from "./limits";

const IDENTITY_RE = /^[0-9a-f]{64}$/;
const CIRCLE_RE = /^[A-Za-z0-9_-]{4,80}$/;
const ATTACH_MAX = 8_000_000;
const ATTACH_RE = /^[A-Za-z0-9_-]{16,80}$/;

const writeBuckets = new TokenBucket(6, 40);

export function chatHistoryEnabled(env: Env): boolean {
  return Boolean(env.CHAT_LOG);
}

export function directConversationId(a: string, b: string): string {
  return a < b ? `d:${a}_${b}` : `d:${b}_${a}`;
}

export function parseConversation(
  raw: string,
): { kind: "direct"; a: string; b: string } | { kind: "group"; id: string } | { kind: "alan"; id: string; room: string } | null {
  if (raw.startsWith("d:")) {
    const parts = raw.slice(2).split("_");
    if (parts.length !== 2) return null;
    const a = parts[0] ?? "";
    const b = parts[1] ?? "";
    if (!IDENTITY_RE.test(a) || !IDENTITY_RE.test(b) || a >= b) return null;
    return { kind: "direct", a, b };
  }
  if (raw.startsWith("g:")) {
    const id = raw.slice(2);
    if (!CIRCLE_RE.test(id)) return null;
    return { kind: "group", id };
  }
  if (raw.startsWith("a:")) {
    const parts = raw.slice(2).split(":");
    if (parts.length !== 2) return null;
    const id = parts[0] ?? "";
    const room = parts[1] ?? "";
    if (!CIRCLE_RE.test(id) || !CIRCLE_RE.test(room)) return null;
    return { kind: "alan", id, room };
  }
  return null;
}

interface Access {
  ok: true;
  moderator: boolean;
  memberIdentities: string[];
  peerIdentity?: string;
}

interface Denied {
  ok: false;
  status: number;
  code: string;
}

export async function handleChat(
  request: Request,
  path: string,
  bodyBuf: ArrayBuffer,
  env: Env,
  identity: string,
): Promise<Response> {
  if (!chatHistoryEnabled(env) || !env.CHAT_LOG) return json(503, { ok: false, c: "chat_unavailable" });

  if (path === "/v1/chat/attach/put") return putAttachment(bodyBuf, env, identity);
  if (path === "/v1/chat/attach/get") return getAttachment(bodyBuf, env, identity);
  if (path === "/v1/chat/conversations") return listConversations(env, identity);

  const body = parseJson(bodyBuf);
  const conversation = typeof body.conversation === "string" ? body.conversation : "";
  const access = await authorize(env, identity, conversation);
  if (!access.ok) return json(access.status, { ok: false, c: access.code });

  if (path === "/v1/chat/send" && !writeBuckets.take(`chat:${identity}`)) {
    return json(429, { ok: false, c: "rate_limited" });
  }

  const log = env.CHAT_LOG.get(env.CHAT_LOG.idFromName(conversation));
  const payload = {
    ...body,
    senderIdentity: identity,
    moderator: access.moderator,
  };
  const route = chatRoute(path);
  if (!route) return json(404, { ok: false, c: "not_found" });
  const response = await log.fetch(`https://chat${route}`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(payload),
  });
  const result = (await response.json()) as Record<string, unknown>;
  if (
    response.ok &&
    (path === "/v1/chat/send" ||
      path === "/v1/chat/edit" ||
      path === "/v1/chat/delete" ||
      path === "/v1/chat/pin" ||
      path === "/v1/chat/unpin")
  ) {
    await indexConversation(env, identity, conversation);
    if (access.peerIdentity) await indexConversation(env, access.peerIdentity, conversation);
    await fanout(env, access.memberIdentities, {
      t: "chat",
      conversation,
      op: path.slice("/v1/chat/".length),
      id: typeof result.id === "string" ? result.id : null,
    });
  }
  if (path === "/v1/chat/delete" && typeof result.attachmentId === "string" && env.CHAT_BUCKET) {
    await env.CHAT_BUCKET.delete(`chat/${result.attachmentId}`);
  }
  return json(response.status, result);
}

export async function deleteAccountChats(env: Env, identity: string): Promise<{ deletedMessages: number; done: boolean }> {
  if (!env.CHAT_LOG) return { deletedMessages: 0, done: true };
  const conversations = await conversationsFor(env, identity);
  let deletedMessages = 0;
  let done = true;
  for (const conversation of conversations) {
    let remaining = 1;
    while (remaining > 0) {
      const stub = env.CHAT_LOG.get(env.CHAT_LOG.idFromName(conversation));
      const response = await stub.fetch("https://chat/purge-sender", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ senderIdentity: identity }),
      });
      if (!response.ok) {
        done = false;
        break;
      }
      const body = (await response.json()) as { deleted?: number; remaining?: number; attachments?: string[] };
      deletedMessages += body.deleted ?? 0;
      for (const attachmentId of body.attachments ?? []) {
        if (env.CHAT_BUCKET) await env.CHAT_BUCKET.delete(`chat/${attachmentId}`);
      }
      remaining = body.remaining ?? 0;
      if ((body.deleted ?? 0) === 0) break;
    }
  }
  await clearConversations(env, identity);
  return { deletedMessages, done };
}

async function authorize(env: Env, identity: string, conversation: string): Promise<Access | Denied> {
  const parsed = parseConversation(conversation);
  if (!parsed) return { ok: false, status: 400, code: "bad_conversation" };
  if (parsed.kind === "direct") {
    if (identity !== parsed.a && identity !== parsed.b) return { ok: false, status: 403, code: "forbidden" };
    const peer = identity === parsed.a ? parsed.b : parsed.a;
    return { ok: true, moderator: false, memberIdentities: [parsed.a, parsed.b], peerIdentity: peer };
  }
  const circle = await circleMembers(env, parsed.id);
  if (!circle) return { ok: false, status: 404, code: "not_found" };
  if (parsed.kind === "group" && circle.kind !== "group") return { ok: false, status: 403, code: "forbidden" };
  if (parsed.kind === "alan" && circle.kind !== "alan") return { ok: false, status: 403, code: "forbidden" };
  if (!circle.members.includes(identity)) return { ok: false, status: 403, code: "forbidden" };
  const role = circle.roles[identity] ?? (circle.owner === identity ? "admin" : "member");
  return {
    ok: true,
    moderator: role === "admin" || role === "moderator",
    memberIdentities: circle.members,
  };
}

async function circleMembers(
  env: Env,
  id: string,
): Promise<{ kind: string; owner: string; members: string[]; roles: Record<string, string> } | null> {
  const hub = env.RELAY_HUB.get(env.RELAY_HUB.idFromName("hub"));
  const response = await hub.fetch("https://hub/internal/circle-members", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ id }),
  });
  if (!response.ok) return null;
  const body = (await response.json()) as {
    kind?: string;
    owner?: string;
    members?: string[];
    roles?: Record<string, string>;
  };
  if (!body.kind || !Array.isArray(body.members)) return null;
  return {
    kind: body.kind,
    owner: typeof body.owner === "string" ? body.owner : "",
    members: body.members,
    roles: body.roles ?? {},
  };
}

async function fanout(env: Env, identities: string[], event: Record<string, unknown>): Promise<void> {
  const hub = env.RELAY_HUB.get(env.RELAY_HUB.idFromName("hub"));
  await hub
    .fetch("https://hub/internal/chat-fanout", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ identities, event }),
    })
    .catch(() => undefined);
}

async function indexConversation(env: Env, identity: string, conversation: string): Promise<void> {
  const stub = env.ACCOUNTS.get(env.ACCOUNTS.idFromName("accounts"));
  await stub
    .fetch("https://accounts/chat-index", {
      method: "POST",
      headers: { "content-type": "application/json", "x-kode-identity": identity },
      body: JSON.stringify({ conversation }),
    })
    .catch(() => undefined);
}

async function conversationsFor(env: Env, identity: string): Promise<string[]> {
  const stub = env.ACCOUNTS.get(env.ACCOUNTS.idFromName("accounts"));
  const response = await stub.fetch("https://accounts/chat-conversations", {
    method: "POST",
    headers: { "content-type": "application/json", "x-kode-identity": identity },
    body: "{}",
  });
  if (!response.ok) return [];
  const body = (await response.json()) as { conversations?: string[] };
  return Array.isArray(body.conversations) ? body.conversations : [];
}

async function clearConversations(env: Env, identity: string): Promise<void> {
  const stub = env.ACCOUNTS.get(env.ACCOUNTS.idFromName("accounts"));
  await stub
    .fetch("https://accounts/chat-clear", {
      method: "POST",
      headers: { "content-type": "application/json", "x-kode-identity": identity },
      body: "{}",
    })
    .catch(() => undefined);
}

async function listConversations(env: Env, identity: string): Promise<Response> {
  const conversations = await conversationsFor(env, identity);
  return json(200, { ok: true, conversations });
}

async function putAttachment(bodyBuf: ArrayBuffer, env: Env, identity: string): Promise<Response> {
  if (!env.CHAT_BUCKET) return json(503, { ok: false, c: "chat_unavailable" });
  const body = parseJson(bodyBuf);
  const conversation = typeof body.conversation === "string" ? body.conversation : "";
  const access = await authorize(env, identity, conversation);
  if (!access.ok) return json(access.status, { ok: false, c: access.code });
  const raw = typeof body.b === "string" ? body.b : "";
  let bytes: Uint8Array;
  try {
    bytes = b64ToBytes(raw);
  } catch {
    return json(400, { ok: false, c: "bad_attachment" });
  }
  if (bytes.byteLength === 0 || bytes.byteLength > ATTACH_MAX) return json(413, { ok: false, c: "too_large" });
  const attachmentId = crypto.randomUUID().replace(/-/g, "");
  await env.CHAT_BUCKET.put(`chat/${attachmentId}`, bytes, {
    customMetadata: { conversation, author: identity },
  });
  await indexConversation(env, identity, conversation);
  return json(200, { ok: true, attachmentId });
}

async function getAttachment(bodyBuf: ArrayBuffer, env: Env, identity: string): Promise<Response> {
  if (!env.CHAT_BUCKET) return json(503, { ok: false, c: "chat_unavailable" });
  const body = parseJson(bodyBuf);
  const conversation = typeof body.conversation === "string" ? body.conversation : "";
  const attachmentId = typeof body.attachmentId === "string" ? body.attachmentId : "";
  if (!ATTACH_RE.test(attachmentId)) return json(400, { ok: false, c: "bad_attachment" });
  const access = await authorize(env, identity, conversation);
  if (!access.ok) return json(access.status, { ok: false, c: access.code });
  const object = await env.CHAT_BUCKET.get(`chat/${attachmentId}`);
  if (!object) return json(404, { ok: false, c: "not_found" });
  if (object.customMetadata?.conversation !== conversation) return json(403, { ok: false, c: "forbidden" });
  const bytes = new Uint8Array(await object.arrayBuffer());
  return json(200, { ok: true, b: bytesToB64(bytes) });
}

function chatRoute(path: string): string | null {
  switch (path) {
    case "/v1/chat/send":
      return "/send";
    case "/v1/chat/history":
      return "/history";
    case "/v1/chat/catchup":
      return "/catchup";
    case "/v1/chat/edit":
      return "/edit";
    case "/v1/chat/delete":
      return "/delete";
    case "/v1/chat/pin":
      return "/pin";
    case "/v1/chat/unpin":
      return "/unpin";
    default:
      return null;
  }
}

function parseJson(bodyBuf: ArrayBuffer): Record<string, unknown> {
  try {
    const value = JSON.parse(new TextDecoder().decode(bodyBuf)) as unknown;
    if (value && typeof value === "object" && !Array.isArray(value)) return value as Record<string, unknown>;
  } catch {
    /* ignore */
  }
  return {};
}

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json", "cache-control": "no-store" },
  });
}

function b64ToBytes(raw: string): Uint8Array {
  const binary = atob(raw);
  const out = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) out[i] = binary.charCodeAt(i);
  return out;
}

function bytesToB64(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary);
}
