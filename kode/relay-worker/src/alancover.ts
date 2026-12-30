import type { Env } from "./env";

export const ALAN_COVER_MAX_BYTES = 900_000;
export const ALAN_COVER_ID_RE = /^[A-Za-z0-9_-]{16,80}$/;

export function alanCoverObjectKey(id: string): string {
  return `alan-cover/${id}`;
}

export async function putAlanCover(
  env: Env,
  id: string,
  bytes: Uint8Array,
  author: string,
): Promise<{ ok: true } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!ALAN_COVER_ID_RE.test(id)) return { ok: false, status: 400, c: "bad_cover_id" };
  if (bytes.byteLength === 0 || bytes.byteLength > ALAN_COVER_MAX_BYTES) {
    return { ok: false, status: 413, c: "too_large" };
  }
  await env.FEED_BUCKET.put(alanCoverObjectKey(id), bytes, {
    customMetadata: { kind: "alan-cover", author },
  });
  return { ok: true };
}

export async function getAlanCover(
  env: Env,
  id: string,
): Promise<{ ok: true; bytes: Uint8Array } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!ALAN_COVER_ID_RE.test(id)) return { ok: false, status: 400, c: "bad_cover_id" };
  const object = await env.FEED_BUCKET.get(alanCoverObjectKey(id));
  if (!object) return { ok: false, status: 404, c: "missing" };
  const bytes = new Uint8Array(await object.arrayBuffer());
  return { ok: true, bytes };
}

export async function dropAlanCover(
  env: Env,
  id: string,
): Promise<{ ok: true } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!ALAN_COVER_ID_RE.test(id)) return { ok: false, status: 400, c: "bad_cover_id" };
  await env.FEED_BUCKET.delete(alanCoverObjectKey(id));
  return { ok: true };
}
