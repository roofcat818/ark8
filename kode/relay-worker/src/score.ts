import type { Env } from "./env";

/** KODE World Sparks needed for one Spark point. */
export const WORLD_SPARKS_PER_POINT = 5;

const AUTHOR_RE = /^[0-9a-f]{64}$/;

export function scoreObjectKey(author: string, item: string, actor: string): string {
  return `score/${author}/${item}/${actor}`;
}

/** Counts stored World Sparks so an existing balance does not drop when the World routes are removed. */
async function countWorldSparks(env: Env, author: string): Promise<number> {
  if (!env.FEED_BUCKET || !AUTHOR_RE.test(author)) return 0;
  let count = 0;
  let cursor: string | undefined;
  do {
    const listed = await env.FEED_BUCKET.list({ prefix: `worldspark/${author}/`, cursor, limit: 500 });
    for (const object of listed.objects) {
      const actor = object.key.split("/").pop() ?? "";
      if (!AUTHOR_RE.test(actor) || actor === author) continue;
      count += 1;
    }
    cursor = listed.truncated ? listed.cursor : undefined;
  } while (cursor);
  return count;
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
