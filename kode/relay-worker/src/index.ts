import {
  CALL_AUDIO_MAX_BYTES,
  CALL_SIGNAL_MAX_BYTES,
  GROUP_MEMBERS_MAX,
  MAX_JSON_BYTES,
  ALAN_MEMBERS_MAX,
  ROOMS_PER_ALAN_MAX,
  ROOM_RE,
  SFU_JSON_MAX_BYTES,
  SIMULTANEOUS_CAMERAS_MAX,
  VOICE_PARTICIPANTS_MAX,
} from "./constants";
import { verifyRequestAuth } from "./auth";
import type { Env } from "./env";
import { MemoryCache } from "./cache";
import {
  isAllowedMusicURL,
  oembedEndpoint,
  parseOembed,
} from "./feeds";
import { getFeedObject, listFeedByAuthor, listFeedChildren, putFeedObject, type FeedKind } from "./feedstore";
import { dropAlanCover, getAlanCover, putAlanCover } from "./alancover";
import { addScore, readScore } from "./score";
import { purchaseItem, readStore, updateWishlist } from "./sparkstore";
import { claimQuest, readQuestState, readSparkHistory, recordQuestEvent, recordReferralRegistration } from "./quests";
import {
  deleteWorldStory,
  getWorldStory,
  listWorldBlocks,
  listWorldStories,
  addWorldSpark,
  worldSparkInfo,
  putWorldStory,
  reportContent,
  reportWorldStory,
  setWorldBlock,
} from "./world";
import {
  apnsConfigured,
  isCallID,
  isIdentityHex,
  isPushKind,
  normalizeEventId,
  normalizePushPrefs,
  normalizePushToken,
  normalizePreviewCipher,
  normalizePreviewField,
  normalizeThreadId,
  normalizeVoipToken,
  sendAlertPush,
  sendVoipPush,
  shouldDeliverPush,
  type PushKind,
  type PushPrefs,
} from "./apns";
import { regionAllowed } from "./geo";
import { AccountDirectory } from "./accounts";
import { RelayHubV3 } from "./hub";
import { NonceCache, TokenBucket } from "./limits";
import { CallRosterV3 } from "./roster";
import { sfuConfigured, sfuPublicError, sfuRequest } from "./sfu";
import { statusPage } from "./status";
import { mintTurnCredentials } from "./turn";
import { appleAppSiteAssociation, landingPage } from "./landing";
import { normalizeUsername } from "./accounts";
import { decodeBackupBlob, deleteVaultBackup, getVaultBackup, putVaultBackup } from "./vaultbackup";
import { ChatLogV1 } from "./chatlog";
import { chatHistoryEnabled, deleteAccountChats, handleChat } from "./chat";

export class RelayHubV4 extends RelayHubV3 {}
export class CallRosterV4 extends CallRosterV3 {}
export class AccountDirectoryV2 extends AccountDirectory {}
export { ChatLogV1 };

const ipBuckets = new TokenBucket(8, 240);
const identityBuckets = new TokenBucket(6, 180);
const callBuckets = new TokenBucket(50, 400);
const turnBuckets = new TokenBucket(0.3, 12);
const sfuBuckets = new TokenBucket(4, 40);
const nonces = new NonceCache();

const PUBLIC_GET = new Set([
  "/",
  "/health",
  "/v1/now-playing/oembed",
]);

const FEED_PATHS = new Set(["/v1/feed/put", "/v1/feed/get", "/v1/feed/list", "/v1/score/add", "/v1/score/get", "/v1/store/inventory", "/v1/store/purchase", "/v1/store/history", "/v1/store/wishlist", "/v1/quests/state", "/v1/quests/event", "/v1/quests/claim"]);
const ALAN_COVER_PATHS = new Set(["/v1/alan/cover/put", "/v1/alan/cover/get", "/v1/alan/cover/drop"]);

const WORLD_PATHS = new Set(["/v1/world/put", "/v1/world/get", "/v1/world/list", "/v1/world/delete", "/v1/world/report", "/v1/world/block", "/v1/world/unblock", "/v1/world/blocks", "/v1/world/spark"]);

const PUSH_PATHS = new Set(["/v1/push/register", "/v1/push/prefs", "/v1/push/notify"]);
const pushDedup = new MemoryCache<true>(600_000);

const SFU_PATHS = new Set([
  "/v1/sfu/status",
  "/v1/sfu/join",
  "/v1/sfu/push",
  "/v1/sfu/pull",
  "/v1/sfu/renegotiate",
  "/v1/sfu/close",
  "/v1/sfu/leave",
  "/v1/sfu/roster",
  "/v1/sfu/summary",
  "/v1/sfu/camera",
  "/v1/sfu/moderate",
  "/v1/sfu/self-mute",
]);

const HUB_PATHS = new Set([
  "/v1/send",
  "/v1/poll",
  "/v1/ack",
  "/v1/handshake/create",
  "/v1/handshake/claim",
  "/v1/handshake/poll",
  "/v1/inbox/purge",
  "/v1/call-audio",
  "/v1/call-signal",
  "/v1/debug/stats",
  "/v1/alan/put",
  "/v1/alan/take",
  "/v1/alan/drop",
  "/v1/circle/put",
  "/v1/circle/sync",
  "/v1/circle/cascade",
  "/v1/circle/moderate",
  "/v1/alan/kodi",
]);

export default {
  async fetch(request: Request, env: Env, ctx?: ExecutionContext): Promise<Response> {
    const url = new URL(request.url);
    const path = url.pathname === "" ? "/" : url.pathname;
    const ipKey = ipBucketKey(request);

    if (request.method === "GET" && (path === "/" || path === "")) {
      return new Response(statusPage(), {
        status: 200,
        headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" },
      });
    }
    if (request.method === "GET" && path === "/health") {
      return json(200, { ok: true });
    }
    if (request.method === "GET" && (path === "/.well-known/apple-app-site-association" || path === "/apple-app-site-association")) {
      return appleAppSiteAssociation();
    }
    if (request.method === "GET" && path.startsWith("/v1/public/profile/")) {
      const username = normalizeUsername(decodeURIComponent(path.slice("/v1/public/profile/".length)));
      if (!username) return json(404, { ok: false, c: "not_found" });
      const encoded = new TextEncoder().encode(JSON.stringify({ username }));
      const previewBody = encoded.buffer.slice(encoded.byteOffset, encoded.byteOffset + encoded.byteLength);
      return accountFetch(env, request, "/preview", previewBody as ArrayBuffer, "");
    }
    if (request.method === "GET" && (path.startsWith("/l/") || path.startsWith("/a/") || isProfilePath(path))) {
      return relayLanding(request, path, env);
    }
    if (request.method === "GET" && path.startsWith("/v1/public/alan/")) {
      const code = decodeURIComponent(path.slice("/v1/public/alan/".length)).toUpperCase().replace(/[^A-Z0-9]/g, "");
      if (code.length < 4 || code.length > 16) return json(400, { ok: false, c: "bad_invite" });
      const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(code));
      const slot = [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
      const hub = env.RELAY_HUB.get(env.RELAY_HUB.idFromName("hub"));
      return hub.fetch(`https://hub/v1/alan/peek?s=${slot}`);
    }

    if (!regionAllowed(request, env)) {
      return json(451, { ok: false, c: "region_not_allowed" });
    }

    if (!(await allowIp(env, ipKey))) {
      return json(429, { ok: false, c: "rate_limited" });
    }

    if (request.method === "GET" && PUBLIC_GET.has(path)) {
      return handlePublicGet(request, url, env);
    }

    if (request.headers.get("x-kode-client") !== "3") {
      return json(426, { ok: false, c: "client_upgrade_required" });
    }

    if (request.method === "POST" && path === "/v1/account/available") {
      if (!(await allowIp(env, ipKey))) return json(429, { ok: false, c: "rate_limited" });
      const availableBody = await readBody(request, 16_384);
      if (availableBody === null) return json(413, { ok: false, c: "too_large" });
      return accountFetch(env, request, "/available", availableBody, "");
    }

    if (request.method === "POST" && (path === "/v1/account/register" || path === "/v1/account/login")) {
      const body = await readBody(request, 16_384);
      if (body === null) return json(413, { ok: false, c: "too_large" });
      if (path.endsWith("/register")) {
        const parsedReq = parseJson(body);
        const regIdentity = typeof parsedReq.identity === "string" ? parsedReq.identity.toLowerCase() : "";
        const res = await accountFetch(env, request, "/register", body, "");
        if (res.status === 200) {
          try {
            const data = (await res.clone().json()) as { ok?: boolean; username?: string; inviterIdentity?: string };
            if (data.ok && data.inviterIdentity && regIdentity) {
              await recordReferralRegistration(env, data.inviterIdentity, regIdentity, data.username ?? "");
              return jsonBody(200, { ok: true, username: data.username, referralApplied: true });
            }
          } catch {
            // Preserve original registration response.
          }
        }
        return res;
      }
      return accountFetch(env, request, "/login", body, "");
    }

    const isWs = request.headers.get("Upgrade")?.toLowerCase() === "websocket" && path === "/v1/ws";
    const isTurn = request.method === "POST" && path === "/v1/turn-credentials";
    const isKlipyKey = request.method === "POST" && path === "/v1/klipy/key";
    const isSfu = request.method === "POST" && SFU_PATHS.has(path);
    const isFeed = request.method === "POST" && FEED_PATHS.has(path);
    const isAlanCover = request.method === "POST" && ALAN_COVER_PATHS.has(path);
    const isWorld = request.method === "POST" && WORLD_PATHS.has(path);
    const isHub = HUB_PATHS.has(path) || isWs;
    const isAccount = request.method === "POST" && (path === "/v1/account/lookup" || path === "/v1/account/password" || path === "/v1/account/delete" || path === "/v1/account/privacy" || path === "/v1/account/backup/put" || path === "/v1/account/backup/get" || path === "/v1/account/backup/delete");
    const isVoip = request.method === "POST" && (path === "/v1/voip/register" || path === "/v1/voip/wake");
    const isPush = request.method === "POST" && PUSH_PATHS.has(path);
    const isChat = request.method === "POST" && path.startsWith("/v1/chat/");
    if (!isHub && !isTurn && !isKlipyKey && !isSfu && !isFeed && !isAlanCover && !isWorld && !isAccount && !isVoip && !isPush && !isChat) {
      return new Response(null, { status: 404, headers: { "cache-control": "no-store" } });
    }

    const body = isWs ? new ArrayBuffer(0) : await readBody(request, bodyLimit(path, request.method));
    if (body === null) return json(413, { ok: false, c: "too_large" });

    const auth = await verifyRequestAuth(request, body);
    if (!auth.ok) return json(auth.status, { ok: false, c: auth.code });
    if (!(await identityRegistered(env, auth.identity))) {
      return json(401, { ok: false, c: "account_gone" });
    }

    const nonce = request.headers.get("x-kode-nonce") ?? "";
    if (!nonces.remember(`${auth.identity}:${nonce}`, 5 * 60 * 1000)) {
      return json(401, { ok: false, c: "replay" });
    }

    const callPath = path === "/v1/call-audio" || path === "/v1/call-signal";
    if (isTurn) {
      if (!(await allowTurn(env, auth.identity, ipKey))) return json(429, { ok: false, c: "rate_limited" });
      const minted = await mintTurnCredentials(env);
      return jsonBody(200, { ok: true, iceServers: minted.iceServers, turn: minted.turn, ttl: 3600 });
    }

    if (isKlipyKey) {
      if (!(await allowIdentity(env, auth.identity))) return json(429, { ok: false, c: "rate_limited" });
      const key = env.KLIPY_API_KEY?.trim() ?? "";
      if (!key) return json(503, { ok: false, c: "klipy_unavailable" });
      return jsonBody(200, { ok: true, key, ttl: 43_200 });
    }

    if (isSfu) {
      if (!(await allowSfu(env, auth.identity))) return json(429, { ok: false, c: "rate_limited" });
      return handleSfu(request, path, body, env, auth.identity);
    }

    if (isFeed) {
      if (!(await allowIdentity(env, auth.identity))) return json(429, { ok: false, c: "rate_limited" });
      return handleFeed(path, body, env, auth.identity);
    }

    if (isAlanCover) {
      if (!(await allowIdentity(env, auth.identity))) return json(429, { ok: false, c: "rate_limited" });
      return handleAlanCover(path, body, env, auth.identity);
    }

    if (isWorld) {
      if (!(await allowIdentity(env, auth.identity))) return json(429, { ok: false, c: "rate_limited" });
      return handleWorld(path, body, env, auth.identity, request);
    }

    if (isVoip) {
      if (!(await allowIdentity(env, auth.identity))) return json(429, { ok: false, c: "rate_limited" });
      return handleVoip(path, body, env, auth.identity, request);
    }

    if (isPush) {
      if (!(await allowIdentity(env, auth.identity))) return json(429, { ok: false, c: "rate_limited" });
      return handlePush(path, body, env, auth.identity, request);
    }

    if (isChat) {
      if (!(await allowIdentity(env, auth.identity))) return json(429, { ok: false, c: "rate_limited" });
      return handleChat(request, path, body, env, auth.identity);
    }

    if (isAccount) {
      if (!(await allowIdentity(env, auth.identity))) return json(429, { ok: false, c: "rate_limited" });
      if (path === "/v1/account/backup/put") {
        const parsed = parseJson(body);
        const blob = typeof parsed.blob === "string" ? parsed.blob : "";
        const expectedRev = typeof parsed.expectedRev === "number" ? parsed.expectedRev : undefined;
        const force = parsed.force === true;
        const stored = await putVaultBackup(env, auth.identity, blob, { expectedRev, force, mode: parsed.mode });
        if (!stored.ok) {
          return jsonBody(stored.status, {
            ok: false,
            c: stored.c,
            ...(stored.rev !== undefined ? { rev: stored.rev, updatedAt: stored.updatedAt } : {}),
          });
        }
        return jsonBody(200, { ok: true, rev: stored.rev, updatedAt: stored.updatedAt, mode: stored.mode });
      }
      if (path === "/v1/account/backup/get") {
        const got = await getVaultBackup(env, auth.identity);
        if (!got.ok) return json(got.status, { ok: false, c: got.c });
        if (!got.exists) return jsonBody(200, { ok: true, exists: false, rev: 0 });
        return jsonBody(200, {
          ok: true,
          exists: true,
          blob: got.blob,
          rev: got.rev,
          updatedAt: got.updatedAt,
          mode: got.mode,
        });
      }
      if (path === "/v1/account/backup/delete") {
        await deleteVaultBackup(env, auth.identity);
        return json(200, { ok: true });
      }
      const suffix = path.endsWith("/lookup") ? "/lookup" : path.endsWith("/password") ? "/password" : path.endsWith("/privacy") ? "/privacy" : path.endsWith("/available") ? "/available" : "/delete";
      if (suffix === "/password") {
        const parsed = parseJson(body);
        const backupBlob = typeof parsed.backupBlob === "string" ? parsed.backupBlob : "";
        if (backupBlob && !decodeBackupBlob(backupBlob)) {
          return json(400, { ok: false, c: "bad_backup" });
        }
        const changed = await accountFetch(env, request, suffix, body, auth.identity);
        if (changed.status === 200 && backupBlob) {
          const stored = await putVaultBackup(env, auth.identity, backupBlob, {
            mode: parsed.backupMode ?? "pw",
            force: true,
          });
          if (!stored.ok) {
            return jsonBody(200, { ok: true, backupUpdated: false, c: stored.c });
          }
          return jsonBody(200, { ok: true, backupUpdated: true, rev: stored.rev, updatedAt: stored.updatedAt });
        }
        return changed;
      }
      const deleted = await accountFetch(env, request, suffix, body, auth.identity);
      if (suffix === "/delete" && deleted.status === 200) {
        try {
          const payload = (await deleted.clone().json()) as { mailbox?: string };
          if (payload.mailbox) {
            const hub = env.RELAY_HUB.get(env.RELAY_HUB.idFromName("hub"));
            await hub.fetch("https://hub/v1/inbox/purge", {
              method: "POST",
              headers: { "content-type": "application/json", "x-kode-identity": auth.identity },
              body: JSON.stringify({ mailbox: payload.mailbox }),
            });
          }
          await deleteVaultBackup(env, auth.identity);
          await deleteAuthorFeed(env, auth.identity);
          const hub = env.RELAY_HUB.get(env.RELAY_HUB.idFromName("hub"));
          await hub.fetch("https://hub/v1/circle/cascade", {
            method: "POST",
            headers: { "content-type": "application/json", "x-kode-identity": auth.identity },
            body: JSON.stringify({ identity: auth.identity }),
          });
          if (chatHistoryEnabled(env)) {
            await deleteAccountChats(env, auth.identity);
          }
        } catch {
          // Account row is already gone. A hub purge failure must not turn that into a 404 on retry.
        }
      }
      return deleted;
    }

    if (callPath) {
      if (!(await allowCall(env, auth.identity))) return json(429, { ok: false, c: "rate_limited" });
    } else if (!(await allowIdentity(env, auth.identity))) {
      return json(429, { ok: false, c: "rate_limited" });
    }

    const hub = env.RELAY_HUB.get(env.RELAY_HUB.idFromName("hub"));
    const headers = new Headers(request.headers);
    headers.set("x-kode-identity", auth.identity);
    headers.delete("x-kode-sig");
    const forwarded = new Request(request.url, {
      method: request.method,
      headers,
      body: isWs || request.method === "GET" || request.method === "HEAD" ? undefined : body,
    });
    const hubResponse = await hub.fetch(forwarded);
    if (path === "/v1/circle/sync" && hubResponse.status === 200) {
      try {
        const data = (await hubResponse.clone().json()) as {
          ok?: boolean;
          circles?: Array<{ id: string; kind: string; owner: string }>;
          circleMembers?: Record<string, string[]>;
          gone?: Array<{ id: string; kind: string }>;
          kodi?: Record<string, { on: boolean; welcome: string }>;
          kodiNotices?: Array<{ id: string; alan: string; member: string; at: number; welcome: string }>;
          kodiBans?: Record<string, string[]>;
          kodiMutes?: Record<string, Record<string, number>>;
          kodiPlay?: Record<string, unknown>;
        };
        const coMembers = new Set<string>();
        for (const members of Object.values(data.circleMembers ?? {})) {
          for (const member of members) {
            if (member !== auth.identity) coMembers.add(member);
          }
        }
        let memberProfiles: Array<{ identity: string; username: string; displayName: string }> = [];
        if (coMembers.size > 0) {
          const resolved = await accountFetch(
            env,
            request,
            "/resolve-members",
            jsonBytes({ identities: [...coMembers].slice(0, 100) }),
            auth.identity,
          );
          if (resolved.status === 200) {
            const payload = (await resolved.json()) as {
              profiles?: Array<{ identity: string; username: string; displayName: string }>;
            };
            memberProfiles = payload.profiles ?? [];
          }
        }
        return jsonBody(200, {
          ok: true,
          circles: data.circles ?? [],
          circleMembers: data.circleMembers ?? {},
          gone: data.gone ?? [],
          memberProfiles,
          kodi: data.kodi ?? {},
          kodiNotices: data.kodiNotices ?? [],
          kodiBans: data.kodiBans ?? {},
          kodiMutes: data.kodiMutes ?? {},
          kodiPlay: data.kodiPlay ?? {},
        });
      } catch {
        return hubResponse;
      }
    }
    return hubResponse;
  },
};

async function handlePublicGet(_request: Request, url: URL, _env: Env): Promise<Response> {
  const path = url.pathname;
  if (path === "/v1/now-playing/oembed") return handleOembed(url);
  return new Response(null, { status: 404 });
}

async function handleSfu(
  _request: Request,
  path: string,
  bodyBuf: ArrayBuffer,
  env: Env,
  identity: string,
): Promise<Response> {
  const limits = {
    groupMembersMax: GROUP_MEMBERS_MAX,
    voiceParticipantsMax: VOICE_PARTICIPANTS_MAX,
    simultaneousCamerasMax: SIMULTANEOUS_CAMERAS_MAX,
    roomsPerAlanMax: ROOMS_PER_ALAN_MAX,
    alanMembersMax: ALAN_MEMBERS_MAX,
  };
  if (path === "/v1/sfu/status") {
    return jsonBody(200, {
      ok: true,
      sfu: sfuConfigured(env),
      e2eeRequired: true,
      fallback: "p2p",
      limits,
    });
  }
  const body = parseJson(bodyBuf);
  const room = typeof body.room === "string" ? body.room : "";
  if (path === "/v1/sfu/summary") {
    if (!ROOM_RE.test(room)) return json(400, { ok: false, c: "bad_room" });
    return rosterFetch(env, room, identity, "/summary", { room });
  }
  if (!ROOM_RE.test(room)) return json(400, { ok: false, c: "bad_room" });

  if (path === "/v1/sfu/join") {
    let sessionId = "";
    if (sfuConfigured(env)) {
      const created = await sfuRequest(env, "POST", "/sessions/new", undefined);
      const createdOut = sfuPublicError(created.status, created.json);
      if (createdOut.status !== 200) return jsonBody(createdOut.status, createdOut.body);
      sessionId = typeof created.json.sessionId === "string" ? created.json.sessionId : "";
      if (!sessionId) return json(502, { ok: false, c: "sfu_error" });
    } else {
      sessionId = crypto.randomUUID().replace(/-/g, "");
    }
    const roster = await rosterFetch(env, room, identity, "/join", { room, sessionId });
    if (roster.status !== 200) return roster;
    const rosterJson = (await roster.json()) as Record<string, unknown>;
    return jsonBody(200, {
      ok: true,
      sessionId,
      roster: rosterJson.roster,
      limits,
      fallback: sfuConfigured(env) ? "sfu" : "frames",
    });
  }

  if (path === "/v1/sfu/leave") {
    const sessionId = typeof body.sessionId === "string" ? body.sessionId : "";
    if (sessionId && sfuConfigured(env)) {
      await sfuRequest(env, "PUT", `/sessions/${encodeURIComponent(sessionId)}/tracks/close`, {
        tracks: [],
        force: true,
      });
    }
    return rosterFetch(env, room, identity, "/leave", { room });
  }

  if (path === "/v1/sfu/roster") {
    return rosterFetch(env, room, identity, "/roster", { room });
  }

  if (path === "/v1/sfu/moderate") {
    const alanID = typeof body.alan === "string" ? body.alan : "";
    const alanRoom = typeof body.alanRoom === "string" ? body.alanRoom : "";
    const target = typeof body.target === "string" ? body.target.toLowerCase() : "";
    const action = body.action === "mute" || body.action === "kick" ? body.action : "";
    if (!alanID || !alanRoom || !/^[0-9a-f]{64}$/.test(target) || !action) return json(400, { ok: false, c: "bad_moderate" });
    const expectedRoom = await alanVoiceRoom(alanID, alanRoom);
    if (expectedRoom !== room) return json(403, { ok: false, c: "room_mismatch" });
    const hub = env.RELAY_HUB.get(env.RELAY_HUB.idFromName("hub"));
    const roleResponse = await hub.fetch("https://hub/v1/circle/role", {
      method: "POST",
      headers: { "content-type": "application/json", "x-kode-identity": identity },
      body: JSON.stringify({ id: alanID }),
    });
    if (roleResponse.status !== 200) return json(403, { ok: false, c: "forbidden" });
    const roleBody = (await roleResponse.json()) as { role?: string };
    if (roleBody.role !== "admin" && roleBody.role !== "moderator") return json(403, { ok: false, c: "forbidden" });
    if (target === identity) return json(403, { ok: false, c: "forbidden" });
    const moderated = await rosterFetch(env, room, identity, "/moderate", { room, target, action });
    if (moderated.status === 200 && sfuConfigured(env)) {
      const payload = (await moderated.clone().json()) as { sessionId?: string; tracks?: Array<{ trackName?: string; kind?: string }> };
      const sessionId = typeof payload.sessionId === "string" ? payload.sessionId : "";
      if (sessionId) {
        const tracks = action === "kick"
          ? []
          : (payload.tracks ?? []).filter((track) => track.kind === "audio" && typeof track.trackName === "string").map((track) => ({ trackName: track.trackName }));
        await sfuRequest(env, "PUT", `/sessions/${encodeURIComponent(sessionId)}/tracks/close`, {
          tracks,
          force: action === "kick",
        });
      }
    }
    return moderated;
  }

  if (path === "/v1/sfu/self-mute") {
    return rosterFetch(env, room, identity, "/self-mute", { room, muted: body.muted === true });
  }

  if (path === "/v1/sfu/camera") {
    return rosterFetch(env, room, identity, "/camera", {
      room,
      on: body.on === true,
      screenShare: body.screenShare === true,
    });
  }

  if (!sfuConfigured(env)) {
    return json(503, { ok: false, c: "sfu_unavailable", fallback: "frames" });
  }

  const sessionId = typeof body.sessionId === "string" ? body.sessionId : "";
  if (!sessionId) return json(400, { ok: false, c: "bad_session" });
  const owner = await rosterFetch(env, room, identity, "/owner", { room, sessionId });
  if (owner.status !== 200) return owner;

  if (path === "/v1/sfu/push") {
    const tracks = Array.isArray(body.tracks) ? body.tracks : [];
    const rosterTracks = tracks.flatMap((item) => {
      if (!item || typeof item !== "object") return [];
      const rec = item as Record<string, unknown>;
      const trackName = typeof rec.trackName === "string" ? rec.trackName : "";
      const kind = rec.kind === "video" || rec.kind === "screen" || rec.kind === "audio" ? rec.kind : "audio";
      const mid = typeof rec.mid === "string" ? rec.mid : undefined;
      return trackName ? [{ trackName, kind, mid }] : [];
    });
    // Publish to Cloudflare SFU before advertising tracks in CALL_ROSTER so
    // concurrent peers never try to pull a track before SFU has registered it.
    const pushed = await sfuRequest(env, "POST", `/sessions/${encodeURIComponent(sessionId)}/tracks/new`, {
      sessionDescription: body.sessionDescription,
      tracks: tracks.map((item) => {
        const rec = (item ?? {}) as Record<string, unknown>;
        return { location: "local", mid: rec.mid, trackName: rec.trackName };
      }),
    });
    const out = sfuPublicError(pushed.status, pushed.json);
    if (out.status !== 200) return jsonBody(out.status, out.body);
    const claimed = await rosterFetch(env, room, identity, "/tracks", { room, tracks: rosterTracks });
    if (claimed.status !== 200) return claimed;
    return jsonBody(out.status, out.body);
  }

  if (path === "/v1/sfu/pull") {
    const tracks = Array.isArray(body.tracks) ? body.tracks : [];
    const pulled = await sfuRequest(env, "POST", `/sessions/${encodeURIComponent(sessionId)}/tracks/new`, {
      tracks: tracks.map((item) => {
        const rec = (item ?? {}) as Record<string, unknown>;
        return { location: "remote", sessionId: rec.sessionId, trackName: rec.trackName };
      }),
    });
    const out = sfuPublicError(pulled.status, pulled.json);
    return jsonBody(out.status, out.body);
  }

  if (path === "/v1/sfu/renegotiate") {
    const negotiated = await sfuRequest(env, "PUT", `/sessions/${encodeURIComponent(sessionId)}/renegotiate`, {
      sessionDescription: body.sessionDescription,
    });
    const out = sfuPublicError(negotiated.status, negotiated.json);
    return jsonBody(out.status, out.body);
  }

  if (path === "/v1/sfu/close") {
    const closed = await sfuRequest(env, "PUT", `/sessions/${encodeURIComponent(sessionId)}/tracks/close`, {
      tracks: body.tracks ?? [],
      sessionDescription: body.sessionDescription,
      force: body.force === true,
    });
    const out = sfuPublicError(closed.status, closed.json);
    return jsonBody(out.status, out.body);
  }

  return json(404, { ok: false, c: "not_found" });
}

async function rosterFetch(
  env: Env,
  room: string,
  identity: string,
  suffix: string,
  payload: Record<string, unknown>,
): Promise<Response> {
  const stub = env.CALL_ROSTER.get(env.CALL_ROSTER.idFromName(room));
  return stub.fetch(`https://roster${suffix}`, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "x-kode-identity": identity,
    },
    body: JSON.stringify(payload),
  });
}

async function alanVoiceRoom(alanID: string, roomID: string): Promise<string> {
  const bytes = new TextEncoder().encode(`alan-${alanID}-${roomID}`);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, "0")).join("").slice(0, 32);
}

function jsonBytes(value: Record<string, unknown>): ArrayBuffer {
  const encoded = new TextEncoder().encode(JSON.stringify(value));
  return encoded.buffer.slice(encoded.byteOffset, encoded.byteOffset + encoded.byteLength) as ArrayBuffer;
}

function parseJson(body: ArrayBuffer): Record<string, unknown> {
  if (body.byteLength === 0) return {};
  try {
    const value = JSON.parse(new TextDecoder().decode(body)) as unknown;
    if (value && typeof value === "object" && !Array.isArray(value)) return value as Record<string, unknown>;
  } catch {
    /* ignore */
  }
  return {};
}

function isProfilePath(path: string): boolean {
  const slug = path.startsWith("/") ? path.slice(1) : path;
  return !!normalizeUsername(slug);
}

async function relayLanding(request: Request, path: string, env: Env): Promise<Response> {
  if (path.startsWith("/a/") || path.startsWith("/l/alan/") || path.startsWith("/l/group/")) {
    const slug = path.split("/").filter(Boolean).pop() ?? "";
    return landingPage({
      title: "KODE daveti",
      nick: "KODE",
      kodeAdi: "",
      scheme: `kode://alan/${slug.toUpperCase()}`,
      kind: "invite",
    });
  }
  const username = profileUsernameFromPath(path);
  if (!username) {
    return landingPage({ title: "KODE", nick: "KODE", kodeAdi: "", scheme: "kode://", kind: "invite" });
  }
  const encoded = new TextEncoder().encode(JSON.stringify({ username }));
  const previewBody = encoded.buffer.slice(encoded.byteOffset, encoded.byteOffset + encoded.byteLength) as ArrayBuffer;
  const preview = await accountFetch(env, request, "/preview", previewBody, "");
  const body = preview.ok ? ((await preview.json()) as { displayName?: string; username?: string; hidden?: boolean }) : null;
  const nick = body?.displayName?.trim() || "KODE";
  const kodeAdi = body?.hidden ? "" : (body?.username ?? username);
  return landingPage({
    title: nick,
    nick,
    kodeAdi,
    scheme: `kode://u/${username}`,
    kind: "profile",
  });
}

function profileUsernameFromPath(path: string): string | null {
  if (path.startsWith("/l/u/")) return normalizeUsername(decodeURIComponent(path.slice("/l/u/".length)));
  if (path.startsWith("/l/meet/")) return null;
  return normalizeUsername(decodeURIComponent(path.slice(1)));
}

async function handleVoip(
  path: string,
  bodyBuf: ArrayBuffer,
  env: Env,
  identity: string,
  request: Request,
): Promise<Response> {
  const body = parseJson(bodyBuf);
  if (path === "/v1/voip/register") {
    const token = typeof body.token === "string" ? normalizeVoipToken(body.token) : null;
    if (!token) return json(400, { ok: false, c: "bad_voip" });
    const stored = await accountFetch(env, request, "/voip/put", jsonBytes({ token }), identity);
    return stored;
  }
  const to = typeof body.to === "string" ? body.to.toLowerCase() : "";
  const callId = typeof body.callId === "string" ? body.callId : "";
  if (!isIdentityHex(to) || !isCallID(callId) || to === identity) {
    return json(400, { ok: false, c: "bad_voip" });
  }
  if (!apnsConfigured(env)) {
    return jsonBody(200, { ok: true, sent: false, c: "apns_unconfigured" });
  }
  const lookup = await accountFetch(env, request, "/voip/get", jsonBytes({ identity: to }), identity);
  const found = (await lookup.json()) as { token?: string };
  const token = typeof found.token === "string" ? found.token : "";
  if (!token) return jsonBody(200, { ok: true, sent: false, c: "no_voip_token" });
  const pushed = await sendVoipPush(env, token, { callId, kind: "ring" });
  if (!pushed.ok) return jsonBody(200, { ok: true, sent: false, c: pushed.c });
  return jsonBody(200, { ok: true, sent: true });
}

async function handlePush(
  path: string,
  bodyBuf: ArrayBuffer,
  env: Env,
  identity: string,
  request: Request,
): Promise<Response> {
  const body = parseJson(bodyBuf);
  if (path === "/v1/push/register") {
    const unregister = body.unregister === true || body.token === "";
    const token = unregister
      ? ""
      : typeof body.token === "string"
        ? normalizePushToken(body.token)
        : null;
    if (token === null) return json(400, { ok: false, c: "bad_push" });
    const payload: Record<string, unknown> = { token };
    if (body.prefs !== undefined) {
      const prefs = normalizePushPrefs(body.prefs);
      if (!prefs) return json(400, { ok: false, c: "bad_push" });
      payload.prefs = prefs;
    }
    return accountFetch(env, request, "/apns/put", jsonBytes(payload), identity);
  }
  if (path === "/v1/push/prefs") {
    const prefs = normalizePushPrefs(body.prefs);
    if (!prefs) return json(400, { ok: false, c: "bad_push" });
    return accountFetch(env, request, "/apns/put", jsonBytes({ prefs }), identity);
  }
  const rawKind = typeof body.kind === "string" ? body.kind : "";
  if (!isPushKind(rawKind)) return json(400, { ok: false, c: "bad_push" });
  const rawTargets = Array.isArray(body.to)
    ? body.to
    : typeof body.to === "string"
      ? [body.to]
      : [];
  const recipients: string[] = [];
  const seen = new Set<string>();
  for (const item of rawTargets) {
    if (typeof item !== "string") continue;
    const id = item.trim().toLowerCase();
    if (!isIdentityHex(id) || id === identity || seen.has(id)) continue;
    seen.add(id);
    recipients.push(id);
    if (recipients.length >= 64) break;
  }
  if (recipients.length === 0) return json(400, { ok: false, c: "bad_push" });
  const eventId = normalizeEventId(body.eventId);
  const threadId = normalizeThreadId(body.threadId);
  const result = await dispatchAlertPush(env, request, {
    sender: identity,
    recipients,
    kind: rawKind,
    eventId,
    threadId,
    previewCipher: normalizePreviewCipher(body.previewCipher),
    conversation: normalizePreviewField(body.conversation),
    targetType: normalizePreviewField(body.targetType),
    contactID: normalizePreviewField(body.contactID),
    groupID: normalizePreviewField(body.groupID),
    alanID: normalizePreviewField(body.alanID),
    roomID: normalizePreviewField(body.roomID),
  });
  return jsonBody(200, { ok: true, ...result });
}

async function dispatchAlertPush(
  env: Env,
  request: Request,
  input: {
    sender: string;
    recipients: string[];
    kind: PushKind;
    eventId?: string;
    threadId?: string;
    previewCipher?: string;
    conversation?: string;
    targetType?: string;
    contactID?: string;
    groupID?: string;
    alanID?: string;
    roomID?: string;
  },
): Promise<{ sent: number; skipped: number; c?: string }> {
  if (!apnsConfigured(env)) {
    return { sent: 0, skipped: input.recipients.length, c: "apns_unconfigured" };
  }
  let sent = 0;
  let skipped = 0;
  const pendingRecipients: string[] = [];
  for (const recipient of input.recipients) {
    if (input.eventId) {
      const dedupKey = `${input.sender}:${recipient}:${input.kind}:${input.eventId}`;
      if (pushDedup.get(dedupKey)) {
        skipped += 1;
        continue;
      }
    }
    pendingRecipients.push(recipient);
  }
  if (pendingRecipients.length === 0) {
    return { sent, skipped };
  }

  const lookup = await accountFetch(
    env,
    request,
    "/apns/targets",
    jsonBytes({
      identities: pendingRecipients,
      sender: input.sender,
      kind: input.kind,
      eventId: input.eventId,
      threadId: input.threadId,
    }),
    input.sender,
  );
  if (!lookup.ok) {
    return { sent: 0, skipped: input.recipients.length, c: "lookup_failed" };
  }
  const parsed = (await lookup.json()) as {
    targets?: Array<{ identity: string; token: string; prefs: PushPrefs | null; deduped?: boolean }>;
  };
  const targets = Array.isArray(parsed.targets) ? parsed.targets : [];
  const nowMs = Date.now();
  const eligible: Array<{ identity: string; token: string }> = [];

  for (const target of targets) {
    if (!target.token) {
      skipped += 1;
      continue;
    }
    const dedupKey = input.eventId ? `${input.sender}:${target.identity}:${input.kind}:${input.eventId}` : "";
    if (target.deduped) {
      if (dedupKey) pushDedup.set(dedupKey, true);
      skipped += 1;
      continue;
    }
    if (
      !shouldDeliverPush(target.prefs, {
        sender: input.sender,
        kind: input.kind,
        threadId: input.threadId,
        nowMs,
      })
    ) {
      skipped += 1;
      continue;
    }
    if (dedupKey) {
      pushDedup.set(dedupKey, true);
    }
    eligible.push({ identity: target.identity, token: target.token });
  }

  for (let i = 0; i < eligible.length; i += 8) {
    const batch = eligible.slice(i, i + 8);
    const results = await Promise.all(
      batch.map(async (target) => {
        const res = await sendAlertPush(env, target.token, {
          kind: input.kind,
          eventId: input.eventId,
          threadId: input.threadId,
          previewCipher: input.previewCipher,
          conversation: input.conversation,
          targetType: input.targetType,
          contactID: input.contactID,
          groupID: input.groupID,
          alanID: input.alanID,
          roomID: input.roomID,
        });
        if (!res.ok && res.invalidToken) {
          await accountFetch(env, request, "/apns/delete", jsonBytes({ identity: target.identity }), input.sender).catch(
            () => undefined,
          );
        }
        return res.ok;
      }),
    );
    for (const ok of results) {
      if (ok) sent += 1;
      else skipped += 1;
    }
  }
  return { sent, skipped };
}

async function identityRegistered(env: Env, identity: string): Promise<boolean> {
  const stub = env.ACCOUNTS.get(env.ACCOUNTS.idFromName("accounts"));
  try {
    const response = await stub.fetch("https://accounts/exists", {
      method: "POST",
      headers: { "content-type": "application/json", "x-kode-identity": identity },
      body: "{}",
    });
    const body = (await response.json()) as { exists?: boolean };
    return body.exists === true;
  } catch {
    return true;
  }
}

async function accountFetch(env: Env, request: Request, suffix: string, body: ArrayBuffer, identity: string): Promise<Response> {
  const stub = env.ACCOUNTS.get(env.ACCOUNTS.idFromName("accounts"));
  return stub.fetch(`https://accounts${suffix}`, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "cf-connecting-ip": request.headers.get("cf-connecting-ip") ?? "local",
      "x-kode-identity": identity,
    },
    body,
  });
}

async function deleteAuthorFeed(env: Env, identity: string): Promise<void> {
  if (!env.FEED_BUCKET) return;
  let cursor: string | undefined;
  do {
    const listed = await env.FEED_BUCKET.list({ cursor, limit: 200 });
    for (const object of listed.objects) {
      const meta = await env.FEED_BUCKET.head(object.key);
      if (meta?.customMetadata?.author === identity) {
        await env.FEED_BUCKET.delete(object.key);
      }
    }
    cursor = listed.truncated ? listed.cursor : undefined;
  } while (cursor);
}

async function handleAlanCover(path: string, bodyBuf: ArrayBuffer, env: Env, identity: string): Promise<Response> {
  const body = parseJson(bodyBuf);
  const id = typeof body.id === "string" ? body.id : "";
  if (path === "/v1/alan/cover/put") {
    const b64 = typeof body.b === "string" ? body.b : "";
    if (!b64) return json(400, { ok: false, c: "bad_cover" });
    let bytes: Uint8Array;
    try {
      bytes = Uint8Array.from(atob(b64), (ch) => ch.charCodeAt(0));
    } catch {
      return json(400, { ok: false, c: "bad_cover" });
    }
    const stored = await putAlanCover(env, id, bytes, identity);
    if (!stored.ok) return json(stored.status, { ok: false, c: stored.c });
    return json(200, { ok: true });
  }
  if (path === "/v1/alan/cover/get") {
    const got = await getAlanCover(env, id);
    if (!got.ok) return json(got.status, { ok: false, c: got.c });
    let binary = "";
    for (const byte of got.bytes) binary += String.fromCharCode(byte);
    return jsonBody(200, { ok: true, b: btoa(binary) });
  }
  if (path === "/v1/alan/cover/drop") {
    const dropped = await dropAlanCover(env, id, identity);
    if (!dropped.ok) return json(dropped.status, { ok: false, c: dropped.c });
    return json(200, { ok: true });
  }
  return json(404, { ok: false, c: "missing" });
}

async function handleFeed(path: string, bodyBuf: ArrayBuffer, env: Env, identity: string): Promise<Response> {
  const body = parseJson(bodyBuf);
  if (path === "/v1/feed/put") {
    const id = typeof body.id === "string" ? body.id : "";
    const kind = body.kind === "story" || body.kind === "post" || body.kind === "react" || body.kind === "media" ? (body.kind as FeedKind) : null;
    const b64 = typeof body.b === "string" ? body.b : "";
    const parent = typeof body.parent === "string" ? body.parent : undefined;
    if (!kind || !b64) return json(400, { ok: false, c: "bad_feed" });
    let bytes: Uint8Array;
    try {
      bytes = Uint8Array.from(atob(b64), (ch) => ch.charCodeAt(0));
    } catch {
      return json(400, { ok: false, c: "bad_feed" });
    }
    if (kind === "react") {
      const reactKind = typeof body.reactKind === "string" ? body.reactKind : "";
      if (reactKind === "like" || reactKind === "spark" || reactKind === "unlike") {
        if (!parent) return json(400, { ok: false, c: "bad_feed" });
        const parentObject = await getFeedObject(env, parent);
        if (!parentObject.ok) return json(parentObject.status, { ok: false, c: parentObject.c });
        const parentHead = env.FEED_BUCKET ? await env.FEED_BUCKET.head(`feed/${parent}`) : null;
        const author = parentHead?.customMetadata?.author ?? "";
        const scored = await addScore(env, identity, author, parent, reactKind === "unlike" ? "unlike" : "spark");
        if (!scored.ok) return json(scored.status, { ok: false, c: scored.c });
      }
    }
    const stored = await putFeedObject(env, id, kind, bytes, parent, identity);
    if (!stored.ok) return json(stored.status, { ok: false, c: stored.c });
    return json(200, { ok: true });
  }
  if (path === "/v1/feed/get") {
    const id = typeof body.id === "string" ? body.id : "";
    const got = await getFeedObject(env, id);
    if (!got.ok) return json(got.status, { ok: false, c: got.c });
    let binary = "";
    for (const byte of got.bytes) binary += String.fromCharCode(byte);
    return jsonBody(200, { ok: true, b: btoa(binary), kind: got.kind, expiresAt: got.expiresAt });
  }
  if (path === "/v1/feed/list") {
    const author = typeof body.author === "string" ? body.author.toLowerCase() : "";
    if (author) {
      const ids = await listFeedByAuthor(env, author);
      return jsonBody(200, { ok: true, ids });
    }
    const parent = typeof body.parent === "string" ? body.parent : "";
    const ids = await listFeedChildren(env, parent);
    return jsonBody(200, { ok: true, ids });
  }
  if (path === "/v1/score/add") {
    const author = typeof body.author === "string" ? body.author.toLowerCase() : "";
    const item = typeof body.item === "string" ? body.item : "";
    const kind = typeof body.kind === "string" ? body.kind : "";
    const stored = await addScore(env, identity, author, item, kind);
    if (!stored.ok) return json(stored.status, { ok: false, c: stored.c });
    return jsonBody(200, { ok: true, counted: stored.counted });
  }
  if (path === "/v1/score/get") {
    const author = typeof body.author === "string" && body.author ? body.author.toLowerCase() : identity;
    const score = await readScore(env, author);
    if (!score.ok) return json(score.status, { ok: false, c: score.c });
    const store = await readStore(env, author);
    const spent = store.ok ? store.spent : 0;
    const balance = store.ok ? store.balance : score.points;
    return jsonBody(200, {
      ok: true,
      points: balance,
      likes: score.likes,
      sparks: store.ok ? store.earned : score.sparks,
      earned: store.ok ? store.earned : score.points,
      spent,
      fifths: store.ok ? store.balanceFifths : score.fifths,
      earnedFifths: store.ok ? store.earnedFifths : score.fifths,
      worldSparks: score.worldSparks,
      questSparks: store.ok ? store.questSparks : 0,
    });
  }
  if (path === "/v1/store/inventory") {
    const store = await readStore(env, identity);
    if (!store.ok) return json(store.status, { ok: false, c: store.c });
    return jsonBody(200, {
      ok: true,
      balance: store.balance,
      earned: store.earned,
      spent: store.spent,
      owned: store.owned,
      wishlist: store.wishlist,
      catalog: store.catalog,
      balanceFifths: store.balanceFifths,
      earnedFifths: store.earnedFifths,
      worldSparks: store.worldSparks,
      questSparks: store.questSparks,
    });
  }
  if (path === "/v1/store/purchase") {
    const item = typeof body.item === "string" ? body.item : "";
    const requestId = typeof body.requestId === "string" ? body.requestId : "";
    const bought = await purchaseItem(env, identity, item, requestId);
    if (!bought.ok) return json(bought.status, { ok: false, c: bought.c });
    return jsonBody(200, {
      ok: true,
      alreadyOwned: bought.alreadyOwned,
      balance: bought.snapshot.balance,
      earned: bought.snapshot.earned,
      spent: bought.snapshot.spent,
      owned: bought.snapshot.owned,
      wishlist: bought.snapshot.wishlist,
      catalog: bought.snapshot.catalog,
      balanceFifths: bought.snapshot.balanceFifths,
      earnedFifths: bought.snapshot.earnedFifths,
      worldSparks: bought.snapshot.worldSparks,
      questSparks: bought.snapshot.questSparks,
    });
  }
  if (path === "/v1/store/history") {
    const limit = typeof body.limit === "number" ? body.limit : 100;
    const [hist, store] = await Promise.all([readSparkHistory(env, identity, limit), readStore(env, identity)]);
    if (!hist.ok) return json(hist.status, { ok: false, c: hist.c });
    return jsonBody(200, {
      ok: true,
      entries: hist.entries,
      balance: store.ok ? store.balance : 0,
      earned: store.ok ? store.earned : 0,
      spent: store.ok ? store.spent : 0,
      balanceFifths: store.ok ? store.balanceFifths : 0,
      earnedFifths: store.ok ? store.earnedFifths : 0,
      questSparks: store.ok ? store.questSparks : 0,
    });
  }
  if (path === "/v1/store/wishlist") {
    const action = typeof body.action === "string" ? body.action : "get";
    const item = typeof body.item === "string" ? body.item : undefined;
    const updated = await updateWishlist(env, identity, action, item);
    if (!updated.ok) return json(updated.status, { ok: false, c: updated.c });
    return jsonBody(200, { ok: true, wishlist: updated.wishlist });
  }
  if (path === "/v1/quests/state") {
    const state = await readQuestState(env, identity);
    if (!state.ok) return json(state.status, { ok: false, c: state.c });
    return jsonBody(200, state);
  }
  if (path === "/v1/quests/event") {
    const event = typeof body.event === "string" ? body.event : "";
    const seconds = typeof body.seconds === "number" ? body.seconds : undefined;
    const sessionId = typeof body.sessionId === "string" ? body.sessionId : undefined;
    const state = await recordQuestEvent(env, identity, { event, seconds, sessionId });
    if (!state.ok) return json(state.status, { ok: false, c: state.c });
    return jsonBody(200, state);
  }
  if (path === "/v1/quests/claim") {
    const questId = typeof body.questId === "string" ? body.questId : "";
    const tier = typeof body.tier === "number" ? body.tier : undefined;
    const claimed = await claimQuest(env, identity, questId, tier);
    if (!claimed.ok) return json(claimed.status, { ok: false, c: claimed.c });
    const store = await readStore(env, identity);
    return jsonBody(200, {
      ok: true,
      alreadyClaimed: claimed.alreadyClaimed,
      rewardXP: claimed.rewardXP,
      rewardSparks: claimed.rewardSparks,
      unlockedItemId: claimed.unlockedItemId,
      state: claimed.state,
      store: store.ok ? store : undefined,
    });
  }
  return json(404, { ok: false, c: "not_found" });
}

async function handleWorld(path: string, bodyBuf: ArrayBuffer, env: Env, identity: string, request: Request): Promise<Response> {
  const body = parseJson(bodyBuf);
  if (path === "/v1/world/put") {
    const id = typeof body.id === "string" ? body.id : "";
    const name = typeof body.name === "string" ? body.name : "";
    const caption = typeof body.caption === "string" ? body.caption : "";
    const b64 = typeof body.b === "string" ? body.b : "";
    let bytes: Uint8Array;
    try {
      bytes = Uint8Array.from(atob(b64), (ch) => ch.charCodeAt(0));
    } catch {
      return json(400, { ok: false, c: "bad_world" });
    }
    const stored = await putWorldStory(env, identity, { id, name, caption, bytes, acceptRules: body.acceptRules === true });
    if (!stored.ok) return json(stored.status, { ok: false, c: stored.c });
    await recordQuestEvent(env, identity, { event: "world_story" }).catch(() => undefined);
    return jsonBody(200, { ok: true, item: stored.item });
  }
  if (path === "/v1/world/list") {
    const cursor = typeof body.cursor === "string" ? body.cursor : undefined;
    const limit = typeof body.limit === "number" ? body.limit : 8;
    const listed = await listWorldStories(env, identity, cursor, Math.min(20, Math.max(1, limit)));
    if (!listed.ok) return json(listed.status, { ok: false, c: listed.c });
    const items = [];
    const viewerNorm = identity.trim().toLowerCase();
    for (const item of listed.items) {
      const info = await worldSparkInfo(env, identity, item.author, item.id);
      items.push({
        ...item,
        sparkCount: info.sparkCount,
        sparkedByMe: info.sparkedByMe,
        isOwn: item.author.trim().toLowerCase() === viewerNorm,
      });
    }
    return jsonBody(200, { ok: true, items, nextCursor: listed.nextCursor });
  }
  if (path === "/v1/world/get") {
    const id = typeof body.id === "string" ? body.id : "";
    const got = await getWorldStory(env, identity, id);
    if (!got.ok) return json(got.status, { ok: false, c: got.c });
    let binary = "";
    for (const byte of got.bytes) binary += String.fromCharCode(byte);
    const sparkInfo = await worldSparkInfo(env, identity, got.item.author, got.item.id);
    const isOwn = got.item.author.trim().toLowerCase() === identity.trim().toLowerCase();
    return jsonBody(200, { ok: true, item: { ...got.item, ...sparkInfo, isOwn }, b: btoa(binary) });
  }
  if (path === "/v1/world/spark") {
    const id = typeof body.id === "string" ? body.id : "";
    const sparked = await addWorldSpark(env, identity, id);
    if (!sparked.ok) return json(sparked.status, { ok: false, c: sparked.c });
    if (sparked.author && sparked.author !== identity) {
      await dispatchAlertPush(env, request, {
        sender: identity,
        recipients: [sparked.author],
        kind: "spark",
        eventId: `wspark:${id.slice(0, 32)}:${identity.slice(0, 12)}`,
      }).catch(() => undefined);
    }
    return jsonBody(200, { ok: true, sparkCount: sparked.sparkCount, sparkedByMe: true });
  }
  if (path === "/v1/world/delete") {
    const id = typeof body.id === "string" ? body.id : "";
    const removed = await deleteWorldStory(env, identity, id);
    if (!removed.ok) return json(removed.status, { ok: false, c: removed.c });
    return jsonBody(200, { ok: true });
  }
  if (path === "/v1/world/report") {
    const id = typeof body.id === "string" ? body.id : "";
    const reason = typeof body.reason === "string" ? body.reason : "";
    const scope = typeof body.scope === "string" ? body.scope : "world";
    if (scope !== "world" && scope !== "feed" && scope !== "user") return json(400, { ok: false, c: "bad_report_scope" });
    const reported = scope === "world"
      ? await reportWorldStory(env, identity, id, reason)
      : await reportContent(env, identity, scope, id, reason);
    if (!reported.ok) return json(reported.status, { ok: false, c: reported.c });
    return jsonBody(200, { ok: true, hidden: reported.hidden });
  }
  if (path === "/v1/world/block" || path === "/v1/world/unblock") {
    const target = typeof body.target === "string" ? body.target.toLowerCase() : "";
    const blocked = await setWorldBlock(env, identity, target, path.endsWith("/block"));
    if (!blocked.ok) return json(blocked.status, { ok: false, c: blocked.c });
    return jsonBody(200, { ok: true });
  }
  if (path === "/v1/world/blocks") {
    const listed = await listWorldBlocks(env, identity);
    if (!listed.ok) return json(listed.status, { ok: false, c: listed.c });
    return jsonBody(200, { ok: true, blocked: listed.blocked });
  }
  return json(404, { ok: false, c: "not_found" });
}

async function handleOembed(url: URL): Promise<Response> {
  const songUrl = (url.searchParams.get("url") ?? "").trim();
  if (!isAllowedMusicURL(songUrl)) return json(400, { ok: false, c: "bad_url" });
  const endpoint = oembedEndpoint(songUrl);
  try {
    if (endpoint) {
      const upstream = await fetch(endpoint);
      if (!upstream.ok) return json(404, { ok: false, c: "track_missing" });
      const track = parseOembed(await upstream.text(), songUrl);
      if (!track) return json(404, { ok: false, c: "track_missing" });
      return jsonBody(200, { ok: true, ...track });
    }
    const upstream = await fetch(songUrl);
    if (!upstream.ok) return json(404, { ok: false, c: "track_missing" });
    const html = await upstream.text();
    const title =
      html.match(/<meta property="og:title" content="([^"]+)"/)?.[1] ??
      html.match(/<title>([^<]+)<\/title>/)?.[1] ??
      "";
    if (!title) return json(404, { ok: false, c: "track_missing" });
    return jsonBody(200, {
      ok: true,
      title,
      artist: html.match(/<meta property="og:description" content="([^"]+)"/)?.[1] ?? "",
      url: songUrl,
      source: "link",
    });
  } catch {
    return json(502, { ok: false, c: "oembed_failed" });
  }
}

function bodyLimit(path: string, method: string): number {
  if (path === "/v1/call-audio" && method === "POST") return CALL_AUDIO_MAX_BYTES;
  if (path === "/v1/call-signal" && method === "POST") return CALL_SIGNAL_MAX_BYTES;
  if (path.startsWith("/v1/sfu/")) return SFU_JSON_MAX_BYTES;
  if (path === "/v1/chat/attach/put") return 11_000_000;
  return MAX_JSON_BYTES;
}

async function readBody(request: Request, maxBytes: number): Promise<ArrayBuffer | null> {
  if (request.method === "GET" || request.method === "HEAD") return new ArrayBuffer(0);
  const buf = await request.arrayBuffer();
  if (buf.byteLength > maxBytes) return null;
  return buf;
}

function ipBucketKey(request: Request): string {
  const ip = request.headers.get("cf-connecting-ip") ?? "local";
  return ip;
}

async function allowIp(env: Env, key: string): Promise<boolean> {
  if (env.IP_LIMITER) {
    const result = await env.IP_LIMITER.limit({ key: `ip:${key}` });
    if (!result.success) return false;
  }
  return ipBuckets.take(`ip:${key}`);
}

async function allowIdentity(env: Env, identity: string): Promise<boolean> {
  if (env.IDENTITY_LIMITER) {
    const result = await env.IDENTITY_LIMITER.limit({ key: `id:${identity}` });
    if (!result.success) return false;
  }
  return identityBuckets.take(`id:${identity}`);
}

async function allowCall(env: Env, identity: string): Promise<boolean> {
  if (env.CALL_LIMITER) {
    const result = await env.CALL_LIMITER.limit({ key: `call:${identity}` });
    if (!result.success) return false;
  }
  return callBuckets.take(`call:${identity}`);
}

async function allowTurn(env: Env, identity: string, ip: string): Promise<boolean> {
  if (env.TURN_LIMITER) {
    const result = await env.TURN_LIMITER.limit({ key: `turn:${identity}` });
    if (!result.success) return false;
  }
  return turnBuckets.take(`turn:${identity}`) && turnBuckets.take(`turn-ip:${ip}`);
}

async function allowSfu(env: Env, identity: string): Promise<boolean> {
  if (env.SFU_LIMITER) {
    const result = await env.SFU_LIMITER.limit({ key: `sfu:${identity}` });
    if (!result.success) return false;
  }
  return sfuBuckets.take(`sfu:${identity}`);
}

function json(status: number, body: Record<string, unknown>): Response {
  return jsonBody(status, body);
}

function jsonBody(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json", "cache-control": "no-store" },
  });
}
