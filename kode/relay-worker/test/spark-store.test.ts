import { describe, expect, it } from "vitest";
import type { Env } from "../src/env";
import {
  SPARK_AVATAR_DUMAN_ITEM,
  SPARK_AVATAR_DUMAN_PRICE,
  SPARK_AVATAR_ITEM,
  SPARK_AVATAR_MISTIK_ITEM,
  SPARK_AVATAR_MISTIK_PRICE,
  SPARK_AVATAR_PERA_ITEM,
  SPARK_AVATAR_KAPTAN_ITEM,
  SPARK_AVATAR_PERA_PRICE,
  SPARK_AVATAR_KAPTAN_PRICE,
  SPARK_AVATAR_OZEL_PRICE_FINAL,
  SPARK_AVATAR_LOP_ITEM,
  SPARK_AVATAR_LOP_PRICE,
  SPARK_AVATAR_MINDER_ITEM,
  SPARK_AVATAR_MINDER_PRICE,
  SPARK_AVATAR_SAKAL_ITEM,
  SPARK_AVATAR_SAKAL_PRICE,
  SPARK_AVATAR_PRICE,
} from "../src/sparkstore";
import { makeIdentity, signedJson } from "./helpers";

async function identityHex(publicKey: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", publicKey);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

type QuestState = {
  alanLiveSeconds: number;
  voiceCallSeconds: number;
  quests: { id: string; claimable: boolean; tier: number; target: number; rewardSparks: number }[];
};

async function questState(author: Awaited<ReturnType<typeof makeIdentity>>): Promise<QuestState> {
  const res = await signedJson(author, "/v1/quests/state", {});
  expect(res.status).toBe(200);
  return (await res.json()) as QuestState;
}

async function sparkBalance(author: Awaited<ReturnType<typeof makeIdentity>>): Promise<number> {
  const res = await signedJson(author, "/v1/store/inventory", {});
  expect(res.status).toBe(200);
  return ((await res.json()) as { balance: number }).balance;
}

/** Adds exactly one store price of Spark from quest rewards, including a second grant on the same account. */
async function grantSpark(author: Awaited<ReturnType<typeof makeIdentity>>, _actor: Awaited<ReturnType<typeof makeIdentity>>, item: string) {
  const probe = await signedJson(author, "/v1/quests/state", {});
  if (probe.status === 503) return false;
  expect(probe.status).toBe(200);
  const start = await sparkBalance(author);
  await signedJson(author, "/v1/quests/event", { event: "alan_created" });
  await signedJson(author, "/v1/quests/event", { event: "social_invite_completed" });
  let session = 0;
  while ((await sparkBalance(author)) < start + SPARK_AVATAR_PRICE) {
    session += 1;
    if (session > 24) throw new Error(`could not grant Sparks for ${item}`);
    const state = await questState(author);
    const ready = state.quests.find((quest) => quest.claimable && quest.rewardSparks > 0);
    if (ready) {
      const claim = await signedJson(author, "/v1/quests/claim", { questId: ready.id, tier: ready.tier });
      expect(claim.status).toBe(200);
      continue;
    }
    // Later Alan tiers need more minutes than one UTC day allows, so voice time fills the rest.
    const before = state.alanLiveSeconds;
    const alan = await signedJson(author, "/v1/quests/event", {
      event: "alan_live_seconds",
      seconds: 3600,
      sessionId: `grant-a-${item}-${session}`,
    });
    expect(alan.status).toBe(200);
    const afterAlan = ((await alan.json()) as QuestState).alanLiveSeconds;
    if (afterAlan > before) continue;
    const voice = await signedJson(author, "/v1/quests/event", {
      event: "voice_call_seconds",
      seconds: 3600,
      sessionId: `grant-v-${item}-${session}`,
    });
    expect(voice.status).toBe(200);
  }
  return true;
}

describe("Spark store purchases", () => {
  it("rejects a purchase with no Sparks and keeps ownership server-side", async () => {
    const buyer = await makeIdentity();
    const inventory = await signedJson(buyer, "/v1/store/inventory", {});
    if (inventory.status === 503) {
      expect(((await inventory.json()) as { c: string }).c).toBe("feed_unavailable");
      return;
    }
    expect(inventory.status).toBe(200);
    const empty = (await inventory.json()) as { balance: number; owned: string[]; catalog: { id: string; price: number }[] };
    expect(empty.balance).toBe(0);
    expect(empty.owned).toEqual([]);
    expect(SPARK_AVATAR_PRICE).toBe(3);
    expect(empty.catalog).toEqual([
      { id: SPARK_AVATAR_ITEM, price: SPARK_AVATAR_PRICE },
      { id: SPARK_AVATAR_MISTIK_ITEM, price: SPARK_AVATAR_MISTIK_PRICE },
      { id: SPARK_AVATAR_DUMAN_ITEM, price: SPARK_AVATAR_DUMAN_PRICE },
      { id: SPARK_AVATAR_PERA_ITEM, price: SPARK_AVATAR_PERA_PRICE },
      { id: SPARK_AVATAR_KAPTAN_ITEM, price: SPARK_AVATAR_KAPTAN_PRICE },
      { id: SPARK_AVATAR_LOP_ITEM, price: SPARK_AVATAR_LOP_PRICE },
      { id: SPARK_AVATAR_MINDER_ITEM, price: SPARK_AVATAR_MINDER_PRICE },
      { id: SPARK_AVATAR_SAKAL_ITEM, price: SPARK_AVATAR_SAKAL_PRICE },
    ]);

    const broke = await signedJson(buyer, "/v1/store/purchase", { item: SPARK_AVATAR_ITEM, requestId: "req-broke-01" });
    expect(broke.status).toBe(402);
    expect(((await broke.json()) as { c: string }).c).toBe("insufficient_sparks");
  });

  it("spends Sparks once, stays owned, and is idempotent", async () => {
    const author = await makeIdentity();
    const actor = await makeIdentity();
    const ready = await grantSpark(author, actor, "storeparent00001");
    if (!ready) return;

    const first = await signedJson(author, "/v1/store/purchase", { item: SPARK_AVATAR_ITEM, requestId: "req-buy-0001" });
    expect(first.status).toBe(200);
    const bought = (await first.json()) as { alreadyOwned: boolean; balance: number; owned: string[] };
    expect(bought.alreadyOwned).toBe(false);
    expect(bought.owned).toContain(SPARK_AVATAR_ITEM);
    expect(bought.balance).toBe(0);

    const replay = await signedJson(author, "/v1/store/purchase", { item: SPARK_AVATAR_ITEM, requestId: "req-buy-0001" });
    expect(replay.status).toBe(200);
    expect(((await replay.json()) as { balance: number }).balance).toBe(0);

    const again = await signedJson(author, "/v1/store/purchase", { item: SPARK_AVATAR_ITEM, requestId: "req-buy-0002" });
    expect(again.status).toBe(200);
    const owned = (await again.json()) as { alreadyOwned: boolean; balance: number; owned: string[] };
    expect(owned.alreadyOwned).toBe(true);
    expect(owned.balance).toBe(0);
    expect(owned.owned).toContain(SPARK_AVATAR_ITEM);

    const score = await signedJson(author, "/v1/score/get", {});
    expect(score.status).toBe(200);
    const points = (await score.json()) as { points: number; earned: number; spent: number };
    expect(points.earned).toBe(SPARK_AVATAR_PRICE);
    expect(points.spent).toBe(SPARK_AVATAR_PRICE);
    expect(points.points).toBe(0);

    const unknown = await signedJson(author, "/v1/store/purchase", { item: "gold_frame", requestId: "req-buy-0003" });
    expect(unknown.status).toBe(400);
  });

  it("enforces Sparks and persists ownership for Mıstık animated avatar bundle", async () => {
    const buyer = await makeIdentity();
    const actor = await makeIdentity();

    const broke = await signedJson(buyer, "/v1/store/purchase", { item: SPARK_AVATAR_MISTIK_ITEM, requestId: "req-mistik-broke" });
    if (broke.status === 503) return;
    expect(broke.status).toBe(402);

    const ready = await grantSpark(buyer, actor, "mistikparent0001");
    if (!ready) return;

    const buy = await signedJson(buyer, "/v1/store/purchase", { item: SPARK_AVATAR_MISTIK_ITEM, requestId: "req-mistik-0001" });
    expect(buy.status).toBe(200);
    const bought = (await buy.json()) as { alreadyOwned: boolean; balance: number; owned: string[] };
    expect(bought.alreadyOwned).toBe(false);
    expect(bought.balance).toBe(0);
    expect(bought.owned).toContain(SPARK_AVATAR_MISTIK_ITEM);

    const inv = await signedJson(buyer, "/v1/store/inventory", {});
    expect(inv.status).toBe(200);
    const snap = (await inv.json()) as { balance: number; owned: string[] };
    expect(snap.owned).toContain(SPARK_AVATAR_MISTIK_ITEM);
    expect(snap.balance).toBe(0);
  });

  it("keeps Duman and Pera purchases strictly independent at 3 Spark each", async () => {
    const author = await makeIdentity();
    const actor = await makeIdentity();
    const ready = await grantSpark(author, actor, "storeparentduman1");
    if (!ready) return;

    const buyDuman = await signedJson(author, "/v1/store/purchase", {
      item: SPARK_AVATAR_DUMAN_ITEM,
      requestId: "req-duman-0001",
    });
    expect(buyDuman.status).toBe(200);
    const dumanRes = (await buyDuman.json()) as { owned: string[]; balance: number };
    expect(dumanRes.owned).toEqual([SPARK_AVATAR_DUMAN_ITEM]);
    expect(dumanRes.balance).toBe(0);

    // Owning Duman must NOT unlock Pera or Mistik, and buying Pera with 0 Sparks fails
    const buyPeraBroke = await signedJson(author, "/v1/store/purchase", {
      item: SPARK_AVATAR_PERA_ITEM,
      requestId: "req-pera-broke1",
    });
    expect(buyPeraBroke.status).toBe(402);

    // Earn 3 more Sparks and buy Pera independently
    await grantSpark(author, actor, "storeparentpera02");
    const buyPera = await signedJson(author, "/v1/store/purchase", {
      item: SPARK_AVATAR_PERA_ITEM,
      requestId: "req-pera-0001",
    });
    expect(buyPera.status).toBe(200);
    const peraRes = (await buyPera.json()) as { owned: string[]; balance: number };
    expect(peraRes.owned).toEqual([SPARK_AVATAR_DUMAN_ITEM, SPARK_AVATAR_PERA_ITEM]);
    expect(peraRes.balance).toBe(0);

    // Earn 3 more Sparks and buy Kaptan. Unknown catalog ids stay unsellable.
    await grantSpark(author, actor, "storeparentkaptan01");
    const buyKaptan = await signedJson(author, "/v1/store/purchase", {
      item: SPARK_AVATAR_KAPTAN_ITEM,
      requestId: "req-kaptan-0001",
    });
    expect(buyKaptan.status).toBe(200);
    const kaptanRes = (await buyKaptan.json()) as { owned: string[]; balance: number };
    expect(kaptanRes.owned).toContain(SPARK_AVATAR_KAPTAN_ITEM);
    const buyUnknown = await signedJson(author, "/v1/store/purchase", {
      item: "spark_avatar_unknown",
      requestId: "req-unknown-0001",
    });
    expect(buyUnknown.status).toBe(400);
  });

  it("ignores unknown owned items already stored for an account", async () => {
    const { env } = await import("cloudflare:test");
    const bucket = (env as unknown as Env).FEED_BUCKET;
    if (!bucket) return;
    const author = await makeIdentity();
    const authorHex = await identityHex(author.publicKey);
    const inventory = await signedJson(author, "/v1/store/inventory", {});
    if (inventory.status === 503) return;
    expect(inventory.status).toBe(200);
    await bucket.put(`store/own/${authorHex}/spark_avatar_yanki`, "1");
    await bucket.put(`store/own/${authorHex}/${SPARK_AVATAR_MISTIK_ITEM}`, "1");
    const after = await signedJson(author, "/v1/store/inventory", {});
    expect(after.status).toBe(200);
    const body = (await after.json()) as { owned: string[] };
    expect(body.owned).toEqual([SPARK_AVATAR_MISTIK_ITEM]);
    expect(body.owned).not.toContain("spark_avatar_yanki");
  });

  it("sells the three ÖZEL characters independently at the test price", async () => {
    expect(SPARK_AVATAR_OZEL_PRICE_FINAL).toBe(75);
    const author = await makeIdentity();
    const actor = await makeIdentity();
    const items = [
      [SPARK_AVATAR_LOP_ITEM, SPARK_AVATAR_LOP_PRICE],
      [SPARK_AVATAR_MINDER_ITEM, SPARK_AVATAR_MINDER_PRICE],
      [SPARK_AVATAR_SAKAL_ITEM, SPARK_AVATAR_SAKAL_PRICE],
    ] as const;
    const owned: string[] = [];
    for (const [index, [item, price]] of items.entries()) {
      expect(price).toBe(3);
      const ready = await grantSpark(author, actor, `storeparentozel0${index}`);
      if (!ready) return;
      const buy = await signedJson(author, "/v1/store/purchase", { item, requestId: `req-ozel-000${index}` });
      expect(buy.status).toBe(200);
      const res = (await buy.json()) as { owned: string[]; balance: number };
      owned.push(item);
      expect([...res.owned].sort()).toEqual([...owned].sort());
      expect(res.balance).toBe(0);
    }
  });
});
