import type { Env } from "./env";

const AUTHOR_RE = /^[0-9a-f]{64}$/;
const REASONS = new Set(["uygunsuz", "taciz", "spam", "siddet", "diger"]);

/** Records a user report. Feed and World scopes are retired with those surfaces. */
export async function reportUser(
  env: Env,
  reporter: string,
  id: string,
  reason: string,
): Promise<{ ok: true; hidden: boolean } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!REASONS.has(reason)) return { ok: false, status: 400, c: "bad_report" };
  const target = id.trim().toLowerCase();
  if (!AUTHOR_RE.test(target)) return { ok: false, status: 400, c: "bad_report" };
  if (target === reporter.toLowerCase()) return { ok: false, status: 403, c: "self_report" };
  const key = `report/user/${target}/${reporter}`;
  if (await env.FEED_BUCKET.head(key)) return { ok: false, status: 409, c: "duplicate_report" };
  await env.FEED_BUCKET.put(key, new Uint8Array([1]), {
    customMetadata: { scope: "user", kind: "user", id: target, target, reporter, reason, at: String(Date.now()) },
  });
  return { ok: true, hidden: false };
}
