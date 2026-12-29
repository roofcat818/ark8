import type { Env } from "./env";
import { WORLD_SPARKS_PER_POINT } from "./score";

const AUTHOR_RE = /^[0-9a-f]{64}$/;
const SESSION_RE = /^[A-Za-z0-9_.:-]{6,64}$/;
const MAX_SESSION_SECONDS = 3600; // 1 hour max per single reported session
const MAX_DAILY_SECONDS = 6 * 3600; // 6 hours max per UTC day per activity

export const STARTER_INVITE_QUEST_ID = "starter_invite_register";
export const STARTER_ALAN_QUEST_ID = "starter_create_alan";
export const STARTER_SOCIAL_INVITE_QUEST_ID = "starter_first_invite";
export const STARTER_WORLD_STORY_QUEST_ID = "starter_world_story";

export const RECURRING_INVITES_QUEST_ID = "recurring_invites";
export const RECURRING_ALAN_LIVE_QUEST_ID = "recurring_alan_live";
export const RECURRING_VOICE_CALL_QUEST_ID = "recurring_voice_call";

export type QuestKind = "starter" | "recurring";

export type QuestItemSnapshot = {
  id: string;
  kind: QuestKind;
  title: string;
  subtitle: string;
  unit: "count" | "minutes";
  tier: number;
  progress: number;
  target: number;
  claimable: boolean;
  claimed: boolean;
  rewardXP: number;
  rewardSparks: number;
  rewardItemId?: string;
};

export type ProfileLevelInfo = {
  level: number;
  xp: number;
  currentLevelXP: number;
  nextLevelXP: number;
  progress: number;
};

export type QuestStateSnapshot = {
  level: number;
  xp: number;
  currentLevelXP: number;
  nextLevelXP: number;
  progress: number;
  referralCount: number;
  alanLiveSeconds: number;
  voiceCallSeconds: number;
  claimableCount: number;
  quests: QuestItemSnapshot[];
};

type StoredQuestLedger = {
  xp: number;
  alanCreated: boolean;
  socialInviteCompleted: boolean;
  worldStoryShared: boolean;
  alanLiveSeconds: number;
  voiceCallSeconds: number;
  dailyAlanDay?: string;
  dailyAlanSeconds?: number;
  dailyVoiceDay?: string;
  dailyVoiceSeconds?: number;
  claimed: Record<string, number>;
};

export type SparkHistoryEntry = {
  id: string;
  kind: "feed_spark" | "world_spark" | "quest_reward" | "store_purchase" | "quest_unlock";
  direction: "earned" | "spent";
  amount: number;
  amountFifths: number;
  label: string;
  detail: string;
  itemId?: string;
  questId?: string;
  at: number;
};

const INVITE_TARGETS = [1, 3, 5, 10, 15, 25, 40, 60, 100];
const ALAN_MINUTE_TARGETS = [15, 45, 120, 240, 480, 900, 1500, 2400];
const VOICE_MINUTE_TARGETS = [10, 30, 90, 180, 360, 720, 1200, 2000];

export function recurringTarget(questId: string, tier: number): number {
  const safeTier = Math.max(1, Math.floor(tier));
  if (questId === RECURRING_INVITES_QUEST_ID) {
    if (safeTier <= INVITE_TARGETS.length) return INVITE_TARGETS[safeTier - 1]!;
    return INVITE_TARGETS[INVITE_TARGETS.length - 1]! + (safeTier - INVITE_TARGETS.length) * 50;
  }
  if (questId === RECURRING_ALAN_LIVE_QUEST_ID) {
    if (safeTier <= ALAN_MINUTE_TARGETS.length) return ALAN_MINUTE_TARGETS[safeTier - 1]!;
    return ALAN_MINUTE_TARGETS[ALAN_MINUTE_TARGETS.length - 1]! + (safeTier - ALAN_MINUTE_TARGETS.length) * 900;
  }
  if (questId === RECURRING_VOICE_CALL_QUEST_ID) {
    if (safeTier <= VOICE_MINUTE_TARGETS.length) return VOICE_MINUTE_TARGETS[safeTier - 1]!;
    return VOICE_MINUTE_TARGETS[VOICE_MINUTE_TARGETS.length - 1]! + (safeTier - VOICE_MINUTE_TARGETS.length) * 800;
  }
  return 1;
}

export function xpForLevelStep(level: number): number {
  const safe = Math.max(1, Math.floor(level));
  return 150 + (safe - 1) * 100;
}

export function computeLevel(totalXP: number): ProfileLevelInfo {
  const xp = Math.max(0, Math.floor(totalXP));
  let level = 1;
  let remaining = xp;
  while (remaining >= xpForLevelStep(level)) {
    remaining -= xpForLevelStep(level);
    level += 1;
  }
  const nextLevelXP = xpForLevelStep(level);
  const progress = nextLevelXP > 0 ? Math.min(1, remaining / nextLevelXP) : 0;
  return { level, xp, currentLevelXP: remaining, nextLevelXP, progress };
}

function stateKey(identity: string): string {
  return `quest/state/${identity}`;
}

function lockKey(identity: string): string {
  return `quest/lock/${identity}`;
}

function refKey(inviter: string, invitee: string): string {
  return `quest/ref/${inviter}/${invitee}`;
}

function referredKey(invitee: string): string {
  return `quest/referred/${invitee}`;
}

function sessionKey(identity: string, kind: string, sessionId: string): string {
  return `quest/session/${identity}/${kind}/${sessionId}`;
}

function claimKey(identity: string, id: string): string {
  return `quest/claim/${identity}/${id}`;
}

function rewardKey(identity: string, id: string): string {
  return `quest/reward/${identity}/${id}`;
}

function defaultLedger(): StoredQuestLedger {
  return {
    xp: 0,
    alanCreated: false,
    socialInviteCompleted: false,
    worldStoryShared: false,
    alanLiveSeconds: 0,
    voiceCallSeconds: 0,
    claimed: {},
  };
}

function utcDayString(now = Date.now()): string {
  return new Date(now).toISOString().slice(0, 10);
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

async function acquireQuestLock(env: Env, identity: string): Promise<boolean> {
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

async function releaseQuestLock(env: Env, identity: string): Promise<void> {
  if (!env.FEED_BUCKET) return;
  await env.FEED_BUCKET.delete(lockKey(identity));
}

async function loadLedger(env: Env, identity: string): Promise<StoredQuestLedger> {
  if (!env.FEED_BUCKET) return defaultLedger();
  const obj = await env.FEED_BUCKET.get(stateKey(identity));
  if (!obj) return defaultLedger();
  try {
    const parsed = (await obj.json()) as Partial<StoredQuestLedger>;
    return {
      xp: typeof parsed.xp === "number" && Number.isFinite(parsed.xp) ? Math.max(0, Math.floor(parsed.xp)) : 0,
      alanCreated: parsed.alanCreated === true,
      socialInviteCompleted: parsed.socialInviteCompleted === true,
      worldStoryShared: parsed.worldStoryShared === true,
      alanLiveSeconds:
        typeof parsed.alanLiveSeconds === "number" && Number.isFinite(parsed.alanLiveSeconds)
          ? Math.max(0, Math.floor(parsed.alanLiveSeconds))
          : 0,
      voiceCallSeconds:
        typeof parsed.voiceCallSeconds === "number" && Number.isFinite(parsed.voiceCallSeconds)
          ? Math.max(0, Math.floor(parsed.voiceCallSeconds))
          : 0,
      dailyAlanDay: typeof parsed.dailyAlanDay === "string" ? parsed.dailyAlanDay : undefined,
      dailyAlanSeconds: typeof parsed.dailyAlanSeconds === "number" ? Math.max(0, Math.floor(parsed.dailyAlanSeconds)) : 0,
      dailyVoiceDay: typeof parsed.dailyVoiceDay === "string" ? parsed.dailyVoiceDay : undefined,
      dailyVoiceSeconds: typeof parsed.dailyVoiceSeconds === "number" ? Math.max(0, Math.floor(parsed.dailyVoiceSeconds)) : 0,
      claimed: parsed.claimed && typeof parsed.claimed === "object" ? { ...parsed.claimed } : {},
    };
  } catch {
    return defaultLedger();
  }
}

async function saveLedger(env: Env, identity: string, ledger: StoredQuestLedger): Promise<void> {
  if (!env.FEED_BUCKET) return;
  await env.FEED_BUCKET.put(stateKey(identity), JSON.stringify(ledger), {
    customMetadata: { updatedAt: String(Date.now()) },
  });
}

export async function countReferrals(env: Env, identity: string): Promise<number> {
  if (!env.FEED_BUCKET || !AUTHOR_RE.test(identity)) return 0;
  const items = await listPrefix(env, `quest/ref/${identity}/`);
  let count = 0;
  for (const item of items) {
    const invitee = item.key.split("/").pop() ?? "";
    if (AUTHOR_RE.test(invitee) && invitee !== identity) count += 1;
  }
  return count;
}

/**
 * Records a server-verified registration referral.
 * Guards against self-invites and duplicate credits per invitee.
 */
export async function recordReferralRegistration(
  env: Env,
  inviterIdentity: string,
  inviteeIdentity: string,
  inviteeUsername: string,
): Promise<boolean> {
  if (!env.FEED_BUCKET) return false;
  const inviter = inviterIdentity.trim().toLowerCase();
  const invitee = inviteeIdentity.trim().toLowerCase();
  if (!AUTHOR_RE.test(inviter) || !AUTHOR_RE.test(invitee) || inviter === invitee) return false;

  const marked = await env.FEED_BUCKET.put(
    referredKey(invitee),
    JSON.stringify({ inviter, invitee, inviteeUsername, at: Date.now() }),
    {
      onlyIf: { etagDoesNotMatch: "*" },
      customMetadata: { inviter, invitee, at: String(Date.now()) },
    },
  );
  if (!marked) return false;

  const credited = await env.FEED_BUCKET.put(
    refKey(inviter, invitee),
    JSON.stringify({ invitee, inviteeUsername, at: Date.now() }),
    {
      onlyIf: { etagDoesNotMatch: "*" },
      customMetadata: { inviter, invitee, at: String(Date.now()) },
    },
  );
  return Boolean(credited);
}

/**
 * Reads total whole Spark points awarded from claimed quests.
 */
export async function readQuestBonusSparks(env: Env, identity: string): Promise<number> {
  if (!env.FEED_BUCKET || !AUTHOR_RE.test(identity)) return 0;
  let bonus = 0;
  for (const item of await listPrefix(env, `quest/reward/${identity}/`)) {
    const rawMeta = item.customMetadata && Object.keys(item.customMetadata).length > 0 ? item.customMetadata : (await env.FEED_BUCKET.head(item.key))?.customMetadata;
    let amount = rawMeta?.sparks !== undefined ? Number(rawMeta.sparks) : NaN;
    if (!Number.isFinite(amount) || amount < 0) {
      const stored = await env.FEED_BUCKET.get(item.key);
      if (stored) {
        try {
          const parsed = (await stored.json()) as { sparks?: number };
          amount = Number(parsed.sparks ?? 0);
        } catch {
          amount = 0;
        }
      }
    }
    if (Number.isFinite(amount) && amount > 0) bonus += Math.floor(amount);
  }
  return bonus;
}

function nextUnclaimedTier(claimed: Record<string, number>, questId: string): number {
  let tier = 1;
  while (claimed[`${questId}_t${tier}`]) {
    tier += 1;
  }
  return tier;
}

function buildQuestItems(
  ledger: StoredQuestLedger,
  referralCount: number,
  ownsClassicSpark: boolean,
): QuestItemSnapshot[] {
  const starterInviteClaimed = Boolean(ledger.claimed[STARTER_INVITE_QUEST_ID]);
  const starterAlanClaimed = Boolean(ledger.claimed[STARTER_ALAN_QUEST_ID]);
  const starterSocialClaimed = Boolean(ledger.claimed[STARTER_SOCIAL_INVITE_QUEST_ID]);
  const starterWorldClaimed = Boolean(ledger.claimed[STARTER_WORLD_STORY_QUEST_ID]);

  const invTier = nextUnclaimedTier(ledger.claimed, RECURRING_INVITES_QUEST_ID);
  const invTarget = recurringTarget(RECURRING_INVITES_QUEST_ID, invTier);

  const alanMinutes = Math.floor(ledger.alanLiveSeconds / 60);
  const alanTier = nextUnclaimedTier(ledger.claimed, RECURRING_ALAN_LIVE_QUEST_ID);
  const alanTarget = recurringTarget(RECURRING_ALAN_LIVE_QUEST_ID, alanTier);

  const voiceMinutes = Math.floor(ledger.voiceCallSeconds / 60);
  const voiceTier = nextUnclaimedTier(ledger.claimed, RECURRING_VOICE_CALL_QUEST_ID);
  const voiceTarget = recurringTarget(RECURRING_VOICE_CALL_QUEST_ID, voiceTier);

  return [
    {
      id: STARTER_INVITE_QUEST_ID,
      kind: "starter",
      title: "Bir Arkadaşını KODE'ye Davet Et",
      subtitle: ownsClassicSpark
        ? "Davet ettiğin bir kişi KODE ADI'nla kayıt olunca +1 Spark ve XP kazan."
        : "Davet ettiğin bir kişi KODE ADI'nla kayıt olunca Klasik Spark avatarını aç.",
      unit: "count",
      tier: 1,
      progress: Math.min(1, referralCount),
      target: 1,
      claimable: !starterInviteClaimed && referralCount >= 1,
      claimed: starterInviteClaimed,
      rewardXP: 150,
      rewardSparks: ownsClassicSpark ? 1 : 0,
      rewardItemId: "spark_avatar",
    },
    {
      id: STARTER_ALAN_QUEST_ID,
      kind: "starter",
      title: "İlk Alanını Kur",
      subtitle: "Arkadaşların için kendi ilk Alan'ını oluştur.",
      unit: "count",
      tier: 1,
      progress: ledger.alanCreated ? 1 : 0,
      target: 1,
      claimable: !starterAlanClaimed && ledger.alanCreated,
      claimed: starterAlanClaimed,
      rewardXP: 100,
      rewardSparks: 1,
    },
    {
      id: STARTER_SOCIAL_INVITE_QUEST_ID,
      kind: "starter",
      title: "İlk Daveti Başarıyla Tamamla",
      subtitle: "İlk arkadaş veya Alan davetini tamamla.",
      unit: "count",
      tier: 1,
      progress: ledger.socialInviteCompleted || referralCount >= 1 ? 1 : 0,
      target: 1,
      claimable: !starterSocialClaimed && (ledger.socialInviteCompleted || referralCount >= 1),
      claimed: starterSocialClaimed,
      rewardXP: 100,
      rewardSparks: 1,
    },
    {
      id: STARTER_WORLD_STORY_QUEST_ID,
      kind: "starter",
      title: "KODE World Hikâyesi Paylaş",
      subtitle: "KODE World'de ilk hikâyeni paylaş.",
      unit: "count",
      tier: 1,
      progress: ledger.worldStoryShared ? 1 : 0,
      target: 1,
      claimable: !starterWorldClaimed && ledger.worldStoryShared,
      claimed: starterWorldClaimed,
      rewardXP: 100,
      rewardSparks: 1,
    },
    {
      id: RECURRING_INVITES_QUEST_ID,
      kind: "recurring",
      title: `Arkadaş Davet Et (Aşama ${invTier})`,
      subtitle: `KODE ADI'nla kayıt olan arkadaş sayısını ${invTarget} kişiye ulaştır.`,
      unit: "count",
      tier: invTier,
      progress: referralCount,
      target: invTarget,
      claimable: referralCount >= invTarget,
      claimed: false,
      rewardXP: 120 + invTier * 40,
      rewardSparks: invTier >= 5 ? 2 : 1,
    },
    {
      id: RECURRING_ALAN_LIVE_QUEST_ID,
      kind: "recurring",
      title: `Alan'da Canlı Vakit (Aşama ${alanTier})`,
      subtitle: `Alan ses odalarında toplam ${alanTarget} dakika canlı vakit geçir.`,
      unit: "minutes",
      tier: alanTier,
      progress: alanMinutes,
      target: alanTarget,
      claimable: alanMinutes >= alanTarget,
      claimed: false,
      rewardXP: 100 + alanTier * 35,
      rewardSparks: 1,
    },
    {
      id: RECURRING_VOICE_CALL_QUEST_ID,
      kind: "recurring",
      title: `Sesli Arama Süresi (Aşama ${voiceTier})`,
      subtitle: `Birebir sesli aramalarda toplam ${voiceTarget} dakika konuş.`,
      unit: "minutes",
      tier: voiceTier,
      progress: voiceMinutes,
      target: voiceTarget,
      claimable: voiceMinutes >= voiceTarget,
      claimed: false,
      rewardXP: 100 + voiceTier * 35,
      rewardSparks: 1,
    },
  ];
}

export async function readQuestState(
  env: Env,
  identity: string,
  ownsClassicSpark?: boolean,
): Promise<({ ok: true } & QuestStateSnapshot) | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!AUTHOR_RE.test(identity)) return { ok: false, status: 400, c: "bad_quest" };
  const [ledger, referralCount, classicHead] = await Promise.all([
    loadLedger(env, identity),
    countReferrals(env, identity),
    ownsClassicSpark === undefined ? env.FEED_BUCKET.head(`store/own/${identity}/spark_avatar`) : Promise.resolve(null),
  ]);
  const ownsClassic = ownsClassicSpark ?? Boolean(classicHead);
  const levelInfo = computeLevel(ledger.xp);
  const quests = buildQuestItems(ledger, referralCount, ownsClassic);
  const claimableCount = quests.filter((q) => q.claimable).length;
  return {
    ok: true,
    ...levelInfo,
    referralCount,
    alanLiveSeconds: ledger.alanLiveSeconds,
    voiceCallSeconds: ledger.voiceCallSeconds,
    claimableCount,
    quests,
  };
}

export type QuestEventInput = {
  event: string;
  seconds?: number;
  sessionId?: string;
};

export async function recordQuestEvent(
  env: Env,
  identity: string,
  input: QuestEventInput,
): Promise<({ ok: true } & QuestStateSnapshot) | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!AUTHOR_RE.test(identity)) return { ok: false, status: 400, c: "bad_quest" };
  const ev = input.event;
  if (
    ev !== "alan_created" &&
    ev !== "social_invite_completed" &&
    ev !== "world_story" &&
    ev !== "alan_live_seconds" &&
    ev !== "voice_call_seconds"
  ) {
    return { ok: false, status: 400, c: "bad_quest_event" };
  }

  if (!(await acquireQuestLock(env, identity))) return { ok: false, status: 409, c: "quest_busy" };
  try {
    const ledger = await loadLedger(env, identity);
    let dirty = false;

    if (ev === "alan_created" && !ledger.alanCreated) {
      ledger.alanCreated = true;
      dirty = true;
    } else if (ev === "social_invite_completed" && !ledger.socialInviteCompleted) {
      ledger.socialInviteCompleted = true;
      dirty = true;
    } else if (ev === "world_story" && !ledger.worldStoryShared) {
      ledger.worldStoryShared = true;
      dirty = true;
    } else if (ev === "alan_live_seconds" || ev === "voice_call_seconds") {
      const rawSec = typeof input.seconds === "number" && Number.isFinite(input.seconds) ? Math.floor(input.seconds) : 0;
      const clamped = Math.max(0, Math.min(MAX_SESSION_SECONDS, rawSec));
      const sid = typeof input.sessionId === "string" ? input.sessionId.trim() : "";
      if (clamped >= 10 && SESSION_RE.test(sid)) {
        const wroteSession = await env.FEED_BUCKET.put(
          sessionKey(identity, ev, sid),
          String(clamped),
          {
            onlyIf: { etagDoesNotMatch: "*" },
            customMetadata: { seconds: String(clamped), at: String(Date.now()) },
          },
        );
        if (wroteSession) {
          const today = utcDayString();
          if (ev === "alan_live_seconds") {
            const used = ledger.dailyAlanDay === today ? (ledger.dailyAlanSeconds ?? 0) : 0;
            const add = Math.max(0, Math.min(clamped, MAX_DAILY_SECONDS - used));
            if (add > 0) {
              ledger.alanLiveSeconds += add;
              ledger.dailyAlanDay = today;
              ledger.dailyAlanSeconds = used + add;
              dirty = true;
            }
          } else {
            const used = ledger.dailyVoiceDay === today ? (ledger.dailyVoiceSeconds ?? 0) : 0;
            const add = Math.max(0, Math.min(clamped, MAX_DAILY_SECONDS - used));
            if (add > 0) {
              ledger.voiceCallSeconds += add;
              ledger.dailyVoiceDay = today;
              ledger.dailyVoiceSeconds = used + add;
              dirty = true;
            }
          }
        }
      }
    }

    if (dirty) await saveLedger(env, identity, ledger);
    return readQuestState(env, identity);
  } finally {
    await releaseQuestLock(env, identity);
  }
}

export async function claimQuest(
  env: Env,
  identity: string,
  questId: string,
  requestedTier?: number,
): Promise<
  | {
      ok: true;
      alreadyClaimed: boolean;
      rewardXP: number;
      rewardSparks: number;
      unlockedItemId?: string;
      state: QuestStateSnapshot;
    }
  | { ok: false; status: number; c: string }
> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!AUTHOR_RE.test(identity) || !questId) return { ok: false, status: 400, c: "bad_quest" };
  if (!(await acquireQuestLock(env, identity))) return { ok: false, status: 409, c: "quest_busy" };
  try {
    const ledger = await loadLedger(env, identity);
    const referralCount = await countReferrals(env, identity);
    const ownsClassic = Boolean(await env.FEED_BUCKET.head(`store/own/${identity}/spark_avatar`));
    const items = buildQuestItems(ledger, referralCount, ownsClassic);
    const targetItem = items.find((q) => q.id === questId);
    if (!targetItem) return { ok: false, status: 400, c: "unknown_quest" };

    const effectiveTier = targetItem.kind === "recurring" ? targetItem.tier : 1;
    if (
      targetItem.kind === "recurring" &&
      typeof requestedTier === "number" &&
      Number.isFinite(requestedTier) &&
      Math.floor(requestedTier) < effectiveTier
    ) {
      // Idempotent replay of an already-claimed tier.
      const state = await readQuestState(env, identity, ownsClassic);
      if (!state.ok) return state;
      return { ok: true, alreadyClaimed: true, rewardXP: 0, rewardSparks: 0, state };
    }

    const idKey = targetItem.kind === "recurring" ? `${questId}_t${effectiveTier}` : questId;
    if (ledger.claimed[idKey]) {
      const state = await readQuestState(env, identity, ownsClassic);
      if (!state.ok) return state;
      return { ok: true, alreadyClaimed: true, rewardXP: 0, rewardSparks: 0, state };
    }

    if (!targetItem.claimable) {
      return { ok: false, status: 409, c: "quest_not_ready" };
    }

    const now = Date.now();
    const claimWritten = await env.FEED_BUCKET.put(
      claimKey(identity, idKey),
      JSON.stringify({ questId, tier: effectiveTier, at: now }),
      {
        onlyIf: { etagDoesNotMatch: "*" },
        customMetadata: { questId, tier: String(effectiveTier), at: String(now) },
      },
    );
    if (!claimWritten) {
      const state = await readQuestState(env, identity, ownsClassic);
      if (!state.ok) return state;
      return { ok: true, alreadyClaimed: true, rewardXP: 0, rewardSparks: 0, state };
    }

    let unlockedItemId: string | undefined;
    let sparksToGrant = targetItem.rewardSparks;
    if (questId === STARTER_INVITE_QUEST_ID) {
      if (!ownsClassic) {
        await env.FEED_BUCKET.put(`store/own/${identity}/spark_avatar`, new Uint8Array([1]), {
          customMetadata: { item: "spark_avatar", source: "quest", questId, at: String(now) },
        });
        unlockedItemId = "spark_avatar";
        sparksToGrant = 0;
      } else {
        // Preserve existing ownership and grant +1 Spark instead.
        sparksToGrant = 1;
      }
    }

    if (sparksToGrant > 0 || unlockedItemId) {
      await env.FEED_BUCKET.put(
        rewardKey(identity, idKey),
        JSON.stringify({
          questId,
          tier: effectiveTier,
          title: targetItem.title,
          sparks: sparksToGrant,
          unlockedItemId,
          at: now,
        }),
        {
          customMetadata: {
            questId,
            title: targetItem.title,
            sparks: String(sparksToGrant),
            unlockedItemId: unlockedItemId ?? "",
            at: String(now),
          },
        },
      );
    }

    ledger.xp += targetItem.rewardXP;
    ledger.claimed[idKey] = now;
    await saveLedger(env, identity, ledger);

    const nextState = await readQuestState(env, identity, ownsClassic || Boolean(unlockedItemId));
    if (!nextState.ok) return nextState;
    return {
      ok: true,
      alreadyClaimed: false,
      rewardXP: targetItem.rewardXP,
      rewardSparks: sparksToGrant,
      unlockedItemId,
      state: nextState,
    };
  } finally {
    await releaseQuestLock(env, identity);
  }
}

const ITEM_TITLES: Record<string, string> = {
  spark_avatar: "Klasik Spark Avatarı",
  spark_avatar_mistik: "Sparkle Mıstık",
  spark_avatar_duman: "Kibritçi Duman",
  spark_avatar_pera: "Tersyüz Pera",
  spark_avatar_kaptan: "Kaptan Tuş",
  spark_avatar_yanki: "Mavi Yankı",
  spark_avatar_lop: "Dilbaz Löp",
  spark_avatar_minder: "Minder Bey",
  spark_avatar_sakal: "Keyifçi Sakal",
};

export async function readSparkHistory(
  env: Env,
  identity: string,
  limit = 100,
): Promise<{ ok: true; entries: SparkHistoryEntry[] } | { ok: false; status: number; c: string }> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "feed_unavailable" };
  if (!AUTHOR_RE.test(identity)) return { ok: false, status: 400, c: "bad_store" };

  const [feedObjs, worldObjs, rewardObjs, spendObjs] = await Promise.all([
    listPrefix(env, `score/${identity}/`),
    listPrefix(env, `worldspark/${identity}/`),
    listPrefix(env, `quest/reward/${identity}/`),
    listPrefix(env, `store/spend/${identity}/`),
  ]);

  const entries: SparkHistoryEntry[] = [];

  for (const obj of feedObjs) {
    const actor = obj.key.split("/").pop() ?? "";
    if (!actor || actor === identity) continue;
    const at = obj.uploaded ? obj.uploaded.getTime() : Date.now();
    entries.push({
      id: `feed:${obj.key}`,
      kind: "feed_spark",
      direction: "earned",
      amount: 1,
      amountFifths: WORLD_SPARKS_PER_POINT,
      label: "Gönderi / Hikâye Spark'ı",
      detail: "Arkadaşından Spark kazandın",
      at,
    });
  }

  for (const obj of worldObjs) {
    const actor = obj.key.split("/").pop() ?? "";
    if (!AUTHOR_RE.test(actor) || actor === identity) continue;
    const at = obj.uploaded ? obj.uploaded.getTime() : Date.now();
    entries.push({
      id: `world:${obj.key}`,
      kind: "world_spark",
      direction: "earned",
      amount: 0,
      amountFifths: 1,
      label: "KODE World Spark'ı",
      detail: "5 World Spark = 1 Spark puanı",
      at,
    });
  }

  for (const obj of rewardObjs) {
    const meta = obj.customMetadata && Object.keys(obj.customMetadata).length > 0 ? obj.customMetadata : (await env.FEED_BUCKET.head(obj.key))?.customMetadata;
    const sparks = Math.max(0, Number(meta?.sparks ?? "0") || 0);
    const unlockedItemId = meta?.unlockedItemId || undefined;
    const title = meta?.title || "Görev Ödülü";
    const questId = meta?.questId || undefined;
    const at = Number(meta?.at ?? "0") || (obj.uploaded ? obj.uploaded.getTime() : Date.now());
    if (unlockedItemId) {
      entries.push({
        id: `qunlock:${obj.key}`,
        kind: "quest_unlock",
        direction: "earned",
        amount: 0,
        amountFifths: 0,
        label: ITEM_TITLES[unlockedItemId] ?? unlockedItemId,
        detail: `Görevle açıldı: ${title}`,
        itemId: unlockedItemId,
        questId,
        at,
      });
    }
    if (sparks > 0) {
      entries.push({
        id: `qreward:${obj.key}`,
        kind: "quest_reward",
        direction: "earned",
        amount: sparks,
        amountFifths: sparks * WORLD_SPARKS_PER_POINT,
        label: "Görev Ödülü",
        detail: title,
        questId,
        at,
      });
    }
  }

  for (const obj of spendObjs) {
    const meta = obj.customMetadata && Object.keys(obj.customMetadata).length > 0 ? obj.customMetadata : (await env.FEED_BUCKET.head(obj.key))?.customMetadata;
    const amount = Math.max(0, Number(meta?.amount ?? "0") || 0);
    const itemId = meta?.item || undefined;
    const at = obj.uploaded ? obj.uploaded.getTime() : Date.now();
    if (amount > 0) {
      entries.push({
        id: `spend:${obj.key}`,
        kind: "store_purchase",
        direction: "spent",
        amount,
        amountFifths: amount * WORLD_SPARKS_PER_POINT,
        label: itemId ? (ITEM_TITLES[itemId] ?? itemId) : "Mağaza Harcaması",
        detail: "Spark Mağazası satın alımı",
        itemId,
        at,
      });
    }
  }

  entries.sort((a, b) => b.at - a.at);
  return { ok: true, entries: entries.slice(0, Math.max(1, Math.min(200, limit))) };
}
