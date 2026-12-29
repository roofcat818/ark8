import type { Env } from "./env";
import { readScore, WORLD_SPARKS_PER_POINT } from "./score";
import { readQuestBonusSparks } from "./quests";

const AUTHOR_RE = /^[0-9a-f]{64}$/;
const REQUEST_RE = /^[A-Za-z0-9_-]{8,64}$/;

export const SPARK_AVATAR_ITEM = "spark_avatar";
export const SPARK_AVATAR_MISTIK_ITEM = "spark_avatar_mistik";
export const SPARK_AVATAR_DUMAN_ITEM = "spark_avatar_duman";
export const SPARK_AVATAR_PERA_ITEM = "spark_avatar_pera";
export const SPARK_AVATAR_KAPTAN_ITEM = "spark_avatar_kaptan";
export const SPARK_AVATAR_YANKI_ITEM = "spark_avatar_yanki";
export const SPARK_AVATAR_LOP_ITEM = "spark_avatar_lop";
export const SPARK_AVATAR_MINDER_ITEM = "spark_avatar_minder";
export const SPARK_AVATAR_SAKAL_ITEM = "spark_avatar_sakal";
export const SPARK_AVATAR_PRICE_FINAL = 50;
export const SPARK_AVATAR_PRICE_TEST = 1;
/** Active store price. Test builds spend 1 Spark; shipping price is 50. */
export const SPARK_AVATAR_PRICE = SPARK_AVATAR_PRICE_TEST;
export const SPARK_AVATAR_MISTIK_PRICE = SPARK_AVATAR_PRICE_TEST;
export const SPARK_AVATAR_DUMAN_PRICE = SPARK_AVATAR_PRICE_TEST;
export const SPARK_AVATAR_PERA_PRICE = SPARK_AVATAR_PRICE_TEST;
export const SPARK_AVATAR_KAPTAN_PRICE = SPARK_AVATAR_PRICE_TEST;
export const SPARK_AVATAR_YANKI_PRICE = SPARK_AVATAR_PRICE_TEST;
/** ÖZEL tier shipping price. Test builds spend 1 Spark. */
export const SPARK_AVATAR_OZEL_PRICE_FINAL = 75;
export const SPARK_AVATAR_LOP_PRICE = SPARK_AVATAR_PRICE_TEST;
export const SPARK_AVATAR_MINDER_PRICE = SPARK_AVATAR_PRICE_TEST;
export const SPARK_AVATAR_SAKAL_PRICE = SPARK_AVATAR_PRICE_TEST;

const CATALOG: Record<string, number> = {
  [SPARK_AVATAR_ITEM]: SPARK_AVATAR_PRICE,
  [SPARK_AVATAR_MISTIK_ITEM]: SPARK_AVATAR_MISTIK_PRICE,
  [SPARK_AVATAR_DUMAN_ITEM]: SPARK_AVATAR_DUMAN_PRICE,
  [SPARK_AVATAR_PERA_ITEM]: SPARK_AVATAR_PERA_PRICE,
  [SPARK_AVATAR_KAPTAN_ITEM]: SPARK_AVATAR_KAPTAN_PRICE,
  [SPARK_AVATAR_YANKI_ITEM]: SPARK_AVATAR_YANKI_PRICE,
  [SPARK_AVATAR_LOP_ITEM]: SPARK_AVATAR_LOP_PRICE,
  [SPARK_AVATAR_MINDER_ITEM]: SPARK_AVATAR_MINDER_PRICE,
  [SPARK_AVATAR_SAKAL_ITEM]: SPARK_AVATAR_SAKAL_PRICE,
};

export type StoreSnapshot = {
  balance: number;
  earned: number;
  spent: number;
  /** Exact totals in fifths of a Spark point (KODE World Sparks count 1 fifth each). */
  balanceFifths: number;
  earnedFifths: number;
  worldSparks: number;
  questSparks: number;
  owned: string[];
  wishlist: string[];
  catalog: { id: string; price: number }[];
};

function ownKey(identity: string, item: string): string {
  return `store/own/${identity}/${item}`;
}

function spendKey(identity: string, requestId: string): string {
  return `store/spend/${identity}/${requestId}`;
}

function requestKey(identity: string, requestId: string): string {
  return `store/req/${identity}/${requestId}`;
}

function lockKey(identity: string): string {
  return `store/lock/${identity}`;
}

function wishlistKey(identity: string): string {
  return `store/wishlist/${identity}`;
}

export async function readWishlist(env: Env, identity: string): Promise<string[]> {
  if (!env.FEED_BUCKET || !AUTHOR_RE.test(identity)) return [];
  const obj = await env.FEED_BUCKET.get(wishlistKey(identity));
  if (!obj) return [];
  try {
    const raw = (await obj.json()) as unknown;
    if (!Array.isArray(raw)) return [];
    const seen = new Set<string>();
    const clean: string[] = [];
    for (const item of raw) {
      if (typeof item === "string" && item in CATALOG && !seen.has(item)) {
        seen.add(item);
        clean.push(item);
      }
    }
    return clean;
  } catch {
    return [];
  }
}

export async function updateWishlist(
  env: Env,
  identity: string,
  action: string,
  item?: string,
): Promise<{ ok: true; wishlist: string[] } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!AUTHOR_RE.test(identity)) return { ok: false, status: 400, c: "bad_store" };
  const [current, owned] = await Promise.all([readWishlist(env, identity), readOwned(env, identity)]);
  const ownedSet = new Set(owned);
  if (action === "get") {
    return { ok: true, wishlist: current.filter((id) => !ownedSet.has(id)) };
  }
  if (!item || !(item in CATALOG)) return { ok: false, status: 400, c: "bad_store" };
  let next = current.filter((id) => !ownedSet.has(id));
  if (action === "add") {
    if (!ownedSet.has(item) && !next.includes(item)) next.push(item);
  } else if (action === "remove") {
    next = next.filter((id) => id !== item);
  } else if (action === "toggle") {
    if (next.includes(item)) {
      next = next.filter((id) => id !== item);
    } else if (!ownedSet.has(item)) {
      next.push(item);
    }
  } else {
    return { ok: false, status: 400, c: "bad_store" };
  }
  await env.FEED_BUCKET.put(wishlistKey(identity), JSON.stringify(next), {
    customMetadata: { updatedAt: String(Date.now()) },
  });
  return { ok: true, wishlist: next };
}

async function listPrefix(env: Env, prefix: string): Promise<R2Object[]> {
  if (!env.FEED_BUCKET) return [];
  const objects: R2Object[] = [];
  let cursor: string | undefined;
  do {
    const listed = await env.FEED_BUCKET.list({ prefix, cursor, limit: 200 });
    objects.push(...listed.objects);
    cursor = listed.truncated ? listed.cursor : undefined;
  } while (cursor);
  return objects;
}

export async function readSpent(env: Env, identity: string): Promise<number> {
  if (!env.FEED_BUCKET || !AUTHOR_RE.test(identity)) return 0;
  let spent = 0;
  for (const item of await listPrefix(env, `store/spend/${identity}/`)) {
    const meta = item.customMetadata ?? (await env.FEED_BUCKET.head(item.key))?.customMetadata;
    let amount = Number(meta?.amount ?? "");
    if (!Number.isFinite(amount) || amount <= 0) {
      const stored = await env.FEED_BUCKET.get(item.key);
      amount = stored ? Number(await stored.text()) : 0;
    }
    if (Number.isFinite(amount) && amount > 0) spent += amount;
  }
  return spent;
}

export async function readOwned(env: Env, identity: string): Promise<string[]> {
  if (!env.FEED_BUCKET || !AUTHOR_RE.test(identity)) return [];
  const owned: string[] = [];
  for (const item of await listPrefix(env, `store/own/${identity}/`)) {
    const id = item.key.split("/").pop() ?? "";
    if (id) owned.push(id);
  }
  return owned.sort();
}

export async function readStore(env: Env, identity: string): Promise<{ ok: true } & StoreSnapshot | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!AUTHOR_RE.test(identity)) return { ok: false, status: 400, c: "bad_store" };
  const score = await readScore(env, identity);
  if (!score.ok) return score;
  const [spent, owned, questSparks, rawWishlist] = await Promise.all([
    readSpent(env, identity),
    readOwned(env, identity),
    readQuestBonusSparks(env, identity),
    readWishlist(env, identity),
  ]);
  const ownedSet = new Set(owned);
  const wishlist = rawWishlist.filter((id) => !ownedSet.has(id));
  const earnedFifths = score.fifths + questSparks * WORLD_SPARKS_PER_POINT;
  const earned = Math.floor(earnedFifths / WORLD_SPARKS_PER_POINT);
  const balanceFifths = Math.max(0, earnedFifths - spent * WORLD_SPARKS_PER_POINT);
  return {
    ok: true,
    earned,
    spent,
    // Whole spendable points only; the fractional remainder is reported in balanceFifths.
    balance: Math.floor(balanceFifths / WORLD_SPARKS_PER_POINT),
    balanceFifths,
    earnedFifths,
    worldSparks: score.worldSparks,
    questSparks,
    owned,
    wishlist,
    catalog: Object.entries(CATALOG).map(([id, price]) => ({ id, price })),
  };
}

async function acquireLock(env: Env, identity: string): Promise<boolean> {
  if (!env.FEED_BUCKET) return false;
  const key = lockKey(identity);
  for (let attempt = 0; attempt < 8; attempt += 1) {
    const existing = await env.FEED_BUCKET.head(key);
    const stamped = Number(existing?.customMetadata?.at ?? "0");
    if (existing && Date.now() - stamped < 8_000) {
      await new Promise((resolve) => setTimeout(resolve, 40));
      continue;
    }
    if (existing) await env.FEED_BUCKET.delete(key);
    const wrote = await env.FEED_BUCKET.put(key, new Uint8Array([1]), {
      onlyIf: { etagDoesNotMatch: "*" },
      customMetadata: { at: String(Date.now()) },
    });
    if (wrote) return true;
    await new Promise((resolve) => setTimeout(resolve, 40));
  }
  return false;
}

async function releaseLock(env: Env, identity: string): Promise<void> {
  if (!env.FEED_BUCKET) return;
  await env.FEED_BUCKET.delete(lockKey(identity));
}

export async function purchaseItem(
  env: Env,
  identity: string,
  item: string,
  requestId: string,
): Promise<
  | { ok: true; alreadyOwned: boolean; snapshot: StoreSnapshot }
  | { ok: false; status: number; c: string }
> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!AUTHOR_RE.test(identity) || !REQUEST_RE.test(requestId) || !(item in CATALOG)) {
    return { ok: false, status: 400, c: "bad_store" };
  }
  const prior = await env.FEED_BUCKET.get(requestKey(identity, requestId));
  if (prior) {
    const snapshot = await readStore(env, identity);
    if (!snapshot.ok) return snapshot;
    const stored = (await prior.json()) as { alreadyOwned?: boolean };
    return { ok: true, alreadyOwned: stored.alreadyOwned === true, snapshot };
  }
  if (!(await acquireLock(env, identity))) return { ok: false, status: 409, c: "store_busy" };
  try {
    const again = await env.FEED_BUCKET.get(requestKey(identity, requestId));
    if (again) {
      const snapshot = await readStore(env, identity);
      if (!snapshot.ok) return snapshot;
      const stored = (await again.json()) as { alreadyOwned?: boolean };
      return { ok: true, alreadyOwned: stored.alreadyOwned === true, snapshot };
    }
    const ownedHead = await env.FEED_BUCKET.head(ownKey(identity, item));
    if (ownedHead) {
      const snapshot = await readStore(env, identity);
      if (!snapshot.ok) return snapshot;
      await env.FEED_BUCKET.put(requestKey(identity, requestId), JSON.stringify({ alreadyOwned: true, item }), {
        customMetadata: { item, requestId },
      });
      return { ok: true, alreadyOwned: true, snapshot };
    }
    const before = await readStore(env, identity);
    if (!before.ok) return before;
    const price = CATALOG[item]!;
    if (before.balance < price) return { ok: false, status: 402, c: "insufficient_sparks" };
    const spendWrote = await env.FEED_BUCKET.put(spendKey(identity, requestId), String(price), {
      onlyIf: { etagDoesNotMatch: "*" },
      customMetadata: { item, amount: String(price), requestId },
    });
    if (!spendWrote) {
      const snapshot = await readStore(env, identity);
      if (!snapshot.ok) return snapshot;
      return { ok: true, alreadyOwned: snapshot.owned.includes(item), snapshot };
    }
    await env.FEED_BUCKET.put(ownKey(identity, item), new Uint8Array([1]), {
      customMetadata: { item, requestId, price: String(price) },
    });
    const after = await readStore(env, identity);
    if (!after.ok) return after;
    if (after.spent * WORLD_SPARKS_PER_POINT > after.earnedFifths) {
      await env.FEED_BUCKET.delete(spendKey(identity, requestId));
      await env.FEED_BUCKET.delete(ownKey(identity, item));
      return { ok: false, status: 402, c: "insufficient_sparks" };
    }
    await env.FEED_BUCKET.put(requestKey(identity, requestId), JSON.stringify({ alreadyOwned: false, item }), {
      customMetadata: { item, requestId },
    });
    if (after.wishlist.includes(item)) {
      await updateWishlist(env, identity, "remove", item).catch(() => undefined);
    }
    return { ok: true, alreadyOwned: false, snapshot: { ...after, wishlist: after.wishlist.filter((id) => id !== item) } };
  } finally {
    await releaseLock(env, identity);
  }
}
