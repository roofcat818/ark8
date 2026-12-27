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
  if (parent && FEED_ID_RE.test(parent)) {
    await env.FEED_BUCKET.put(feedParentKey(parent, id), new Uint8Array([1]), {
      customMetadata: { expiresAt: String(expiresAt), parent, kind },
    });
  }
  return { ok: true };
}

export function feedParentKey(parent: string, id: string): string {
  return `feedp/${parent}/${id}`;
}

async function listAll(
  bucket: R2Bucket,
  prefix: string,
): Promise<R2Object[]> {
  const objects: R2Object[] = [];
  let cursor: string | undefined;
  do {
    const listed = await bucket.list({ prefix, cursor, limit: 200 });
    objects.push(...listed.objects);
    cursor = listed.truncated ? listed.cursor : undefined;
  } while (cursor);
  return objects;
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
  const listed = await listAll(env.FEED_BUCKET, "feed/");
  const ids: string[] = [];
  for (const item of listed) {
    const meta = item.customMetadata ?? (await env.FEED_BUCKET.head(item.key))?.customMetadata;
    if (meta?.author !== author) continue;
    const kind = meta?.kind ?? "";
    if (kind !== "post" && kind !== "story") continue;
    const expiresAt = Number(meta?.expiresAt ?? "0");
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
  const ids = new Set<string>();
  const indexed = await listAll(env.FEED_BUCKET, `feedp/${parent}/`);
  for (const item of indexed) {
    const meta = item.customMetadata ?? (await env.FEED_BUCKET.head(item.key))?.customMetadata;
    const expiresAt = Number(meta?.expiresAt ?? "0");
    if (expiresAt > 0 && expiresAt <= Date.now()) {
      await env.FEED_BUCKET.delete(item.key);
      continue;
    }
    ids.add(item.key.slice(`feedp/${parent}/`.length));
  }
  const listed = await listAll(env.FEED_BUCKET, "feed/");
  for (const item of listed) {
    const meta = item.customMetadata ?? (await env.FEED_BUCKET.head(item.key))?.customMetadata;
    if (meta?.parent !== parent) continue;
    const expiresAt = Number(meta?.expiresAt ?? "0");
    if (expiresAt <= Date.now()) {
      await env.FEED_BUCKET.delete(item.key);
      continue;
    }
    ids.add(item.key.replace(/^feed\//, ""));
  }
  return [...ids];
}
