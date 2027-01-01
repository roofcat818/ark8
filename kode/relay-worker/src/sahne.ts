import type { Env } from "./env";

const AUTHOR_RE = /^[0-9a-f]{64}$/;
const POSE_RE = /^[A-Za-z0-9_.:-]{1,40}$/;
const IZ_MAX = 140;
const LIST_MAX = 40;

export type SahneIz = {
  id: string;
  from: string;
  pose: string;
  sentence: string;
  at: number;
};

function izKey(host: string, id: string): string {
  return `sahne/iz/${host}/${id}`;
}

function visitKey(visitor: string, host: string): string {
  return `sahne/visit/${visitor}/${host}`;
}

export async function recordSahneVisit(
  env: Env,
  visitor: string,
  host: string,
): Promise<{ ok: true } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!AUTHOR_RE.test(visitor) || !AUTHOR_RE.test(host) || visitor === host) return { ok: false, status: 400, c: "bad_sahne" };
  await env.FEED_BUCKET.put(visitKey(visitor, host), String(Date.now()), {
    customMetadata: { visitor, host, at: String(Date.now()) },
  });
  return { ok: true };
}

export async function putSahneIz(
  env: Env,
  from: string,
  host: string,
  pose: string,
  sentence: string,
): Promise<{ ok: true; item: SahneIz } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  const text = sentence.trim();
  if (!AUTHOR_RE.test(from) || !AUTHOR_RE.test(host) || from === host || !POSE_RE.test(pose) || text.length < 1 || text.length > IZ_MAX) {
    return { ok: false, status: 400, c: "bad_sahne" };
  }
  const item: SahneIz = {
    id: `${Date.now().toString(36)}${crypto.randomUUID().replace(/-/g, "").slice(0, 12)}`,
    from,
    pose,
    sentence: text,
    at: Date.now(),
  };
  await env.FEED_BUCKET.put(izKey(host, item.id), JSON.stringify(item), {
    customMetadata: { host, from, at: String(item.at) },
  });
  await recordSahneVisit(env, from, host);
  return { ok: true, item };
}

export async function listSahneIz(
  env: Env,
  host: string,
): Promise<{ ok: true; items: SahneIz[] } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!AUTHOR_RE.test(host)) return { ok: false, status: 400, c: "bad_sahne" };
  const listed = await env.FEED_BUCKET.list({ prefix: `sahne/iz/${host}/`, limit: LIST_MAX });
  const items: SahneIz[] = [];
  for (const object of listed.objects) {
    const stored = await env.FEED_BUCKET.get(object.key);
    if (!stored) continue;
    try {
      const parsed = JSON.parse(await stored.text()) as SahneIz;
      if (parsed && typeof parsed.sentence === "string" && typeof parsed.from === "string") items.push(parsed);
    } catch {
      /* skip a broken iz */
    }
  }
  items.sort((a, b) => b.at - a.at);
  return { ok: true, items };
}

export async function readSahneCember(
  env: Env,
  viewer: string,
  hosts: string[],
): Promise<{ ok: true; stages: { host: string; izCount: number; visitedAt: number | null; lastVisitByHost: number | null }[] } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!AUTHOR_RE.test(viewer)) return { ok: false, status: 400, c: "bad_sahne" };
  const unique = [...new Set(hosts.map((host) => host.trim().toLowerCase()).filter((host) => AUTHOR_RE.test(host) && host !== viewer))].slice(0, 40);
  const stages = [];
  for (const host of unique) {
    const listed = await listSahneIz(env, host);
    const visit = await env.FEED_BUCKET.get(visitKey(viewer, host));
    const hostVisit = await env.FEED_BUCKET.get(visitKey(host, viewer));
    stages.push({
      host,
      izCount: listed.ok ? listed.items.length : 0,
      visitedAt: visit ? Number(await visit.text()) || null : null,
      lastVisitByHost: hostVisit ? Number(await hostVisit.text()) || null : null,
    });
  }
  return { ok: true, stages };
}
