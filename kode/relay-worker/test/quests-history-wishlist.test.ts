import { describe, expect, it } from "vitest";
import { SELF } from "cloudflare:test";
import {
  RECURRING_ALAN_LIVE_QUEST_ID,
  RECURRING_INVITES_QUEST_ID,
  RECURRING_VOICE_CALL_QUEST_ID,
  STARTER_ALAN_QUEST_ID,
  STARTER_INVITE_QUEST_ID,
  STARTER_SOCIAL_INVITE_QUEST_ID,
  computeLevel,
  recurringTarget,
} from "../src/quests";
import { SPARK_AVATAR_ITEM, SPARK_AVATAR_MISTIK_ITEM, SPARK_AVATAR_MISTIK_PRICE, SPARK_AVATAR_PRICE } from "../src/sparkstore";
import { makeIdentity, signedJson } from "./helpers";

async function identityHex(publicKey: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", publicKey);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function registerUser(
  id: Awaited<ReturnType<typeof makeIdentity>>,
  username: string,
  invitedBy?: string,
) {
  const hex = await identityHex(id.publicKey);
  const body: Record<string, unknown> = {
    username,
    auth: "a".repeat(44),
    blob: "b".repeat(44),
    identity: hex,
    agreementPub: "c".repeat(44),
    signingPub: "d".repeat(44),
    displayName: username,
    inbox: hex,
  };
  if (invitedBy) body.invitedBy = invitedBy;
  let lastError: unknown;
  for (let attempt = 0; attempt < 4; attempt += 1) {
    try {
      const res = await SELF.fetch("https://relay.test/v1/account/register", {
        method: "POST",
        headers: { "content-type": "application/json", "cf-ipcountry": "TR", "cf-connecting-ip": "203.0.113.42", "x-kode-client": "3" },
        body: JSON.stringify(body),
      });
      return { res, hex };
    } catch (error) {
      lastError = error;
      if (!String(error).includes("invalidating this Durable Object")) throw error;
      await new Promise((r) => setTimeout(r, 40 * (attempt + 1)));
    }
  }
  throw lastError;
}

describe("Quests, profile levels, Spark history, and wishlist", () => {
  it("computes profile levels and escalating recurring targets cleanly", () => {
    expect(computeLevel(0)).toMatchObject({ level: 1, currentLevelXP: 0, nextLevelXP: 150 });
    expect(computeLevel(150)).toMatchObject({ level: 2, currentLevelXP: 0, nextLevelXP: 250 });
    expect(computeLevel(400)).toMatchObject({ level: 3, currentLevelXP: 0, nextLevelXP: 350 });
    expect(recurringTarget(RECURRING_INVITES_QUEST_ID, 1)).toBe(1);
    expect(recurringTarget(RECURRING_INVITES_QUEST_ID, 2)).toBe(3);
    expect(recurringTarget(RECURRING_INVITES_QUEST_ID, 10)).toBe(150);
    expect(recurringTarget(RECURRING_ALAN_LIVE_QUEST_ID, 1)).toBe(15);
    expect(recurringTarget(RECURRING_VOICE_CALL_QUEST_ID, 1)).toBe(10);
  });

  it("credits referral registration, blocks self-invite, and unlocks Classic Spark via quest", async () => {
    const inviter = await makeIdentity();
    const invitee = await makeIdentity();

    // Self-invite on own username must NOT credit
    const selfReg = await registerUser(inviter, "inviter_one", "inviter_one");
    expect(selfReg.res.status).toBe(200);

    const beforeState = await signedJson(inviter, "/v1/quests/state", {});
    if (beforeState.status === 503) return;
    expect(beforeState.status).toBe(200);
    const before = (await beforeState.json()) as {
      referralCount: number;
      quests: { id: string; claimable: boolean }[];
    };
    expect(before.referralCount).toBe(0);
    expect(before.quests.find((q) => q.id === STARTER_INVITE_QUEST_ID)?.claimable).toBe(false);

    // Cannot claim before referral exists
    const earlyClaim = await signedJson(inviter, "/v1/quests/claim", { questId: STARTER_INVITE_QUEST_ID });
    expect(earlyClaim.status).toBe(409);

    // Invitee registers with @inviter_one
    const invitedReg = await registerUser(invitee, "invitee_one", "@inviter_one");
    expect(invitedReg.res.status).toBe(200);
    const invitedJson = (await invitedReg.res.json()) as { ok: boolean; referralApplied?: boolean };
    expect(invitedJson.ok).toBe(true);
    expect(invitedJson.referralApplied).toBe(true);

    // Inviter now has 1 referral and can claim Classic Spark
    const claimRes = await signedJson(inviter, "/v1/quests/claim", { questId: STARTER_INVITE_QUEST_ID });
    expect(claimRes.status).toBe(200);
    const claimed = (await claimRes.json()) as {
      alreadyClaimed: boolean;
      rewardXP: number;
      unlockedItemId?: string;
      state: { level: number; xp: number; referralCount: number };
      store: { owned: string[]; balance: number };
    };
    expect(claimed.alreadyClaimed).toBe(false);
    expect(claimed.rewardXP).toBe(150);
    expect(claimed.unlockedItemId).toBe(SPARK_AVATAR_ITEM);
    expect(claimed.state.level).toBe(2);
    expect(claimed.store.owned).toContain(SPARK_AVATAR_ITEM);

    // Duplicate claim is idempotent and does not double-award XP
    const replay = await signedJson(inviter, "/v1/quests/claim", { questId: STARTER_INVITE_QUEST_ID });
    expect(replay.status).toBe(200);
    const replayJson = (await replay.json()) as { alreadyClaimed: boolean; state: { xp: number } };
    expect(replayJson.alreadyClaimed).toBe(true);
    expect(replayJson.state.xp).toBe(150);
  });

  it("preserves existing Classic Spark ownership and awards bonus Spark on invite quest", async () => {
    const owner = await makeIdentity();
    const actor = await makeIdentity();
    const invitee = await makeIdentity();

    await registerUser(owner, "classic_owner");

    // Earn the store price from quests and buy Classic Spark first
    const state = await signedJson(owner, "/v1/quests/state", {});
    if (state.status === 503) return;
    await signedJson(owner, "/v1/quests/event", { event: "alan_created" });
    await signedJson(owner, "/v1/quests/event", { event: "social_invite_completed" });
    await signedJson(owner, "/v1/quests/event", { event: "alan_live_seconds", seconds: 900, sessionId: "classic-alan-0001" });
    expect((await signedJson(owner, "/v1/quests/claim", { questId: STARTER_ALAN_QUEST_ID })).status).toBe(200);
    expect((await signedJson(owner, "/v1/quests/claim", { questId: STARTER_SOCIAL_INVITE_QUEST_ID })).status).toBe(200);
    expect((await signedJson(owner, "/v1/quests/claim", { questId: RECURRING_ALAN_LIVE_QUEST_ID, tier: 1 })).status).toBe(200);
    const bought = await signedJson(owner, "/v1/store/purchase", { item: SPARK_AVATAR_ITEM, requestId: "req-own-classic1" });
    expect(bought.status).toBe(200);

    // Now invite someone and claim starter invite quest -> keeps ownership + gets +1 Spark
    await registerUser(invitee, "classic_friend", "classic_owner");
    const claim = await signedJson(owner, "/v1/quests/claim", { questId: STARTER_INVITE_QUEST_ID });
    expect(claim.status).toBe(200);
    const body = (await claim.json()) as { rewardSparks: number; store: { owned: string[]; balance: number } };
    expect(body.rewardSparks).toBe(1);
    expect(body.store.owned).toContain(SPARK_AVATAR_ITEM);
    expect(body.store.balance).toBe(1);
  });

  it("handles starter & recurring quests, deduplicates time sessions, tracks Spark history & wishlist", async () => {
    const user = await makeIdentity();
    const stateCheck = await signedJson(user, "/v1/quests/state", {});
    if (stateCheck.status === 503) return;

    // Report Alan creation and social invite
    await signedJson(user, "/v1/quests/event", { event: "alan_created" });
    await signedJson(user, "/v1/quests/event", { event: "social_invite_completed" });
    expect((await signedJson(user, "/v1/quests/event", { event: "world_story" })).status).toBe(400);

    // Report Alan live time (15 min = 900s) twice with same sessionId -> counted once!
    const s1 = await signedJson(user, "/v1/quests/event", {
      event: "alan_live_seconds",
      seconds: 900,
      sessionId: "alan-sess-0001",
    });
    expect(s1.status).toBe(200);
    const s1Dup = await signedJson(user, "/v1/quests/event", {
      event: "alan_live_seconds",
      seconds: 900,
      sessionId: "alan-sess-0001",
    });
    const dupState = (await s1Dup.json()) as { alanLiveSeconds: number };
    expect(dupState.alanLiveSeconds).toBe(900);

    // Report basic voice call time (10 min = 600s)
    await signedJson(user, "/v1/quests/event", {
      event: "voice_call_seconds",
      seconds: 600,
      sessionId: "call-sess-0001",
    });

    // Claim starter Alan quest -> +1 Spark, +100 XP
    const claimAlan = await signedJson(user, "/v1/quests/claim", { questId: STARTER_ALAN_QUEST_ID });
    expect(claimAlan.status).toBe(200);
    const claimAlanJson = (await claimAlan.json()) as { rewardSparks: number; store: { balance: number } };
    expect(claimAlanJson.rewardSparks).toBe(1);
    expect(claimAlanJson.store.balance).toBe(1);

    // Claim recurring Alan live tier 1 -> escalates to tier 2 (target 45 min)
    const claimLive = await signedJson(user, "/v1/quests/claim", { questId: RECURRING_ALAN_LIVE_QUEST_ID, tier: 1 });
    expect(claimLive.status).toBe(200);
    const liveJson = (await claimLive.json()) as {
      state: { quests: { id: string; tier: number; target: number }[] };
      store: { balance: number };
    };
    const nextLive = liveJson.state.quests.find((q) => q.id === RECURRING_ALAN_LIVE_QUEST_ID);
    expect(nextLive?.tier).toBe(2);
    expect(nextLive?.target).toBe(45);
    expect(liveJson.store.balance).toBe(2);

    // Claim recurring voice call tier 1 -> escalates to tier 2 (target 30 min)
    const claimVoice = await signedJson(user, "/v1/quests/claim", { questId: RECURRING_VOICE_CALL_QUEST_ID, tier: 1 });
    expect(claimVoice.status).toBe(200);
    const voiceJson = (await claimVoice.json()) as {
      state: { quests: { id: string; tier: number; target: number }[] };
    };
    const nextVoice = voiceJson.state.quests.find((q) => q.id === RECURRING_VOICE_CALL_QUEST_ID);
    expect(nextVoice?.tier).toBe(2);
    expect(nextVoice?.target).toBe(30);

    // Add Mıstık to wishlist
    const wishAdd = await signedJson(user, "/v1/store/wishlist", { action: "toggle", item: SPARK_AVATAR_MISTIK_ITEM });
    expect(wishAdd.status).toBe(200);
    expect(((await wishAdd.json()) as { wishlist: string[] }).wishlist).toEqual([SPARK_AVATAR_MISTIK_ITEM]);

    // Buy Mıstık using quest-earned Sparks -> automatically removed from wishlist!
    const buy = await signedJson(user, "/v1/store/purchase", {
      item: SPARK_AVATAR_MISTIK_ITEM,
      requestId: "req-quest-buy-01",
    });
    expect(buy.status).toBe(200);
    const buyJson = (await buy.json()) as { owned: string[]; wishlist: string[]; balance: number };
    expect(buyJson.owned).toContain(SPARK_AVATAR_MISTIK_ITEM);
    expect(buyJson.wishlist).toEqual([]);
    expect(buyJson.balance).toBe(3 - SPARK_AVATAR_MISTIK_PRICE);

    // Verify Spark history contains both earned quest rewards and store purchase
    const histRes = await signedJson(user, "/v1/store/history", {});
    expect(histRes.status).toBe(200);
    const hist = (await histRes.json()) as {
      entries: { kind: string; direction: string; amount: number; itemId?: string }[];
      balance: number;
      spent: number;
    };
    expect(hist.spent).toBe(SPARK_AVATAR_MISTIK_PRICE);
    expect(hist.balance).toBe(3 - SPARK_AVATAR_MISTIK_PRICE);
    expect(hist.entries.some((e) => e.kind === "quest_reward" && e.direction === "earned")).toBe(true);
    expect(hist.entries.some((e) => e.kind === "store_purchase" && e.direction === "spent" && e.itemId === SPARK_AVATAR_MISTIK_ITEM)).toBe(true);

    // Starter social invite stays claimable. The World story quest is gone.
    const claimSocial = await signedJson(user, "/v1/quests/claim", { questId: STARTER_SOCIAL_INVITE_QUEST_ID });
    expect(claimSocial.status).toBe(200);
    expect((await signedJson(user, "/v1/quests/claim", { questId: "starter_world_story" })).status).toBe(400);
  });
});
