import type { Env } from "./env";
import { FEED_ID_RE } from "./feedstore";

const AUTHOR_RE = /^[0-9a-f]{64}$/;
const SCORE_KINDS = new Set(["like", "spark", "unlike"]);

export function scoreObjectKey(author: string, item: string, actor: string): string {
  return `score/${author}/${item}/${actor}`;
}

export async function addScore(
  env: Env,
  actor: string,
  author: string,
  item: string,
  kind: string,
): Promise<{ ok: true; counted: boolean } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!AUTHOR_RE.test(author) || !AUTHOR_RE.test(actor) || !FEED_ID_RE.test(item) || !SCORE_KINDS.has(kind)) {
    return { ok: false, status: 400, c: "bad_score" };
  }
  if (actor === author) return { ok: true, counted: false };
  const key = scoreObjectKey(author, item, actor);
  if (kind === "unlike") {
    await env.FEED_BUCKET.delete(key);
    return { ok: true, counted: false };
  }
  const existing = await env.FEED_BUCKET.head(key);
  if (existing) return { ok: true, counted: false };
  await env.FEED_BUCKET.put(key, new Uint8Array([1]), {
    customMetadata: { kind, actor, author, item },
  });
  return { ok: true, counted: true };
}

export async function readScore(
  env: Env,
  author: string,
): Promise<{ ok: true; points: number; likes: number; sparks: number } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!AUTHOR_RE.test(author)) return { ok: false, status: 400, c: "bad_score" };
  let points = 0;
  let likes = 0;
  let sparks = 0;
  let cursor: string | undefined;
  do {
    const listed = await env.FEED_BUCKET.list({ prefix: `score/${author}/`, cursor, limit: 200 });
    for (const item of listed.objects) {
      const meta = item.customMetadata ?? (await env.FEED_BUCKET.head(item.key))?.customMetadata;
      const kind = meta?.kind ?? "";
      if (kind === "spark") sparks += 1;
      else likes += 1;
      points += 1;
    }
    cursor = listed.truncated ? listed.cursor : undefined;
  } while (cursor);
  return { ok: true, points, likes, sparks };
}
