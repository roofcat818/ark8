import type { Env } from "./env";

/** Sealed HQ covers pad a ≤700 KB JPEG into the 1 MB packet bucket (~1_048_604 bytes). */
export const ALAN_COVER_MAX_BYTES = 1_200_000;
export const ALAN_COVER_ID_RE = /^[A-Za-z0-9_-]{32,80}$/;

export function alanCoverObjectKey(id: string): string {
  return `alan-cover/${id}`;
}

async function storedAuthor(env: Env, id: string): Promise<string | null> {
  if (!env.FEED_BUCKET) return null;
  const head = await env.FEED_BUCKET.head(alanCoverObjectKey(id));
  if (!head) return null;
  return head.customMetadata?.author ?? "";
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
  const existing = await storedAuthor(env, id);
  if (existing !== null && existing !== author) {
    return { ok: false, status: 403, c: "cover_forbidden" };
  }
  if (existing === null) {
    const created = await env.FEED_BUCKET.put(alanCoverObjectKey(id), bytes, {
      onlyIf: { etagDoesNotMatch: "*" },
      customMetadata: { kind: "alan-cover", author },
    });
    if (!created) {
      const winner = await storedAuthor(env, id);
      if (winner !== author) return { ok: false, status: 403, c: "cover_forbidden" };
    }
    return { ok: true };
  }
  await env.FEED_BUCKET.put(alanCoverObjectKey(id), bytes, {
    customMetadata: { kind: "alan-cover", author },
  });
  const confirmed = await storedAuthor(env, id);
  if (confirmed !== author) return { ok: false, status: 403, c: "cover_forbidden" };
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
  author: string,
): Promise<{ ok: true } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!ALAN_COVER_ID_RE.test(id)) return { ok: false, status: 400, c: "bad_cover_id" };
  const existing = await storedAuthor(env, id);
  if (existing === null) return { ok: true };
  if (existing !== author) return { ok: false, status: 403, c: "cover_forbidden" };
  await env.FEED_BUCKET.delete(alanCoverObjectKey(id));
  return { ok: true };
}
