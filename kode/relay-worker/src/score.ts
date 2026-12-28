import type { Env } from "./env";
import { FEED_ID_RE } from "./feedstore";
import { countWorldSparks } from "./world";

/** KODE World Sparks needed for one Spark point. */
export const WORLD_SPARKS_PER_POINT = 5;

const AUTHOR_RE = /^[0-9a-f]{64}$/;
const SCORE_KINDS = new Set(["like", "spark", "unlike"]);

export function scoreObjectKey(author: string, item: string, actor: string): string {
  return `score/${author}/${item}/${actor}`;
}

export function isSparkKind(kind: string): boolean {
  return kind === "like" || kind === "spark";
}

export async function addScore(
  env: Env,
  actor: string,
  author: string,
  item: string,
  kind: string,
): Promise<{ ok: true; counted: boolean } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  const normAuthor = author.trim().toLowerCase();
  const normActor = actor.trim().toLowerCase();
  if (!AUTHOR_RE.test(normAuthor) || !AUTHOR_RE.test(normActor) || !FEED_ID_RE.test(item) || !SCORE_KINDS.has(kind)) {
    return { ok: false, status: 400, c: "bad_score" };
  }
  if (kind === "unlike") return { ok: false, status: 400, c: "spark_locked" };
  if (normActor === normAuthor) return { ok: false, status: 403, c: "self_spark" };
  const key = scoreObjectKey(normAuthor, item, normActor);
  const existing = await env.FEED_BUCKET.head(key);
  if (existing) return { ok: false, status: 409, c: "duplicate_spark" };
  await env.FEED_BUCKET.put(key, new Uint8Array([1]), {
    customMetadata: { kind: "spark", actor: normActor, author: normAuthor, item },
  });
  return { ok: true, counted: true };
}

export async function readScore(
  env: Env,
  author: string,
): Promise<
  | { ok: true; points: number; likes: number; sparks: number; fifths: number; feedSparks: number; worldSparks: number }
  | { ok: false; status: number; c: string }
> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!AUTHOR_RE.test(author)) return { ok: false, status: 400, c: "bad_score" };
  let sparks = 0;
  let cursor: string | undefined;
  do {
    const listed = await env.FEED_BUCKET.list({ prefix: `score/${author}/`, cursor, limit: 200 });
    for (const item of listed.objects) {
      const meta = item.customMetadata ?? (await env.FEED_BUCKET.head(item.key))?.customMetadata;
      const actor = meta?.actor ?? item.key.split("/").pop() ?? "";
      if (!actor || actor === author) continue;
      const kind = meta?.kind ?? "";
      if (kind === "spark" || kind === "like" || kind === "") sparks += 1;
    }
    cursor = listed.truncated ? listed.cursor : undefined;
  } while (cursor);
  const feedSparks = sparks;
  const worldSparks = await countWorldSparks(env, author);
  // Work in fifths of a point so World remainders accumulate exactly.
  const fifths = feedSparks * WORLD_SPARKS_PER_POINT + worldSparks;
  const points = Math.floor(fifths / WORLD_SPARKS_PER_POINT);
  return { ok: true, points, likes: 0, sparks: points, fifths, feedSparks, worldSparks };
}
