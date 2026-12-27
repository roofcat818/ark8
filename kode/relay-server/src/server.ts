import http from "node:http";
import { WebSocketServer, type WebSocket } from "ws";
import { SWEEP_INTERVAL_MS } from "./constants.js";
import { systemClock, type Clock } from "./clock.js";
import { ZeroLog } from "./log.js";
import {
  decodeBlob,
  encodeBlob,
  parseClientMessage,
  type ServerMessage,
} from "./protocol.js";
import { ephemeralStorageNote, RamStore } from "./store.js";
import { statusPage } from "./status.js";
import { isHex, INVITE_SLOT_HEX_LEN, MAILBOX_HEX_LEN } from "./constants.js";
import {
  channelIdFromInput,
  channelsFor,
  handleFromInput,
  MemoryCache,
  isAllowedMusicURL,
  isYouTubeId,
  oembedEndpoint,
  playerPage,
  parseLastFmNowPlaying,
  parseOembed,
  parseResolvedChannel,
  parseYouTubeFeed,
  mixFeeds,
  normalizeRegion,
  parseDailymotion,
  filterFeedShape,
  youtubeEmbeddable,
  type FeedItem,
  type FetchLike,
} from "./feeds.js";

export interface RelayOptions {
  host?: string;
  port?: number;
  clock?: Clock;
  log?: ZeroLog;
  sweepIntervalMs?: number;
  fetchImpl?: FetchLike;
}

interface SocketState {
  mailboxes: Set<string>;
}

interface CallAudioFrame {
  sender: string;
  seq: number;
  kind: "audio" | "video" | "video_off" | "hangup" | "decline";
  data: Buffer;
  at: number;
}

interface CallAudioWaiter {
  peer: string;
  wake: () => void;
}

interface CallAudioRoom {
  frames: CallAudioFrame[];
  waiters: Set<CallAudioWaiter>;
}

interface CallSignalFrame {
  sender: string;
  seq: number;
  data: Buffer;
  at: number;
}

interface CallSignalWaiter {
  peer: string;
  wake: () => void;
}

interface CallSignalRoom {
  frames: CallSignalFrame[];
  waiters: Set<CallSignalWaiter>;
}

const CALL_AUDIO_MAX_BYTES = 64 * 1024;
const CALL_AUDIO_MAX_FRAMES = 40;
const CALL_AUDIO_TTL_MS = 8_000;
const CALL_AUDIO_WAIT_MS = 10_000;
const CALL_SIGNAL_MAX_BYTES = 64 * 1024;
const CALL_SIGNAL_MAX_FRAMES = 120;
const CALL_SIGNAL_TTL_MS = 60_000;
const CALL_SIGNAL_WAIT_MS = 10_000;

/**
 * Sealed-sender blind-mailbox relay.
 * The process never learns sender identity, recipient identity, or the social graph.
 * Routing keys are rotating opaque mailbox tokens supplied by clients.
 */
export class RelayServer {
  readonly store: RamStore;
  readonly log: ZeroLog;
  readonly clock: Clock;
  private readonly host: string;
  private readonly port: number;
  private readonly sweepIntervalMs: number;
  private readonly fetchImpl: FetchLike;
  private readonly feedCache = new MemoryCache<FeedItem[]>();
  private readonly gifCache = new MemoryCache<Array<{ id: string; previewUrl: string; mp4Url: string; title: string }>>();
  private readonly feedInflight = new Map<string, Promise<FeedItem[]>>();
  private feedWarmTimer: NodeJS.Timeout | null = null;
  private readonly callFrames = new Map<string, { frames: Array<{ from: string; b: string }>; waiters: Set<() => void> }>();
  private readonly callAudioRooms = new Map<string, CallAudioRoom>();
  private readonly callSignalRooms = new Map<string, CallSignalRoom>();
  private readonly resolveCache = new MemoryCache<{ channelId: string; title: string }>();
  private httpServer: http.Server | null = null;
  private wss: WebSocketServer | null = null;
  private sweepTimer: NodeJS.Timeout | null = null;
  private readonly sockets = new Map<WebSocket, SocketState>();
  private readonly callRooms = new Map<string, Set<WebSocket>>();
  private readonly subscribers = new Map<string, Set<WebSocket>>();
  private readonly pollWaiters = new Map<string, Set<() => void>>();
  private readonly ephemeral = new Map<string, Array<{ id: string; blob: Buffer; expiresAt: number }>>();

  constructor(opts: RelayOptions = {}) {
    this.host = opts.host ?? "127.0.0.1";
    this.port = opts.port ?? 8080;
    this.clock = opts.clock ?? systemClock;
    this.log = opts.log ?? new ZeroLog("info");
    this.store = new RamStore(this.clock);
    this.sweepIntervalMs = opts.sweepIntervalMs ?? SWEEP_INTERVAL_MS;
    this.fetchImpl =
      opts.fetchImpl ??
      ((url, init) =>
        fetch(url, {
          method: init?.method ?? "GET",
          body: init?.body,
          headers: { "user-agent": "KODERelay/2.0", accept: "*/*", ...(init?.headers ?? {}) },
          signal: AbortSignal.timeout(3500),
        }));
  }

  async listen(): Promise<{ port: number }> {
    this.httpServer = http.createServer((req, res) => {
      void this.handleHttp(req, res);
    });

    this.wss = new WebSocketServer({ server: this.httpServer });
    this.wss.on("connection", (socket, req) => {
      const url = new URL(req.url ?? "/", "http://relay.local");
      if (url.pathname === "/v1/call-ws") {
        this.onCallConnection(socket, url.searchParams.get("room") ?? "");
        return;
      }
      this.onConnection(socket);
    });

    await new Promise<void>((resolve, reject) => {
      this.httpServer!.once("error", reject);
      this.httpServer!.listen(this.port, this.host, () => resolve());
    });

    this.sweepTimer = setInterval(() => {
      const swept = this.store.sweep();
      this.sweepCallAudio();
      this.sweepCallSignal();
      if (swept.envelopes || swept.invites) {
        this.log.info("sweep", swept);
      }
    }, this.sweepIntervalMs);
    this.sweepTimer.unref();
    void this.warmCuratedFeeds();
    this.feedWarmTimer = setInterval(() => {
      void this.warmCuratedFeeds();
    }, 4 * 60 * 1000);
    this.feedWarmTimer.unref();

    const address = this.httpServer.address();
    const port =
      address && typeof address === "object" ? address.port : this.port;
    this.log.info("listen", { port });
    this.log.info("ephemeral_storage", ephemeralStorageNote(this.store.diskWrites));
    return { port };
  }

  async close(): Promise<void> {
    if (this.sweepTimer) clearInterval(this.sweepTimer);
    this.sweepTimer = null;
    if (this.feedWarmTimer) clearInterval(this.feedWarmTimer);
    this.feedWarmTimer = null;
    for (const socket of this.sockets.keys()) {
      try {
        socket.close();
      } catch {
        /* ignore */
      }
    }
    this.sockets.clear();
    this.subscribers.clear();
    for (const peers of this.callRooms.values()) {
      for (const socket of peers) {
        try { socket.close(); } catch { /* ignore */ }
      }
    }
    this.callRooms.clear();
    for (const room of this.callAudioRooms.values()) {
      for (const waiter of room.waiters) waiter.wake();
    }
    this.callAudioRooms.clear();
    for (const room of this.callSignalRooms.values()) {
      for (const waiter of room.waiters) waiter.wake();
    }
    this.callSignalRooms.clear();
    for (const waiters of this.pollWaiters.values()) {
      for (const wake of waiters) wake();
    }
    this.pollWaiters.clear();
    await new Promise<void>((resolve) => {
      this.wss?.close(() => resolve());
      if (!this.wss) resolve();
    });
    this.httpServer?.closeIdleConnections();
    this.httpServer?.closeAllConnections();
    await new Promise<void>((resolve) => {
      this.httpServer?.close(() => resolve());
      if (!this.httpServer) resolve();
    });
    this.wss = null;
    this.httpServer = null;
  }

  private async handleHttp(
    req: http.IncomingMessage,
    res: http.ServerResponse,
  ): Promise<void> {
    // Do not read or log headers, query strings, or socket addresses.
    const requestUrl = new URL(req.url ?? "/", "http://relay.local");
    const path = requestUrl.pathname;
    if (req.method === "GET" && (path === "/" || path === "")) {
      res.writeHead(200, {
        "content-type": "text/html; charset=utf-8",
        "cache-control": "no-store",
      });
      res.end(statusPage());
      return;
    }
    if (req.method === "GET" && path === "/v1/feeds") {
      await this.handleFeeds(requestUrl, res);
      return;
    }
    if (req.method === "GET" && path === "/v1/gifs") {
      await this.handleGifs(requestUrl, res);
      return;
    }
    if (req.method === "POST" && path === "/v1/call-frame") {
      await this.handleCallFrame(req, res);
      return;
    }
    if (req.method === "POST" && path === "/v1/call-poll") {
      await this.handleCallPoll(req, res);
      return;
    }
    if (req.method === "POST" && path === "/v1/call-audio") {
      await this.handleCallAudioPost(req, requestUrl, res);
      return;
    }
    if (req.method === "GET" && path === "/v1/call-audio") {
      await this.handleCallAudioGet(req, requestUrl, res);
      return;
    }
    if (req.method === "POST" && path === "/v1/call-signal") {
      await this.handleCallSignalPost(req, requestUrl, res);
      return;
    }
    if (req.method === "GET" && path === "/v1/call-signal") {
      await this.handleCallSignalGet(req, requestUrl, res);
      return;
    }
    if (req.method === "GET" && path === "/v1/feeds/player") {
      this.handleFeedPlayer(requestUrl, res);
      return;
    }
    if (req.method === "GET" && path === "/v1/feeds/resolve") {
      await this.handleFeedResolve(requestUrl, res);
      return;
    }
    if (req.method === "GET" && path === "/v1/now-playing/lastfm") {
      await this.handleLastFm(requestUrl, res);
      return;
    }
    if (req.method === "GET" && path === "/v1/now-playing/oembed") {
      await this.handleOembed(requestUrl, res);
      return;
    }
    if (req.method === "GET" && path === "/health") {
      res.writeHead(200, {
        "content-type": "application/json",
        "cache-control": "no-store",
      });
      res.end(JSON.stringify({ ok: true }));
      return;
    }
    if (req.method === "POST" && path === "/invite") {
      const body = await readJson(req);
      const slot = typeof body?.s === "string" ? body.s.toLowerCase() : "";
      const blob = typeof body?.b === "string" ? decodeBlob(body.b) : null;
      if (!isHex(slot, INVITE_SLOT_HEX_LEN) || !blob) {
        json(res, 400, { ok: false, c: "bad_invite" });
        return;
      }
      const stored = this.store.putInvite(slot, blob);
      json(res, stored ? 200 : 409, stored ? { ok: true } : { ok: false, c: "invite_rejected" });
      return;
    }
    if (req.method === "POST" && path === "/v1/send") {
      const body = await readJson(req);
      const items = normalizeSend(body);
      if (!items) {
        json(res, 400, { ok: false, c: "bad_envelope" });
        return;
      }
      for (const item of items) {
        if (item.ephemeral) {
          if (this.hasLiveRecipient(item.mailbox)) {
            this.holdEphemeral(item.mailbox, item.id, item.blob);
            this.fanout(item.mailbox, item.id, item.blob);
            this.wakePollers(item.mailbox);
          }
          continue;
        }
        const stored = this.store.putEnvelope(item.mailbox, item.id, item.blob);
        if (!stored) {
          json(res, 429, { ok: false, c: "queue_full" });
          return;
        }
        this.fanout(item.mailbox, item.id, item.blob);
        this.wakePollers(item.mailbox);
      }
      json(res, 200, { ok: true });
      this.log.info("put", { bytes: items[0]?.blob.length ?? 0 });
      return;
    }
    if (req.method === "POST" && path === "/v1/poll") {
      const body = await readJson(req);
      const mailbox =
        typeof body?.mailbox === "string" ? body.mailbox.toLowerCase() : "";
      const waitMs = clampWait(body?.waitMs);
      if (!isHex(mailbox, MAILBOX_HEX_LEN)) {
        json(res, 400, { ok: false, c: "bad_mailbox" });
        return;
      }
      const envelopes = await this.waitForMail(mailbox, waitMs);
      json(res, 200, { ok: true, envelopes });
      return;
    }
    if (req.method === "POST" && path === "/v1/ack") {
      const body = await readJson(req);
      const mailbox =
        typeof body?.mailbox === "string" ? body.mailbox.toLowerCase() : "";
      const ids = normalizeAckIDs(body);
      if (!isHex(mailbox, MAILBOX_HEX_LEN) || !ids) {
        json(res, 400, { ok: false, c: "bad_ack" });
        return;
      }
      for (const id of ids) this.store.ack(mailbox, id);
      json(res, 200, { ok: true });
      return;
    }
    if (req.method === "POST" && path === "/v1/handshake/create") {
      const body = await readJson(req);
      const slot = typeof body?.slot === "string" ? body.slot.toLowerCase() : "";
      const card = typeof body?.b === "string" ? decodeBlob(body.b) : null;
      if (!isHex(slot, MAILBOX_HEX_LEN) || !card) {
        json(res, 400, { ok: false, c: "bad_handshake" });
        return;
      }
      const stored = this.store.createHandshake(slot, card);
      json(res, stored ? 200 : 409, stored ? { ok: true } : { ok: false, c: "handshake_rejected" });
      return;
    }
    if (req.method === "POST" && path === "/v1/handshake/claim") {
      const body = await readJson(req);
      const slot = typeof body?.slot === "string" ? body.slot.toLowerCase() : "";
      const card = typeof body?.b === "string" ? decodeBlob(body.b) : null;
      if (!isHex(slot, MAILBOX_HEX_LEN) || !card) {
        json(res, 400, { ok: false, c: "bad_handshake" });
        return;
      }
      const host = this.store.claimHandshake(slot, card);
      if (!host) {
        json(res, 404, { ok: false, c: "handshake_missing" });
        return;
      }
      json(res, 200, { ok: true, b: encodeBlob(host) });
      return;
    }
    if (req.method === "POST" && path === "/v1/handshake/poll") {
      const body = await readJson(req);
      const slot = typeof body?.slot === "string" ? body.slot.toLowerCase() : "";
      if (!isHex(slot, MAILBOX_HEX_LEN)) {
        json(res, 400, { ok: false, c: "bad_handshake" });
        return;
      }
      const guest = this.store.pollHandshake(slot);
      if (!guest) {
        json(res, 200, { ok: true, pending: true });
        return;
      }
      json(res, 200, { ok: true, b: encodeBlob(guest) });
      return;
    }
    if (req.method === "POST" && path === "/v1/inbox/purge") {
      const body = await readJson(req);
      const mailbox =
        typeof body?.mailbox === "string" ? body.mailbox.toLowerCase() : "";
      if (!isHex(mailbox, MAILBOX_HEX_LEN)) {
        json(res, 400, { ok: false, c: "bad_mailbox" });
        return;
      }
      this.store.purgeInbox(mailbox);
      json(res, 200, { ok: true });
      return;
    }
    if (req.method === "POST" && path === "/invite/take") {
      const body = await readJson(req);
      const slot = typeof body?.s === "string" ? body.s.toLowerCase() : "";
      if (!isHex(slot, INVITE_SLOT_HEX_LEN)) {
        json(res, 400, { ok: false, c: "bad_invite" });
        return;
      }
      const blob = this.store.takeInvite(slot);
      if (!blob) {
        json(res, 404, { ok: false, c: "invite_missing" });
        return;
      }
      json(res, 200, { ok: true, b: encodeBlob(blob) });
      return;
    }
    res.writeHead(404, { "cache-control": "no-store" });
    res.end();
  }

  private onConnection(socket: WebSocket): void {
    this.sockets.set(socket, { mailboxes: new Set() });
    this.log.info("conn", { open: this.sockets.size });

    socket.on("message", (data) => {
      const raw = typeof data === "string" ? data : data.toString("utf8");
      this.onMessage(socket, raw);
    });
    socket.on("close", () => this.onClose(socket));
    socket.on("error", () => this.onClose(socket));
  }

  private onClose(socket: WebSocket): void {
    const state = this.sockets.get(socket);
    if (!state) return;
    for (const mailbox of state.mailboxes) {
      const set = this.subscribers.get(mailbox);
      if (!set) continue;
      set.delete(socket);
      if (set.size === 0) this.subscribers.delete(mailbox);
    }
    this.sockets.delete(socket);
    this.log.info("disc", { open: this.sockets.size });
  }

  private onMessage(socket: WebSocket, raw: string): void {
    const msg = parseClientMessage(raw);
    if (!msg) {
      this.send(socket, { t: "err", c: "bad_msg" });
      return;
    }
    switch (msg.t) {
      case "ping":
        this.send(socket, { t: "pong" });
        return;
      case "sub":
        this.handleSub(socket, msg.m);
        return;
      case "put":
        this.handlePut(socket, msg.m, msg.id, msg.b, msg.e === true);
        return;
      case "ack":
        this.handleAck(socket, msg.m, msg.id);
        return;
      case "inv.put":
        this.handleInvitePut(socket, msg.s, msg.b);
        return;
      case "inv.take":
        this.handleInviteTake(socket, msg.s);
        return;
    }
  }

  private handleSub(socket: WebSocket, mailboxes: string[]): void {
    const state = this.sockets.get(socket);
    if (!state) return;
    for (const mailbox of mailboxes) {
      state.mailboxes.add(mailbox);
      let set = this.subscribers.get(mailbox);
      if (!set) {
        set = new Set();
        this.subscribers.set(mailbox, set);
      }
      set.add(socket);
      for (const env of this.store.list(mailbox)) {
        this.send(socket, {
          t: "env",
          m: env.mailbox,
          id: env.id,
          b: encodeBlob(env.blob),
        });
      }
    }
    this.send(socket, { t: "ok" });
  }

  private handlePut(
    socket: WebSocket,
    mailbox: string,
    id: string,
    b64: string,
    ephemeral = false,
  ): void {
    const blob = decodeBlob(b64);
    if (!blob) {
      this.send(socket, { t: "err", c: "bad_bucket" });
      return;
    }
    if (ephemeral) {
      if (this.hasLiveRecipient(mailbox)) {
        this.holdEphemeral(mailbox, id, blob);
        this.fanout(mailbox, id, blob, socket);
        this.wakePollers(mailbox);
      }
      this.send(socket, { t: "ok" });
      return;
    }
    const stored = this.store.putEnvelope(mailbox, id, blob);
    if (!stored) {
      this.send(socket, { t: "err", c: "queue_full" });
      return;
    }
    const payload: ServerMessage = {
      t: "env",
      m: mailbox,
      id,
      b: encodeBlob(blob),
    };
    this.fanout(mailbox, id, blob, socket);
    this.wakePollers(mailbox);
    this.send(socket, { t: "ok" });
    this.log.info("put", { bytes: blob.length });
  }

  private fanout(
    mailbox: string,
    id: string,
    blob: Buffer,
    except?: WebSocket,
  ): void {
    const payload: ServerMessage = {
      t: "env",
      m: mailbox,
      id,
      b: encodeBlob(blob),
    };
    const live = this.subscribers.get(mailbox);
    if (!live) return;
    for (const peer of live) {
      if (peer !== except && peer.readyState === peer.OPEN) {
        this.send(peer, payload);
      }
    }
  }

  private holdEphemeral(mailbox: string, id: string, blob: Buffer): void {
    const now = Date.now();
    const next = (this.ephemeral.get(mailbox) ?? []).filter((item) => item.expiresAt > now);
    next.push({ id, blob: Buffer.from(blob), expiresAt: now + 5_000 });
    this.ephemeral.set(mailbox, next);
  }

  private takeEphemeral(mailbox: string): Array<{ m: string; id: string; b: string }> {
    const now = Date.now();
    const live = (this.ephemeral.get(mailbox) ?? []).filter((item) => item.expiresAt > now);
    this.ephemeral.delete(mailbox);
    return live.map((item) => ({ m: mailbox, id: item.id, b: encodeBlob(item.blob) }));
  }

  private hasLiveRecipient(mailbox: string): boolean {
    if ((this.pollWaiters.get(mailbox)?.size ?? 0) > 0) return true;
    return (this.subscribers.get(mailbox)?.size ?? 0) > 0;
  }

  private wakePollers(mailbox: string): void {
    const waiters = this.pollWaiters.get(mailbox);
    if (!waiters) return;
    this.pollWaiters.delete(mailbox);
    for (const wake of waiters) wake();
  }

  private waitForMail(
    mailbox: string,
    waitMs: number,
  ): Promise<Array<{ m: string; id: string; b: string }>> {
    const drain = () => {
      return this.store.list(mailbox).map((env) => ({
        m: env.mailbox,
        id: env.id,
        b: encodeBlob(env.blob),
      })).concat(this.takeEphemeral(mailbox));
    };
    const ready = drain();
    if (ready.length > 0 || waitMs <= 0) return Promise.resolve(ready);
    return new Promise((resolve) => {
      let settled = false;
      const finish = () => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        const set = this.pollWaiters.get(mailbox);
        set?.delete(finish);
        if (set && set.size === 0) this.pollWaiters.delete(mailbox);
        resolve(drain());
      };
      const timer = setTimeout(finish, waitMs);
      let set = this.pollWaiters.get(mailbox);
      if (!set) {
        set = new Set();
        this.pollWaiters.set(mailbox, set);
      }
      set.add(finish);
    });
  }

  private async handleFeeds(url: URL, res: http.ServerResponse): Promise<void> {
    const category = (url.searchParams.get("category") ?? "all").toLowerCase();
    const region = normalizeRegion(url.searchParams.get("region"));
    const custom = (url.searchParams.get("channels") ?? "")
      .split(",")
      .map((value) => value.trim())
      .filter(Boolean);
    const channels = channelsFor(category, custom);
    const cacheKey = `${category}|${region}|${channels.join(",")}`;
    const stale = this.feedCache.peek(cacheKey);
    if (stale) {
      jsonBody(res, 200, { ok: true, items: stale });
      if (!this.feedCache.isFresh(cacheKey)) void this.refreshFeeds(cacheKey, category, region, channels);
      return;
    }
    const items = await this.refreshFeeds(cacheKey, category, region, channels);
    jsonBody(res, 200, { ok: true, items });
  }

  private async warmCuratedFeeds(): Promise<void> {
    const categories = ["all", "tech", "comedy", "music", "science", "sports", "gaming"];
    for (const region of ["GLOBAL", "TR"]) {
      for (const category of categories) {
        const channels = channelsFor(category, []);
        const cacheKey = `${category}|${region}|${channels.join(",")}`;
        await this.refreshFeeds(cacheKey, category, region, channels);
      }
    }
  }

  private refreshFeeds(cacheKey: string, category: string, region: string, channels: string[]): Promise<FeedItem[]> {
    const existing = this.feedInflight.get(cacheKey);
    if (existing) return existing;
    const job = this.buildFeeds(category, region, channels)
      .then((items) => {
        if (items.length) this.feedCache.set(cacheKey, items);
        return items.length ? items : (this.feedCache.peek(cacheKey) ?? []);
      })
      .finally(() => this.feedInflight.delete(cacheKey));
    this.feedInflight.set(cacheKey, job);
    return job;
  }

  private async buildFeeds(category: string, region: string, channels: string[]): Promise<FeedItem[]> {
    const youtube: FeedItem[] = [];
    for (const channel of channels) {
      try {
        const upstream = await this.fetchImpl(
          `https://www.youtube.com/feeds/videos.xml?channel_id=${encodeURIComponent(channel)}`,
        );
        if (!upstream.ok) continue;
        youtube.push(...parseYouTubeFeed(await upstream.text(), category));
      } catch {
        /* skip a single upstream miss */
      }
    }
    const shaped = filterFeedShape(youtube, category);
    const playable: FeedItem[] = [];
    for (const item of shaped.slice(0, 12)) {
      if (await youtubeEmbeddable(item.id, region, this.fetchImpl)) playable.push(item);
    }
    if (category === "all") return playable;
    const daily = await this.fetchFeedJson(
      "https://api.dailymotion.com/videos?fields=id,title,owner.screenname,thumbnail_url,created_time&limit=8",
      (raw) => parseDailymotion(raw, category),
    );
    return mixFeeds([playable, daily]);
  }

  private async handleGifs(url: URL, res: http.ServerResponse): Promise<void> {
    const query = (url.searchParams.get("q") ?? "").trim().slice(0, 80);
    const cacheKey = query || "__trending__";
    const cached = this.gifCache.peek(cacheKey);
    if (cached) {
      jsonBody(res, 200, { ok: true, items: cached });
      return;
    }
    const endpoint = query
      ? `https://api.giphy.com/v1/gifs/search?api_key=sXpGFDGZs0Dv1mmNFvYaGUvYwKX0PWIh&q=${encodeURIComponent(query)}&limit=24&rating=pg`
      : "https://api.giphy.com/v1/gifs/trending?api_key=sXpGFDGZs0Dv1mmNFvYaGUvYwKX0PWIh&limit=24&rating=pg";
    try {
      const upstream = await this.fetchImpl(endpoint);
      if (!upstream.ok) {
        jsonBody(res, 200, { ok: true, items: [] });
        return;
      }
      const json = JSON.parse(await upstream.text()) as {
        data?: Array<{ id?: string; title?: string; images?: Record<string, { url?: string; mp4?: string }> }>;
      };
      const items = (json.data ?? []).flatMap((gif) => {
        const preview = gif.images?.fixed_height?.url ?? gif.images?.original?.url ?? "";
        const mp4 = gif.images?.original_mp4?.mp4 ?? gif.images?.fixed_height?.mp4 ?? "";
        if (!gif.id || (!preview && !mp4)) return [];
        return [{ id: gif.id, previewUrl: preview, mp4Url: mp4, title: gif.title ?? "" }];
      });
      this.gifCache.set(cacheKey, items);
      jsonBody(res, 200, { ok: true, items });
    } catch {
      jsonBody(res, 200, { ok: true, items: [] });
    }
  }

  private async handleCallFrame(req: http.IncomingMessage, res: http.ServerResponse): Promise<void> {
    const body = await readJson(req);
    const room = typeof body?.room === "string" ? body.room : "";
    const from = typeof body?.from === "string" ? body.from : "";
    const blob = typeof body?.b === "string" ? body.b : "";
    if (!/^[A-Za-z0-9_-]{16,128}$/.test(room) || !/^[A-Za-z0-9_-]{8,64}$/.test(from) || !blob || blob.length > 24_000) {
      json(res, 400, { ok: false, c: "bad_frame" });
      return;
    }
    const slot = this.callFrames.get(room) ?? { frames: [], waiters: new Set<() => void>() };
    slot.frames.push({ from, b: blob });
    if (slot.frames.length > 64) slot.frames.splice(0, slot.frames.length - 64);
    this.callFrames.set(room, slot);
    for (const wake of slot.waiters) wake();
    slot.waiters.clear();
    json(res, 200, { ok: true });
  }

  private callAudioRoom(room: string): CallAudioRoom {
    const existing = this.callAudioRooms.get(room);
    if (existing) return existing;
    const created: CallAudioRoom = { frames: [], waiters: new Set() };
    this.callAudioRooms.set(room, created);
    return created;
  }

  private pruneCallAudio(slot: CallAudioRoom, now = Date.now()): void {
    slot.frames = slot.frames.filter((frame) => now - frame.at <= CALL_AUDIO_TTL_MS);
    if (slot.frames.length > CALL_AUDIO_MAX_FRAMES) {
      slot.frames.splice(0, slot.frames.length - CALL_AUDIO_MAX_FRAMES);
    }
  }

  private sweepCallAudio(): void {
    const now = Date.now();
    for (const [room, slot] of this.callAudioRooms) {
      this.pruneCallAudio(slot, now);
      if (slot.frames.length === 0 && slot.waiters.size === 0) this.callAudioRooms.delete(room);
    }
  }

  private wakeCallAudio(slot: CallAudioRoom, sender: string): void {
    for (const waiter of [...slot.waiters]) {
      if (waiter.peer !== sender) waiter.wake();
    }
  }

  private takeCallAudio(slot: CallAudioRoom, peer: string, after: number): CallAudioFrame[] {
    this.pruneCallAudio(slot);
    return slot.frames.filter((frame) => frame.sender !== peer && frame.seq > after);
  }

  private async handleCallAudioPost(
    req: http.IncomingMessage,
    url: URL,
    res: http.ServerResponse,
  ): Promise<void> {
    const room = url.searchParams.get("room") ?? "";
    const sender = url.searchParams.get("sender") ?? "";
    const seqRaw = url.searchParams.get("seq");
    const seq = seqRaw == null || seqRaw === "" ? Number.NaN : Number(seqRaw);
    const kindRaw = (url.searchParams.get("kind") ?? "audio").toLowerCase();
    const kind =
      kindRaw === "hangup" || kindRaw === "decline" || kindRaw === "video" || kindRaw === "video_off"
        ? kindRaw
        : kindRaw === "audio"
          ? "audio"
          : null;
    if (!/^[A-Za-z0-9_-]{16,128}$/.test(room) || !/^[A-Za-z0-9_-]{8,64}$/.test(sender) || !Number.isInteger(seq) || seq < 0 || !kind) {
      json(res, 400, { ok: false, c: "bad_call_audio" });
      return;
    }
    const body = await readBinary(req, CALL_AUDIO_MAX_BYTES);
    if (!body || ((kind === "audio" || kind === "video") && body.length === 0)) {
      json(res, 400, { ok: false, c: "bad_call_audio" });
      return;
    }
    const slot = this.callAudioRoom(room);
    this.pruneCallAudio(slot);
    slot.frames.push({ sender, seq, kind, data: body, at: Date.now() });
    this.pruneCallAudio(slot);
    this.wakeCallAudio(slot, sender);
    res.writeHead(204, { "cache-control": "no-store" });
    res.end();
  }

  private async handleCallAudioGet(
    req: http.IncomingMessage,
    url: URL,
    res: http.ServerResponse,
  ): Promise<void> {
    const room = url.searchParams.get("room") ?? "";
    const peer = url.searchParams.get("peer") ?? "";
    const after = Number(url.searchParams.get("after") ?? "-1");
    const waitMs = Math.min(CALL_AUDIO_WAIT_MS, Math.max(0, Number(url.searchParams.get("wait") ?? CALL_AUDIO_WAIT_MS)));
    if (!/^[A-Za-z0-9_-]{16,128}$/.test(room) || !/^[A-Za-z0-9_-]{8,64}$/.test(peer) || !Number.isFinite(after)) {
      json(res, 400, { ok: false, c: "bad_call_audio" });
      return;
    }
    const slot = this.callAudioRoom(room);
    let frames = this.takeCallAudio(slot, peer, after);
    if (!frames.length && waitMs > 0) {
      await new Promise<void>((resolve) => {
        const waiter: CallAudioWaiter = {
          peer,
          wake: () => {
            clearTimeout(timer);
            slot.waiters.delete(waiter);
            resolve();
          },
        };
        const timer = setTimeout(() => {
          slot.waiters.delete(waiter);
          resolve();
        }, waitMs);
        slot.waiters.add(waiter);
        res.on("close", () => waiter.wake());
      });
      frames = this.takeCallAudio(slot, peer, after);
    }
    jsonBody(res, 200, {
      frames: frames.map((frame) => ({
        seq: frame.seq,
        kind: frame.kind,
        dataBase64: frame.data.toString("base64"),
      })),
    });
  }

  private callSignalRoom(room: string): CallSignalRoom {
    const existing = this.callSignalRooms.get(room);
    if (existing) return existing;
    const created: CallSignalRoom = { frames: [], waiters: new Set() };
    this.callSignalRooms.set(room, created);
    return created;
  }

  private pruneCallSignal(slot: CallSignalRoom, now = Date.now()): void {
    slot.frames = slot.frames.filter((frame) => now - frame.at <= CALL_SIGNAL_TTL_MS);
    if (slot.frames.length > CALL_SIGNAL_MAX_FRAMES) {
      slot.frames.splice(0, slot.frames.length - CALL_SIGNAL_MAX_FRAMES);
    }
  }

  private sweepCallSignal(): void {
    const now = Date.now();
    for (const [room, slot] of this.callSignalRooms) {
      this.pruneCallSignal(slot, now);
      if (slot.frames.length === 0 && slot.waiters.size === 0) this.callSignalRooms.delete(room);
    }
  }

  private wakeCallSignal(slot: CallSignalRoom, sender: string): void {
    for (const waiter of [...slot.waiters]) {
      if (waiter.peer !== sender) waiter.wake();
    }
  }

  private takeCallSignal(slot: CallSignalRoom, peer: string, after: number): CallSignalFrame[] {
    this.pruneCallSignal(slot);
    return slot.frames.filter((frame) => frame.sender !== peer && frame.seq > after);
  }

  private async handleCallSignalPost(
    req: http.IncomingMessage,
    url: URL,
    res: http.ServerResponse,
  ): Promise<void> {
    const room = url.searchParams.get("room") ?? "";
    const sender = url.searchParams.get("sender") ?? "";
    const seqRaw = url.searchParams.get("seq");
    const seq = seqRaw == null || seqRaw === "" ? Number.NaN : Number(seqRaw);
    if (!/^[A-Za-z0-9_-]{16,128}$/.test(room) || !/^[A-Za-z0-9_-]{8,64}$/.test(sender) || !Number.isInteger(seq) || seq < 0) {
      json(res, 400, { ok: false, c: "bad_call_signal" });
      return;
    }
    const body = await readBinary(req, CALL_SIGNAL_MAX_BYTES);
    if (!body || body.length === 0) {
      json(res, 400, { ok: false, c: "bad_call_signal" });
      return;
    }
    const slot = this.callSignalRoom(room);
    this.pruneCallSignal(slot);
    slot.frames.push({ sender, seq, data: body, at: Date.now() });
    this.pruneCallSignal(slot);
    this.wakeCallSignal(slot, sender);
    res.writeHead(204, { "cache-control": "no-store" });
    res.end();
  }

  private async handleCallSignalGet(
    req: http.IncomingMessage,
    url: URL,
    res: http.ServerResponse,
  ): Promise<void> {
    const room = url.searchParams.get("room") ?? "";
    const peer = url.searchParams.get("peer") ?? "";
    const after = Number(url.searchParams.get("after") ?? "-1");
    const waitMs = Math.min(CALL_SIGNAL_WAIT_MS, Math.max(0, Number(url.searchParams.get("wait") ?? CALL_SIGNAL_WAIT_MS)));
    if (!/^[A-Za-z0-9_-]{16,128}$/.test(room) || !/^[A-Za-z0-9_-]{8,64}$/.test(peer) || !Number.isFinite(after)) {
      json(res, 400, { ok: false, c: "bad_call_signal" });
      return;
    }
    const slot = this.callSignalRoom(room);
    let frames = this.takeCallSignal(slot, peer, after);
    if (!frames.length && waitMs > 0) {
      await new Promise<void>((resolve) => {
        const waiter: CallSignalWaiter = {
          peer,
          wake: () => {
            clearTimeout(timer);
            slot.waiters.delete(waiter);
            resolve();
          },
        };
        const timer = setTimeout(() => {
          slot.waiters.delete(waiter);
          resolve();
        }, waitMs);
        slot.waiters.add(waiter);
        res.on("close", () => waiter.wake());
      });
      frames = this.takeCallSignal(slot, peer, after);
    }
    jsonBody(res, 200, {
      frames: frames.map((frame) => ({
        seq: frame.seq,
        dataBase64: frame.data.toString("base64"),
      })),
    });
  }

  private async handleCallPoll(req: http.IncomingMessage, res: http.ServerResponse): Promise<void> {
    const body = await readJson(req);
    const room = typeof body?.room === "string" ? body.room : "";
    const peer = typeof body?.peer === "string" ? body.peer : "";
    const waitMs = Math.min(1500, Math.max(0, Number(body?.waitMs ?? 800)));
    if (!/^[A-Za-z0-9_-]{16,128}$/.test(room) || !/^[A-Za-z0-9_-]{8,64}$/.test(peer)) {
      json(res, 400, { ok: false, c: "bad_poll" });
      return;
    }
    const slot = this.callFrames.get(room) ?? { frames: [], waiters: new Set<() => void>() };
    this.callFrames.set(room, slot);
    const take = () => {
      const mine = slot.frames.filter((frame) => frame.from !== peer);
      slot.frames = slot.frames.filter((frame) => frame.from === peer);
      return mine;
    };
    let frames = take();
    if (!frames.length && waitMs > 0) {
      await new Promise<void>((resolve) => {
        const timer = setTimeout(resolve, waitMs);
        slot.waiters.add(() => {
          clearTimeout(timer);
          resolve();
        });
      });
      frames = take();
    }
    jsonBody(res, 200, { ok: true, frames });
  }

  private async fetchFeedJson(url: string, parse: (raw: string) => FeedItem[]): Promise<FeedItem[]> {
    try {
      const upstream = await this.fetchImpl(url);
      if (!upstream.ok) return [];
      return parse(await upstream.text());
    } catch {
      return [];
    }
  }

  private onCallConnection(socket: WebSocket, room: string): void {
    if (!/^[A-Za-z0-9_-]{16,128}$/.test(room)) {
      socket.close();
      return;
    }
    let peers = this.callRooms.get(room);
    if (!peers) {
      peers = new Set();
      this.callRooms.set(room, peers);
    }
    if (peers.size >= 2) {
      socket.close();
      return;
    }
    peers.add(socket);
    socket.on("message", (data, isBinary) => {
      const live = this.callRooms.get(room);
      if (!live) return;
      for (const peer of live) {
        if (peer !== socket && peer.readyState === peer.OPEN) {
          peer.send(data, { binary: isBinary });
        }
      }
    });
    const leave = () => {
      const live = this.callRooms.get(room);
      if (!live) return;
      live.delete(socket);
      if (live.size === 0) this.callRooms.delete(room);
    };
    socket.on("close", leave);
    socket.on("error", leave);
  }

  private handleFeedPlayer(url: URL, res: http.ServerResponse): void {
    const videoId = (url.searchParams.get("v") ?? "").trim();
    if (!isYouTubeId(videoId)) {
      json(res, 400, { ok: false, c: "bad_video" });
      return;
    }
    res.writeHead(200, {
      "content-type": "text/html; charset=utf-8",
      "cache-control": "no-store",
      "referrer-policy": "strict-origin-when-cross-origin",
      "content-security-policy": "default-src 'none'; frame-src https://www.youtube.com https://www.youtube-nocookie.com; style-src 'unsafe-inline'; img-src https://i.ytimg.com",
    });
    res.end(playerPage(videoId));
  }

  private async handleFeedResolve(url: URL, res: http.ServerResponse): Promise<void> {
    const input = (url.searchParams.get("input") ?? "").trim();
    if (!input) {
      json(res, 400, { ok: false, c: "bad_input" });
      return;
    }
    const cached = this.resolveCache.get(input.toLowerCase());
    if (cached) {
      jsonBody(res, 200, { ok: true, ...cached });
      return;
    }
    const direct = channelIdFromInput(input);
    if (direct) {
      const resolved = { channelId: direct, title: direct };
      this.resolveCache.set(input.toLowerCase(), resolved);
      jsonBody(res, 200, { ok: true, ...resolved });
      return;
    }
    const handle = handleFromInput(input);
    if (!handle) {
      json(res, 400, { ok: false, c: "bad_input" });
      return;
    }
    try {
      const upstream = await this.fetchImpl(`https://www.youtube.com/@${encodeURIComponent(handle)}`);
      if (!upstream.ok) {
        json(res, 404, { ok: false, c: "channel_missing" });
        return;
      }
      const resolved = parseResolvedChannel(await upstream.text());
      if (!resolved) {
        json(res, 404, { ok: false, c: "channel_missing" });
        return;
      }
      this.resolveCache.set(input.toLowerCase(), resolved);
      jsonBody(res, 200, { ok: true, ...resolved });
    } catch {
      json(res, 502, { ok: false, c: "resolve_failed" });
    }
  }

  private async handleLastFm(url: URL, res: http.ServerResponse): Promise<void> {
    const user = (url.searchParams.get("user") ?? "").trim();
    if (!/^[A-Za-z0-9_-]{1,64}$/.test(user)) {
      json(res, 400, { ok: false, c: "bad_user" });
      return;
    }
    try {
      const upstream = await this.fetchImpl(
        `https://ws.audioscrobbler.com/1.0/user/${encodeURIComponent(user)}/recenttracks.rss`,
      );
      if (!upstream.ok) {
        json(res, 404, { ok: false, c: "track_missing" });
        return;
      }
      const track = parseLastFmNowPlaying(await upstream.text());
      if (!track) {
        json(res, 404, { ok: false, c: "track_missing" });
        return;
      }
      jsonBody(res, 200, { ok: true, ...track, source: "lastfm" });
    } catch {
      json(res, 502, { ok: false, c: "lastfm_failed" });
    }
  }

  private async handleOembed(url: URL, res: http.ServerResponse): Promise<void> {
    const songUrl = (url.searchParams.get("url") ?? "").trim();
    if (!isAllowedMusicURL(songUrl)) {
      json(res, 400, { ok: false, c: "bad_url" });
      return;
    }
    const endpoint = oembedEndpoint(songUrl);
    try {
      if (endpoint) {
        const upstream = await this.fetchImpl(endpoint);
        if (!upstream.ok) {
          json(res, 404, { ok: false, c: "track_missing" });
          return;
        }
        const track = parseOembed(await upstream.text(), songUrl);
        if (!track) {
          json(res, 404, { ok: false, c: "track_missing" });
          return;
        }
        jsonBody(res, 200, { ok: true, ...track });
        return;
      }
      const upstream = await this.fetchImpl(songUrl);
      if (!upstream.ok) {
        json(res, 404, { ok: false, c: "track_missing" });
        return;
      }
      const html = await upstream.text();
      const title =
        html.match(/<meta property="og:title" content="([^"]+)"/)?.[1] ??
        html.match(/<title>([^<]+)<\/title>/)?.[1] ??
        "";
      if (!title) {
        json(res, 404, { ok: false, c: "track_missing" });
        return;
      }
      jsonBody(res, 200, {
        ok: true,
        title,
        artist: html.match(/<meta property="og:description" content="([^"]+)"/)?.[1] ?? "",
        url: songUrl,
        source: "link",
      });
    } catch {
      json(res, 502, { ok: false, c: "oembed_failed" });
    }
  }

  private handleAck(socket: WebSocket, mailbox: string, id: string): void {
    this.store.ack(mailbox, id);
    this.send(socket, { t: "ok" });
  }

  private handleInvitePut(socket: WebSocket, slot: string, b64: string): void {
    const blob = decodeBlob(b64);
    if (!blob) {
      this.send(socket, { t: "err", c: "bad_bucket" });
      return;
    }
    const ok = this.store.putInvite(slot, blob);
    if (!ok) {
      this.send(socket, { t: "err", c: "invite_rejected" });
      return;
    }
    this.send(socket, { t: "inv.ok" });
  }

  private handleInviteTake(socket: WebSocket, slot: string): void {
    const blob = this.store.takeInvite(slot);
    if (!blob) {
      this.send(socket, { t: "err", c: "invite_missing" });
      return;
    }
    this.send(socket, { t: "inv.blob", b: encodeBlob(blob) });
  }

  private send(socket: WebSocket, msg: ServerMessage): void {
    if (socket.readyState === socket.OPEN) {
      socket.send(JSON.stringify(msg));
    }
  }
}

function json(
  res: http.ServerResponse,
  status: number,
  body: Record<string, unknown>,
): void {
  jsonBody(res, status, body);
}

function jsonBody(res: http.ServerResponse, status: number, body: unknown): void {
  res.writeHead(status, {
    "content-type": "application/json",
    "cache-control": "no-store",
  });
  res.end(JSON.stringify(body));
}

function clampWait(value: unknown): number {
  const n = typeof value === "number" ? value : Number(value);
  if (!Number.isFinite(n) || n < 0) return 0;
  return Math.min(15_000, Math.floor(n));
}

function normalizeAckIDs(body: Record<string, unknown> | null): string[] | null {
  if (!body) return null;
  const raw = Array.isArray(body.ids) ? body.ids : body.id != null ? [body.id] : [];
  const ids: string[] = [];
  for (const value of raw) {
    if (typeof value !== "string") return null;
    const id = value.toLowerCase();
    if (!isHex(id, 32)) return null;
    ids.push(id);
  }
  return ids.length > 0 ? ids : null;
}

function normalizeSend(
  body: Record<string, unknown> | null,
): Array<{ mailbox: string; id: string; blob: Buffer; ephemeral: boolean }> | null {
  if (!body) return null;
  const rawItems = Array.isArray(body.envelopes) ? body.envelopes : [body];
  const items: Array<{ mailbox: string; id: string; blob: Buffer; ephemeral: boolean }> = [];
  for (const raw of rawItems) {
    if (!raw || typeof raw !== "object") return null;
    const item = raw as Record<string, unknown>;
    const mailbox =
      typeof item.mailbox === "string"
        ? item.mailbox.toLowerCase()
        : typeof item.m === "string"
          ? item.m.toLowerCase()
          : "";
    const id = typeof item.id === "string" ? item.id.toLowerCase() : "";
    const blob = typeof item.b === "string" ? decodeBlob(item.b) : null;
    if (!isHex(mailbox, 64) || !isHex(id, 32) || !blob) return null;
    items.push({ mailbox, id, blob, ephemeral: item.e === true });
  }
  return items.length > 0 ? items : null;
}

function readBinary(req: http.IncomingMessage, maxBytes: number): Promise<Buffer | null> {
  return new Promise((resolve) => {
    const chunks: Buffer[] = [];
    let size = 0;
    req.on("data", (chunk: Buffer) => {
      size += chunk.length;
      if (size > maxBytes) {
        req.destroy();
        resolve(null);
        return;
      }
      chunks.push(chunk);
    });
    req.on("end", () => resolve(Buffer.concat(chunks)));
    req.on("error", () => resolve(null));
  });
}

function readJson(
  req: http.IncomingMessage,
): Promise<Record<string, unknown> | null> {
  return new Promise((resolve) => {
    const chunks: Buffer[] = [];
    let size = 0;
    req.on("data", (chunk: Buffer) => {
      size += chunk.length;
      if (size > 8_000_000) {
        req.destroy();
        resolve(null);
        return;
      }
      chunks.push(chunk);
    });
    req.on("end", () => {
      try {
        const parsed = JSON.parse(Buffer.concat(chunks).toString("utf8")) as unknown;
        resolve(parsed && typeof parsed === "object" ? (parsed as Record<string, unknown>) : null);
      } catch {
        resolve(null);
      }
    });
    req.on("error", () => resolve(null));
  });
}
