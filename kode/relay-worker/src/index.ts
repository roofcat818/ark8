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
import {
  channelIdFromInput,
  channelsFor,
  filterFeedShape,
  handleFromInput,
  isAllowedMusicURL,
  isYouTubeId,
  MemoryCache,
  mixFeeds,
  normalizeRegion,
  oembedEndpoint,
  parseDailymotion,
  parseLastFmNowPlaying,
  parseOembed,
  parseResolvedChannel,
  parseYouTubeFeed,
  playerPage,
  youtubeEmbeddable,
  type FeedItem,
} from "./feeds";
import { proxyGifFile, rewriteGifItems, searchGifs, type GifItem } from "./gif";
import { RelayHub } from "./hub";
import { NonceCache, TokenBucket } from "./limits";
import { CallRoster } from "./roster";
import { sfuConfigured, sfuPublicError, sfuRequest } from "./sfu";
import { statusPage } from "./status";
import { mintTurnCredentials } from "./turn";

export { RelayHub, CallRoster };

const feedCache = new MemoryCache<FeedItem[]>();
const gifCache = new MemoryCache<GifItem[]>();
const resolveCache = new MemoryCache<{ channelId: string; title: string }>();
const ipBuckets = new TokenBucket(8, 240);
const identityBuckets = new TokenBucket(6, 180);
const callBuckets = new TokenBucket(50, 400);
const turnBuckets = new TokenBucket(0.3, 12);
const sfuBuckets = new TokenBucket(4, 40);
const gifBuckets = new TokenBucket(8, 60);
const nonces = new NonceCache();

const PUBLIC_GET = new Set([
  "/",
  "/health",
  "/v1/feeds",
  "/v1/gifs",
  "/v1/gif",
  "/v1/feeds/player",
  "/v1/feeds/resolve",
  "/v1/now-playing/lastfm",
  "/v1/now-playing/oembed",
]);

const SFU_PATHS = new Set([
  "/v1/sfu/status",
  "/v1/sfu/join",
  "/v1/sfu/push",
  "/v1/sfu/pull",
  "/v1/sfu/renegotiate",
  "/v1/sfu/close",
  "/v1/sfu/leave",
  "/v1/sfu/roster",
  "/v1/sfu/camera",
]);

const HUB_PATHS = new Set([
  "/invite",
  "/invite/take",
  "/v1/send",
  "/v1/poll",
  "/v1/ack",
  "/v1/handshake/create",
  "/v1/handshake/claim",
  "/v1/handshake/poll",
  "/v1/inbox/purge",
  "/v1/call-frame",
  "/v1/call-poll",
  "/v1/call-audio",
  "/v1/call-signal",
  "/v1/debug/stats",
]);

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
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

    if (!(await allowIp(env, ipKey))) {
      return json(429, { ok: false, c: "rate_limited" });
    }

    if (request.method === "GET" && PUBLIC_GET.has(path)) {
      return handlePublicGet(request, url, env);
    }

    const isWs = request.headers.get("Upgrade")?.toLowerCase() === "websocket" && path === "/v1/ws";
    const isTurn = request.method === "POST" && path === "/v1/turn-credentials";
    const isSfu = request.method === "POST" && SFU_PATHS.has(path);
    const isHub = HUB_PATHS.has(path) || isWs;
    if (!isHub && !isTurn && !isSfu) {
      return new Response(null, { status: 404, headers: { "cache-control": "no-store" } });
    }

    const body = isWs ? new ArrayBuffer(0) : await readBody(request, bodyLimit(path, request.method));
    if (body === null) return json(413, { ok: false, c: "too_large" });

    const auth = await verifyRequestAuth(request, body);
    if (!auth.ok) return json(auth.status, { ok: false, c: auth.code });

    const nonce = request.headers.get("x-kode-nonce") ?? "";
    if (!nonces.remember(`${auth.identity}:${nonce}`, 5 * 60 * 1000)) {
      return json(401, { ok: false, c: "replay" });
    }

    const callPath = path === "/v1/call-audio" || path === "/v1/call-signal" || path === "/v1/call-frame" || path === "/v1/call-poll";
    if (isTurn) {
      if (!(await allowTurn(env, auth.identity, ipKey))) return json(429, { ok: false, c: "rate_limited" });
      const minted = await mintTurnCredentials(env);
      return jsonBody(200, { ok: true, iceServers: minted.iceServers, turn: minted.turn, ttl: 3600 });
    }

    if (isSfu) {
      if (!(await allowSfu(env, auth.identity))) return json(429, { ok: false, c: "rate_limited" });
      return handleSfu(request, path, body, env, auth.identity);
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
    return hub.fetch(forwarded);
  },
};

async function handlePublicGet(request: Request, url: URL, env: Env): Promise<Response> {
  const path = url.pathname;
  const publicBase = (env.KODE_PUBLIC_BASE ?? url.origin).replace(/\/$/, "");
  if (path === "/v1/feeds") return handleFeeds(url);
  if (path === "/v1/gifs") return handleGifs(url, env, publicBase);
  if (path === "/v1/gif") {
    if (!gifBuckets.take(`gif:${request.headers.get("cf-connecting-ip") ?? "local"}`)) {
      return json(429, { ok: false, c: "rate_limited" });
    }
    return proxyGifFile(env, url);
  }
  if (path === "/v1/feeds/player") return handleFeedPlayer(url, publicBase);
  if (path === "/v1/feeds/resolve") return handleFeedResolve(url);
  if (path === "/v1/now-playing/lastfm") return handleLastFm(url);
  if (path === "/v1/now-playing/oembed") return handleOembed(url);
  return new Response(null, { status: 404 });
}

async function handleFeeds(url: URL): Promise<Response> {
  const category = (url.searchParams.get("category") ?? "all").toLowerCase();
  const region = normalizeRegion(url.searchParams.get("region"));
  const custom = (url.searchParams.get("channels") ?? "")
    .split(",")
    .map((value) => value.trim())
    .filter(Boolean);
  if (custom.length > 16) return json(400, { ok: false, c: "bad_channels" });
  const channels = channelsFor(category, custom);
  const cacheKey = `${category}|${region}|${channels.join(",")}`;
  const stale = feedCache.peek(cacheKey);
  if (stale) {
    if (!feedCache.isFresh(cacheKey)) void refreshFeeds(cacheKey, category, region, channels);
    return jsonBody(200, { ok: true, items: stale });
  }
  const items = await refreshFeeds(cacheKey, category, region, channels);
  return jsonBody(200, { ok: true, items });
}

async function refreshFeeds(cacheKey: string, category: string, region: string, channels: string[]): Promise<FeedItem[]> {
  const youtube: FeedItem[] = [];
  for (const channel of channels.slice(0, 12)) {
    try {
      const upstream = await fetch(`https://www.youtube.com/feeds/videos.xml?channel_id=${encodeURIComponent(channel)}`, {
        headers: { "user-agent": "KODERelay/2.0", accept: "*/*" },
      });
      if (!upstream.ok) continue;
      youtube.push(...parseYouTubeFeed(await upstream.text(), category));
    } catch {
      /* skip */
    }
  }
  const shaped = filterFeedShape(youtube, category);
  const playable: FeedItem[] = [];
  for (const item of shaped.slice(0, 12)) {
    if (await youtubeEmbeddable(item.id, region, fetchLike)) playable.push(item);
  }
  let items = playable;
  if (category !== "all") {
    try {
      const daily = await fetch(
        "https://api.dailymotion.com/videos?fields=id,title,owner.screenname,thumbnail_url,created_time&limit=8",
      );
      if (daily.ok) items = mixFeeds([playable, parseDailymotion(await daily.text(), category)]);
    } catch {
      items = playable;
    }
  }
  if (items.length) feedCache.set(cacheKey, items);
  return items.length ? items : (feedCache.peek(cacheKey) ?? []);
}

async function handleGifs(url: URL, env: Env, publicBase: string): Promise<Response> {
  const query = (url.searchParams.get("q") ?? "").trim().slice(0, 80);
  const cacheKey = `${(env.GIF_PROVIDER ?? "giphy").toLowerCase()}|${query || "__trending__"}`;
  const cached = gifCache.peek(cacheKey);
  if (cached) return jsonBody(200, { ok: true, items: await rewriteGifItems(env, publicBase, cached) });
  try {
    const items = await searchGifs(env, query);
    gifCache.set(cacheKey, items);
    return jsonBody(200, { ok: true, items: await rewriteGifItems(env, publicBase, items) });
  } catch {
    return jsonBody(200, { ok: true, items: [] });
  }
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
  if (!sfuConfigured(env)) {
    return json(503, { ok: false, c: "sfu_unavailable", fallback: "p2p" });
  }
  const body = parseJson(bodyBuf);
  const room = typeof body.room === "string" ? body.room : "";
  if (!ROOM_RE.test(room)) return json(400, { ok: false, c: "bad_room" });

  if (path === "/v1/sfu/join") {
    const created = await sfuRequest(env, "POST", "/sessions/new", undefined);
    const createdOut = sfuPublicError(created.status, created.json);
    if (createdOut.status !== 200) return jsonBody(createdOut.status, createdOut.body);
    const sessionId = typeof created.json.sessionId === "string" ? created.json.sessionId : "";
    if (!sessionId) return json(502, { ok: false, c: "sfu_error" });
    const roster = await rosterFetch(env, room, identity, "/join", { room, sessionId });
    if (roster.status !== 200) return roster;
    const rosterJson = (await roster.json()) as Record<string, unknown>;
    return jsonBody(200, { ok: true, sessionId, roster: rosterJson.roster, limits });
  }

  if (path === "/v1/sfu/leave") {
    const sessionId = typeof body.sessionId === "string" ? body.sessionId : "";
    if (sessionId) {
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

  if (path === "/v1/sfu/camera") {
    return rosterFetch(env, room, identity, "/camera", {
      room,
      on: body.on === true,
      screenShare: body.screenShare === true,
    });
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
    const claimed = await rosterFetch(env, room, identity, "/tracks", { room, tracks: rosterTracks });
    if (claimed.status !== 200) return claimed;
    const pushed = await sfuRequest(env, "POST", `/sessions/${encodeURIComponent(sessionId)}/tracks/new`, {
      sessionDescription: body.sessionDescription,
      tracks: tracks.map((item) => {
        const rec = (item ?? {}) as Record<string, unknown>;
        return { location: "local", mid: rec.mid, trackName: rec.trackName };
      }),
    });
    const out = sfuPublicError(pushed.status, pushed.json);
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

function handleFeedPlayer(url: URL, origin: string): Response {
  const videoId = (url.searchParams.get("v") ?? "").trim();
  if (!isYouTubeId(videoId)) return json(400, { ok: false, c: "bad_video" });
  return new Response(playerPage(videoId, origin), {
    status: 200,
    headers: {
      "content-type": "text/html; charset=utf-8",
      "cache-control": "no-store",
      "referrer-policy": "strict-origin-when-cross-origin",
      "content-security-policy":
        "default-src 'none'; frame-src https://www.youtube.com https://www.youtube-nocookie.com; style-src 'unsafe-inline'; img-src https://i.ytimg.com",
    },
  });
}

async function handleFeedResolve(url: URL): Promise<Response> {
  const input = (url.searchParams.get("input") ?? "").trim().slice(0, 120);
  if (!input) return json(400, { ok: false, c: "bad_input" });
  const cached = resolveCache.get(input.toLowerCase());
  if (cached) return jsonBody(200, { ok: true, ...cached });
  const direct = channelIdFromInput(input);
  if (direct) {
    const resolved = { channelId: direct, title: direct };
    resolveCache.set(input.toLowerCase(), resolved);
    return jsonBody(200, { ok: true, ...resolved });
  }
  const handle = handleFromInput(input);
  if (!handle) return json(400, { ok: false, c: "bad_input" });
  try {
    const upstream = await fetch(`https://www.youtube.com/@${encodeURIComponent(handle)}`);
    if (!upstream.ok) return json(404, { ok: false, c: "channel_missing" });
    const resolved = parseResolvedChannel(await upstream.text());
    if (!resolved) return json(404, { ok: false, c: "channel_missing" });
    resolveCache.set(input.toLowerCase(), resolved);
    return jsonBody(200, { ok: true, ...resolved });
  } catch {
    return json(502, { ok: false, c: "resolve_failed" });
  }
}

async function handleLastFm(url: URL): Promise<Response> {
  const user = (url.searchParams.get("user") ?? "").trim();
  if (!/^[A-Za-z0-9_-]{1,64}$/.test(user)) return json(400, { ok: false, c: "bad_user" });
  try {
    const upstream = await fetch(`https://ws.audioscrobbler.com/1.0/user/${encodeURIComponent(user)}/recenttracks.rss`);
    if (!upstream.ok) return json(404, { ok: false, c: "track_missing" });
    const track = parseLastFmNowPlaying(await upstream.text());
    if (!track) return json(404, { ok: false, c: "track_missing" });
    return jsonBody(200, { ok: true, ...track, source: "lastfm" });
  } catch {
    return json(502, { ok: false, c: "lastfm_failed" });
  }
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

async function fetchLike(
  url: string,
  init?: { method?: string; body?: string; headers?: Record<string, string> },
): Promise<{ ok: boolean; status: number; text: () => Promise<string> }> {
  const response = await fetch(url, {
    method: init?.method ?? "GET",
    body: init?.body,
    headers: init?.headers,
  });
  return { ok: response.ok, status: response.status, text: () => response.text() };
}

function bodyLimit(path: string, method: string): number {
  if (path === "/v1/call-audio" && method === "POST") return CALL_AUDIO_MAX_BYTES;
  if (path === "/v1/call-signal" && method === "POST") return CALL_SIGNAL_MAX_BYTES;
  if (path.startsWith("/v1/sfu/")) return SFU_JSON_MAX_BYTES;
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
