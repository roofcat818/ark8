import type { Env } from "./env";

export const FEED_STORY_TTL_MS = 12 * 60 * 60 * 1000;
export const FEED_POST_TTL_MS = 24 * 60 * 60 * 1000;
export const FEED_MAX_BYTES = 1_500_000;
export const MEDIA_MAX_BYTES = 100 * 1024 * 1024;
export const FEED_ID_RE = /^[A-Za-z0-9_-]{16,80}$/;

export type FeedKind = "story" | "post" | "react" | "media";

export function feedTTL(kind: FeedKind): number {
  return kind === "story" ? FEED_STORY_TTL_MS : FEED_POST_TTL_MS;
}

export function feedObjectKey(id: string): string {
  return `feed/${id}`;
}

export async function putFeedObject(
  env: Env,
  id: string,
  kind: FeedKind,
  bytes: Uint8Array,
  parent?: string,
  author = "",
): Promise<{ ok: true } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!FEED_ID_RE.test(id)) return { ok: false, status: 400, c: "bad_feed_id" };
  const maxBytes = kind === "media" ? MEDIA_MAX_BYTES : FEED_MAX_BYTES;
  if (bytes.byteLength === 0 || bytes.byteLength > maxBytes) {
    return { ok: false, status: 413, c: "too_large" };
  }
  const expiresAt = Date.now() + feedTTL(kind === "react" || kind === "media" ? "post" : kind);
  await env.FEED_BUCKET.put(feedObjectKey(id), bytes, {
    customMetadata: {
      kind,
      expiresAt: String(expiresAt),
      parent: parent ?? "",
      author,
    },
  });
  return { ok: true };
}

export async function getFeedObject(
  env: Env,
  id: string,
): Promise<{ ok: true; bytes: Uint8Array; kind: string; expiresAt: number } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!FEED_ID_RE.test(id)) return { ok: false, status: 400, c: "bad_feed_id" };
  const object = await env.FEED_BUCKET.get(feedObjectKey(id));
  if (!object) return { ok: false, status: 404, c: "feed_missing" };
  const expiresAt = Number(object.customMetadata?.expiresAt ?? "0");
  if (!Number.isFinite(expiresAt) || expiresAt <= Date.now()) {
    await env.FEED_BUCKET.delete(feedObjectKey(id));
    return { ok: false, status: 404, c: "feed_expired" };
  }
  const bytes = new Uint8Array(await object.arrayBuffer());
  return { ok: true, bytes, kind: object.customMetadata?.kind ?? "post", expiresAt };
}

export async function listFeedByAuthor(env: Env, author: string): Promise<string[]> {
  if (!env.FEED_BUCKET || !/^[0-9a-f]{64}$/.test(author)) return [];
  const listed = await env.FEED_BUCKET.list({ prefix: "feed/", limit: 200 });
  const ids: string[] = [];
  for (const item of listed.objects) {
    if (item.customMetadata?.author !== author) continue;
    const kind = item.customMetadata?.kind ?? "";
    if (kind !== "post" && kind !== "story") continue;
    const expiresAt = Number(item.customMetadata?.expiresAt ?? "0");
    if (expiresAt <= Date.now()) {
      await env.FEED_BUCKET.delete(item.key);
      continue;
    }
    ids.push(item.key.replace(/^feed\//, ""));
  }
  return ids;
}

export async function listFeedChildren(env: Env, parent: string): Promise<string[]> {
  if (!env.FEED_BUCKET || !FEED_ID_RE.test(parent)) return [];
  const listed = await env.FEED_BUCKET.list({ prefix: "feed/", limit: 200 });
  const ids: string[] = [];
  for (const item of listed.objects) {
    if (item.customMetadata?.parent !== parent) continue;
    const expiresAt = Number(item.customMetadata?.expiresAt ?? "0");
    if (expiresAt <= Date.now()) {
      await env.FEED_BUCKET.delete(item.key);
      continue;
    }
    ids.push(item.key.replace(/^feed\//, ""));
  }
  return ids;
}
