import type { Env } from "./env";
import { FEED_ID_RE, feedObjectKey } from "./feedstore";

export const WORLD_TTL_MS = 12 * 60 * 60 * 1000;
export const WORLD_MAX_BYTES = 1_200_000;
export const WORLD_DAILY_LIMIT = 10;
export const WORLD_HIDE_AFTER_REPORTS = 3;
export const WORLD_ID_RE = /^[A-Za-z0-9_-]{16,80}$/;
const AUTHOR_RE = /^[0-9a-f]{64}$/;
const REASONS = new Set(["uygunsuz", "taciz", "spam", "siddet", "diger"]);

export type WorldMeta = {
  id: string;
  author: string;
  name: string;
  caption: string;
  createdAt: number;
  expiresAt: number;
};

function itemKey(id: string): string {
  return `world/item/${id}`;
}

function timeKey(createdAt: number, id: string): string {
  const inverted = String(10_000_000_000_000 - createdAt).padStart(16, "0");
  return `world/time/${inverted}/${id}`;
}

function dayKey(author: string, now = Date.now()): string {
  return `world/day/${author}/${new Date(now).toISOString().slice(0, 10)}`;
}

function reportKey(id: string, reporter: string): string {
  return `world/report/${id}/${reporter}`;
}

function blockKey(blocker: string, target: string): string {
  return `world/block/${blocker}/${target}`;
}

function rulesKey(identity: string): string {
  return `world/rules/${identity}`;
}

function hiddenKey(id: string): string {
  return `world/hidden/${id}`;
}

async function listPrefix(env: Env, prefix: string, cursor?: string, limit = 200) {
  if (!env.FEED_BUCKET) return { objects: [] as R2Object[], cursor: undefined as string | undefined, truncated: false };
  return env.FEED_BUCKET.list({ prefix, cursor, limit });
}

function isJpeg(bytes: Uint8Array): boolean {
  return bytes.byteLength >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff;
}

export async function hasAcceptedWorldRules(env: Env, identity: string): Promise<boolean> {
  if (!env.FEED_BUCKET) return false;
  return (await env.FEED_BUCKET.head(rulesKey(identity))) != null;
}

export async function acceptWorldRules(env: Env, identity: string): Promise<void> {
  if (!env.FEED_BUCKET) return;
  await env.FEED_BUCKET.put(rulesKey(identity), new Uint8Array([1]), {
    customMetadata: { at: String(Date.now()) },
  });
}

async function dailyCount(env: Env, author: string): Promise<number> {
  if (!env.FEED_BUCKET) return 0;
  const stored = await env.FEED_BUCKET.get(dayKey(author));
  if (!stored) return 0;
  const count = Number(await stored.text());
  return Number.isFinite(count) ? count : 0;
}

async function bumpDaily(env: Env, author: string): Promise<void> {
  if (!env.FEED_BUCKET) return;
  const next = (await dailyCount(env, author)) + 1;
  await env.FEED_BUCKET.put(dayKey(author), String(next), {
    customMetadata: { expiresAt: String(Date.now() + 36 * 60 * 60 * 1000) },
  });
}

export async function isWorldBlocked(env: Env, viewer: string, author: string): Promise<boolean> {
  if (!env.FEED_BUCKET || viewer === author) return false;
  return (await env.FEED_BUCKET.head(blockKey(viewer, author))) != null;
}

export async function putWorldStory(
  env: Env,
  author: string,
  input: { id: string; name: string; caption: string; bytes: Uint8Array; acceptRules?: boolean },
): Promise<{ ok: true; item: WorldMeta } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!AUTHOR_RE.test(author) || !WORLD_ID_RE.test(input.id)) return { ok: false, status: 400, c: "bad_world" };
  if (input.acceptRules) await acceptWorldRules(env, author);
  if (!(await hasAcceptedWorldRules(env, author))) return { ok: false, status: 403, c: "world_rules_required" };
  if (input.bytes.byteLength === 0 || input.bytes.byteLength > WORLD_MAX_BYTES) return { ok: false, status: 413, c: "too_large" };
  if (!isJpeg(input.bytes)) return { ok: false, status: 400, c: "bad_world" };
  if ((await dailyCount(env, author)) >= WORLD_DAILY_LIMIT) return { ok: false, status: 429, c: "world_daily_limit" };
  if (await env.FEED_BUCKET.head(itemKey(input.id))) return { ok: false, status: 409, c: "world_exists" };
  const createdAt = Date.now();
  const item: WorldMeta = {
    id: input.id,
    author,
    name: input.name.trim().slice(0, 40) || "KODE",
    caption: input.caption.trim().slice(0, 280),
    createdAt,
    expiresAt: createdAt + WORLD_TTL_MS,
  };
  await env.FEED_BUCKET.put(itemKey(input.id), input.bytes, {
    customMetadata: {
      author,
      name: item.name,
      caption: item.caption,
      createdAt: String(item.createdAt),
      expiresAt: String(item.expiresAt),
    },
  });
  await env.FEED_BUCKET.put(timeKey(createdAt, input.id), new Uint8Array([1]), {
    customMetadata: { id: input.id, author, expiresAt: String(item.expiresAt) },
  });
  await bumpDaily(env, author);
  return { ok: true, item };
}

async function readMeta(env: Env, id: string): Promise<WorldMeta | null> {
  if (!env.FEED_BUCKET || !WORLD_ID_RE.test(id)) return null;
  if (await env.FEED_BUCKET.head(hiddenKey(id))) return null;
  const head = await env.FEED_BUCKET.head(itemKey(id));
  if (!head) return null;
  const expiresAt = Number(head.customMetadata?.expiresAt ?? "0");
  if (!Number.isFinite(expiresAt) || expiresAt <= Date.now()) {
    await deleteWorldStory(env, head.customMetadata?.author ?? "", id, true);
    return null;
  }
  return {
    id,
    author: head.customMetadata?.author ?? "",
    name: head.customMetadata?.name ?? "KODE",
    caption: head.customMetadata?.caption ?? "",
    createdAt: Number(head.customMetadata?.createdAt ?? "0"),
    expiresAt,
  };
}

export async function getWorldStory(
  env: Env,
  viewer: string,
  id: string,
): Promise<{ ok: true; item: WorldMeta; bytes: Uint8Array } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  const meta = await readMeta(env, id);
  if (!meta) return { ok: false, status: 404, c: "world_missing" };
  if (await isWorldBlocked(env, viewer, meta.author)) return { ok: false, status: 404, c: "world_missing" };
  const object = await env.FEED_BUCKET.get(itemKey(id));
  if (!object) return { ok: false, status: 404, c: "world_missing" };
  return { ok: true, item: meta, bytes: new Uint8Array(await object.arrayBuffer()) };
}

export async function listWorldStories(
  env: Env,
  viewer: string,
  cursor?: string,
  limit = 8,
): Promise<{ ok: true; items: WorldMeta[]; nextCursor: string | null } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  const items: WorldMeta[] = [];
  let next = cursor;
  let guard = 0;
  while (items.length < limit && guard < 8) {
    guard += 1;
    const listed = await listPrefix(env, "world/time/", next, 40);
    for (const object of listed.objects) {
      const id = object.customMetadata?.id ?? object.key.split("/").pop() ?? "";
      const meta = await readMeta(env, id);
      if (!meta) continue;
      if (await isWorldBlocked(env, viewer, meta.author)) continue;
      items.push(meta);
      if (items.length >= limit) break;
    }
    next = listed.truncated ? listed.cursor : undefined;
    if (!listed.truncated) break;
  }
  return { ok: true, items, nextCursor: next ?? null };
}

export async function deleteWorldStory(
  env: Env,
  actor: string,
  id: string,
  force = false,
): Promise<{ ok: true } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!WORLD_ID_RE.test(id)) return { ok: false, status: 400, c: "bad_world" };
  const head = await env.FEED_BUCKET.head(itemKey(id));
  if (!head) return { ok: false, status: 404, c: "world_missing" };
  const author = head.customMetadata?.author ?? "";
  if (!force && actor !== author) return { ok: false, status: 403, c: "world_forbidden" };
  const createdAt = Number(head.customMetadata?.createdAt ?? "0");
  await env.FEED_BUCKET.delete(itemKey(id));
  if (Number.isFinite(createdAt) && createdAt > 0) await env.FEED_BUCKET.delete(timeKey(createdAt, id));
  await env.FEED_BUCKET.delete(hiddenKey(id));
  return { ok: true };
}

export async function reportWorldStory(
  env: Env,
  reporter: string,
  id: string,
  reason: string,
): Promise<{ ok: true; hidden: boolean } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!WORLD_ID_RE.test(id) || !REASONS.has(reason)) return { ok: false, status: 400, c: "bad_world" };
  const meta = await readMeta(env, id);
  if (!meta) return { ok: false, status: 404, c: "world_missing" };
  if (meta.author === reporter) return { ok: false, status: 403, c: "world_self_report" };
  if (await env.FEED_BUCKET.head(reportKey(id, reporter))) return { ok: false, status: 409, c: "duplicate_report" };
  await env.FEED_BUCKET.put(reportKey(id, reporter), new Uint8Array([1]), {
    customMetadata: { reason, reporter, id },
  });
  let reports = 0;
  let cursor: string | undefined;
  do {
    const listed = await listPrefix(env, `world/report/${id}/`, cursor);
    reports += listed.objects.length;
    cursor = listed.truncated ? listed.cursor : undefined;
  } while (cursor);
  if (reports >= WORLD_HIDE_AFTER_REPORTS) {
    await env.FEED_BUCKET.put(hiddenKey(id), new Uint8Array([1]), {
      customMetadata: { expiresAt: String(meta.expiresAt) },
    });
    const createdAt = meta.createdAt;
    if (createdAt > 0) await env.FEED_BUCKET.delete(timeKey(createdAt, id));
    return { ok: true, hidden: true };
  }
  return { ok: true, hidden: false };
}

/**
 * Reports for friends-feed posts/stories and for a user. Feed content is end-to-end encrypted,
 * so only the item id, the stored author, the reporter and the reason are recorded.
 */
export async function reportContent(
  env: Env,
  reporter: string,
  scope: "feed" | "user",
  id: string,
  reason: string,
): Promise<{ ok: true; hidden: boolean } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!REASONS.has(reason)) return { ok: false, status: 400, c: "bad_report" };
  let target = id;
  let author: string;
  let kind: string = scope;
  if (scope === "feed") {
    if (!FEED_ID_RE.test(id)) return { ok: false, status: 400, c: "bad_report" };
    const head = await env.FEED_BUCKET.head(feedObjectKey(id));
    if (!head) return { ok: false, status: 404, c: "feed_missing" };
    kind = head.customMetadata?.kind ?? "";
    author = (head.customMetadata?.author ?? "").toLowerCase();
    if ((kind !== "post" && kind !== "story") || !AUTHOR_RE.test(author)) return { ok: false, status: 400, c: "bad_report" };
  } else {
    target = id.trim().toLowerCase();
    if (!AUTHOR_RE.test(target)) return { ok: false, status: 400, c: "bad_report" };
    author = target;
  }
  if (author === reporter.toLowerCase()) return { ok: false, status: 403, c: "self_report" };
  const key = `report/${scope}/${target}/${reporter}`;
  if (await env.FEED_BUCKET.head(key)) return { ok: false, status: 409, c: "duplicate_report" };
  await env.FEED_BUCKET.put(key, new Uint8Array([1]), {
    // Not named "author": deleteAuthorFeed removes every object whose author metadata matches a deleted account.
    customMetadata: { scope, kind, id: target, target: author, reporter, reason, at: String(Date.now()) },
  });
  return { ok: true, hidden: false };
}

export async function setWorldBlock(
  env: Env,
  blocker: string,
  target: string,
  blocked: boolean,
): Promise<{ ok: true } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!AUTHOR_RE.test(target) || blocker === target) return { ok: false, status: 400, c: "bad_world" };
  if (blocked) {
    await env.FEED_BUCKET.put(blockKey(blocker, target), new Uint8Array([1]), {
      customMetadata: { blocker, target },
    });
  } else {
    await env.FEED_BUCKET.delete(blockKey(blocker, target));
  }
  return { ok: true };
}

export async function listWorldBlocks(
  env: Env,
  blocker: string,
): Promise<{ ok: true; blocked: string[] } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  const blocked: string[] = [];
  let cursor: string | undefined;
  do {
    const listed = await listPrefix(env, `world/block/${blocker}/`, cursor);
    for (const object of listed.objects) {
      const target = object.key.split("/").pop() ?? "";
      if (AUTHOR_RE.test(target)) blocked.push(target);
    }
    cursor = listed.truncated ? listed.cursor : undefined;
  } while (cursor);
  return { ok: true, blocked };
}

// ---- KODE World story Sparks -------------------------------------------------
// Each World Spark is stored on its own, keyed by the story author, so it keeps
// counting after the story expires, is deleted or is hidden by reports.
// 5 World Sparks = 1 Spark point (see score.ts).

export type WorldSparkInfo = { sparkCount: number; sparkedByMe: boolean };

function worldSparkPrefix(author: string, id?: string): string {
  return id ? `worldspark/${author}/${id}/` : `worldspark/${author}/`;
}

function worldSparkKey(author: string, id: string, actor: string): string {
  return `worldspark/${author}/${id}/${actor}`;
}

export async function countWorldSparks(env: Env, author: string): Promise<number> {
  if (!env.FEED_BUCKET || !AUTHOR_RE.test(author)) return 0;
  let count = 0;
  let cursor: string | undefined;
  do {
    const listed = await listPrefix(env, worldSparkPrefix(author), cursor, 500);
    for (const object of listed.objects) {
      const actor = object.key.split("/").pop() ?? "";
      if (!AUTHOR_RE.test(actor) || actor === author) continue;
      count += 1;
    }
    cursor = listed.truncated ? listed.cursor : undefined;
  } while (cursor);
  return count;
}

export async function worldSparkInfo(env: Env, viewer: string, author: string, id: string): Promise<WorldSparkInfo> {
  const normViewer = viewer.trim().toLowerCase();
  const normAuthor = author.trim().toLowerCase();
  if (!env.FEED_BUCKET || !AUTHOR_RE.test(normAuthor) || !WORLD_ID_RE.test(id)) return { sparkCount: 0, sparkedByMe: false };
  let sparkCount = 0;
  let sparkedByMe = false;
  let cursor: string | undefined;
  do {
    const listed = await listPrefix(env, worldSparkPrefix(normAuthor, id), cursor, 500);
    for (const object of listed.objects) {
      const actor = (object.key.split("/").pop() ?? "").trim().toLowerCase();
      if (!AUTHOR_RE.test(actor) || actor === normAuthor) continue;
      sparkCount += 1;
      if (actor === normViewer) sparkedByMe = true;
    }
    cursor = listed.truncated ? listed.cursor : undefined;
  } while (cursor);
  return { sparkCount, sparkedByMe };
}

export async function addWorldSpark(
  env: Env,
  actor: string,
  id: string,
): Promise<{ ok: true; author: string; sparkCount: number; sparkedByMe: true } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  const normActor = actor.trim().toLowerCase();
  if (!AUTHOR_RE.test(normActor) || !WORLD_ID_RE.test(id)) return { ok: false, status: 400, c: "bad_world" };
  const meta = await readMeta(env, id);
  if (!meta) return { ok: false, status: 404, c: "world_missing" };
  const normAuthor = meta.author.trim().toLowerCase();
  if (!AUTHOR_RE.test(normAuthor)) return { ok: false, status: 404, c: "world_missing" };
  if (normAuthor === normActor) return { ok: false, status: 403, c: "self_spark" };
  if ((await isWorldBlocked(env, normActor, normAuthor)) || (await isWorldBlocked(env, normAuthor, normActor))) {
    return { ok: false, status: 404, c: "world_missing" };
  }
  const key = worldSparkKey(normAuthor, id, normActor);
  if (await env.FEED_BUCKET.head(key)) return { ok: false, status: 409, c: "duplicate_spark" };
  const wrote = await env.FEED_BUCKET.put(key, new Uint8Array([1]), {
    onlyIf: { etagDoesNotMatch: "*" },
    customMetadata: { kind: "world_spark", actor: normActor, author: normAuthor, item: id, at: String(Date.now()) },
  });
  if (!wrote) return { ok: false, status: 409, c: "duplicate_spark" };
  const info = await worldSparkInfo(env, normActor, normAuthor, id);
  return { ok: true, author: normAuthor, sparkCount: info.sparkCount, sparkedByMe: true };
}
