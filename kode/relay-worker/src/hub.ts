import { DurableObject } from "cloudflare:workers";
import {
  CALL_AUDIO_MAX_BYTES,
  CALL_AUDIO_MAX_FRAMES,
  CALL_AUDIO_TTL_MS,
  CALL_AUDIO_WAIT_MS,
  CALL_FRAMES_PER_SEC,
  CALL_SIGNAL_MAX_BYTES,
  CALL_SIGNAL_MAX_FRAMES,
  CALL_SIGNAL_TTL_MS,
  CALL_SIGNAL_WAIT_MS,
  ENVELOPE_ID_HEX_LEN,
  INVITE_SLOT_HEX_LEN,
  MAILBOX_DRAIN_PAGE,
  MAILBOX_HEX_LEN,
  MAX_JSON_BYTES,
  MAX_SUBSCRIPTIONS_PER_SOCKET,
  MAX_WS_GLOBAL,
  MAX_WS_MESSAGE_BYTES,
  MAX_ALAN_INVITES,
  MAX_WS_PER_IDENTITY,
  PEER_RE,
  ROOM_RE,
  WS_MSG_PER_SEC,
  WS_SOCKET_COOLDOWN_BURST,
  WS_SOCKET_FLOOD_CLOSE_MS,
  WS_SOCKET_FLOOD_COOLDOWN_MS,
  WS_SOCKET_MSG_BURST,
  WS_SOCKET_MSG_PER_SEC,
  WS_SUB_PER_10S,
  isHex,
} from "./constants";
import type { Env } from "./env";
import { SlidingWindow } from "./limits";
import {
  b64ToBytes,
  bytesToB64,
  decodeBlob,
  decodeEnvelopeBlob,
  encodeBlob,
  parseClientMessage,
  type ServerMessage,
} from "./protocol";
import { DurableEnvelopeStore, storageDisk } from "./durable-envelopes";
import { RamStore } from "./store";

interface EphemeralEnvelope {
  id: string;
  blob: Uint8Array;
  expiresAt: number;
}

type CircleRole = "admin" | "moderator" | "member";

interface CircleRecord {
  id: string;
  kind: "group" | "alan";
  owner: string;
  members: string[];
  slots: string[];
  roles?: Record<string, CircleRole>;
  kodi?: boolean;
  kodiWelcome?: string;
  kodiJoinSeq?: Record<string, number>;
  kodiBans?: string[];
  kodiMutes?: Record<string, number>;
  kodiBoxes?: string[];
  kodiGiveaway?: { id: string; open: boolean; entrants: string[]; winner?: string; prize: string };
  kodiEvents?: Array<{ id: string; fireAt: number; title: string; announced?: boolean }>;
  kodiActivity?: Record<string, number>;
  kodiRulesOn?: boolean;
  kodiRules?: string;
  kodiRulesExempt?: string[];
  kodiRulesAccepted?: string[];
  kodiAuto?: string;
  kodiFilterOn?: boolean;
  kodiFilter?: string;
  kodiClaims?: string[];
}

interface KodiNotice {
  id: string;
  alan: string;
  member: string;
  at: number;
  welcome: string;
}

const KODI_NOTICE_TTL_MS = 30 * 24 * 60 * 60 * 1000;
const KODI_NOTICE_CAP = 60;
const KODI_WELCOME_DEFAULT = "Hoş geldin @{ad}!";
/** Flip to true to allow admins to turn Alan Kodi off. */
const KODI_REMOVAL_ENABLED = false;

function cleanKodiWelcome(raw: unknown): string | null {
  if (typeof raw !== "string") return null;
  const text = raw.trim();
  if (!text || text.length > 180) return null;
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i);
    if (code < 32) return null;
  }
  return text;
}

function circleRole(circle: CircleRecord, identity: string): CircleRole {
  if (identity === circle.owner) return "admin";
  const role = circle.roles?.[identity];
  if (role === "admin" || role === "moderator") return role;
  return "member";
}

function canModerateCircle(circle: CircleRecord, identity: string): boolean {
  const role = circleRole(circle, identity);
  return role === "admin" || role === "moderator";
}

interface SocketAttach {
  identity: string;
  mailboxes: string[];
  room?: string;
  peer?: string;
  subKey?: string;
  sid?: number;
}

interface SocketRate {
  tokens: number;
  updated: number;
  floodSince: number | null;
  lastDrop: number;
}

interface CallAudioFrame {
  sender: string;
  seq: number;
  kind: "audio" | "video" | "video_off" | "hangup" | "decline";
  data: Uint8Array;
  at: number;
}

interface CallSignalFrame {
  sender: string;
  seq: number;
  data: Uint8Array;
  at: number;
}

interface CallAudioRoom {
  frames: CallAudioFrame[];
  waiters: Set<{ peer: string; wake: () => void }>;
  nextSeq: number;
}

interface CallSignalRoom {
  frames: CallSignalFrame[];
  waiters: Set<{ peer: string; wake: () => void }>;
}

export class RelayHubV3 extends DurableObject<Env> {
  readonly store = new RamStore();
  private readonly pollWaiters = new Map<string, Set<() => void>>();
  private readonly ephemeral = new Map<string, EphemeralEnvelope[]>();
  private readonly callAudioRooms = new Map<string, CallAudioRoom>();
  private readonly callSignalRooms = new Map<string, CallSignalRoom>();
  private readonly alanInvites = new Map<string, { blob: Uint8Array; expiresAt: number }>();
  private readonly handshakeWaiters = new Map<string, Set<() => void>>();
  private readonly circles = new Map<string, CircleRecord>();
  private readonly alanMailboxes = new Map<string, string>();
  private readonly wsMsgWindow = new SlidingWindow(WS_MSG_PER_SEC, 1000);
  private readonly wsSubWindow = new SlidingWindow(WS_SUB_PER_10S, 10_000);
  private readonly callFrameWindow = new SlidingWindow(CALL_FRAMES_PER_SEC, 1000);
  private readonly socketRates = new Map<number, SocketRate>();
  private readonly identityFloodUntil = new Map<string, number>();
  private nextSocketId = 1;
  private readonly durable: DurableEnvelopeStore;
  private restored = false;
  private lastOrphanSweepAt = 0;

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    this.durable = new DurableEnvelopeStore(storageDisk(ctx.storage));
    this.ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair('{"t":"ping"}', '{"t":"pong"}'));
  }

  private async restoreDurable(): Promise<void> {
    if (this.restored) return;
    this.restored = true;
    const rows = await this.durable.load();
    for (const env of rows) {
      this.store.putEnvelope(env.mailbox, env.id, env.blob, env.soft === true);
    }
    const invites = await this.ctx.storage.list<{ blob: Uint8Array; expiresAt: number }>({ prefix: "alan:" });
    const now = Date.now();
    for (const [key, rec] of invites) {
      if (rec.expiresAt > now) this.alanInvites.set(key.slice(5), rec);
      else await this.ctx.storage.delete(key);
    }
    const circles = await this.ctx.storage.list<CircleRecord>({ prefix: "cir:" });
    for (const [key, rec] of circles) this.circles.set(key.slice(4), rec);
    const boxes = await this.ctx.storage.list<string>({ prefix: "kbox:" });
    for (const [key, alan] of boxes) this.alanMailboxes.set(key.slice(5), alan);
    this.lastOrphanSweepAt = (await this.ctx.storage.get<number>("meta:lastOrphanSweep")) ?? 0;
    const pairInvites = await this.ctx.storage.list<{ slot: string; blob: Uint8Array; storedAt: number; expiresAt: number }>({
      prefix: "inv:",
    });
    for (const [key, rec] of pairInvites) {
      const blob = asBytes(rec.blob);
      if (blob && rec.expiresAt > now) this.store.restoreInvite({ ...rec, blob });
      else await this.ctx.storage.delete(key);
    }
    const handshakes = await this.ctx.storage.list<{
      slot: string;
      hostCard: Uint8Array;
      guestCard: Uint8Array | null;
      storedAt: number;
      expiresAt: number;
    }>({ prefix: "hs:" });
    for (const [key, rec] of handshakes) {
      const hostCard = asBytes(rec.hostCard);
      const guestCard = rec.guestCard ? asBytes(rec.guestCard) : null;
      if (hostCard && rec.expiresAt > now) this.store.restoreHandshake({ ...rec, hostCard, guestCard });
      else await this.ctx.storage.delete(key);
    }
  }

  async fetch(request: Request): Promise<Response> {
    await this.restoreDurable();
    this.ensureAwake();
    const url = new URL(request.url);
    if (request.headers.get("Upgrade")?.toLowerCase() === "websocket" && url.pathname === "/v1/ws") {
      return this.acceptSocket(request);
    }
    return this.handleHttp(request, url);
  }

  async alarm(): Promise<void> {
    this.restored = false;
    await this.restoreDurable();
    this.sweepAll();
    await this.sweepOrphans();
    await this.dropExpiredPairing();
    await this.scheduleSweep();
  }

  async webSocketMessage(ws: WebSocket, message: string | ArrayBuffer): Promise<void> {
    await this.restoreDurable();
    this.ensureAwake();
    const attach = this.readAttach(ws);
    if (!attach) {
      ws.close(1008, "no_auth");
      return;
    }
    if (typeof message !== "string") {
      if (message.byteLength > MAX_WS_MESSAGE_BYTES) {
        this.send(ws, { t: "err", c: "too_large" });
        return;
      }
      this.onCallBinary(ws, attach, new Uint8Array(message));
      return;
    }
    if (message.length > MAX_WS_MESSAGE_BYTES) {
      this.send(ws, { t: "err", c: "too_large" });
      return;
    }
    const parsed = parseClientMessage(message);
    const callMedia = parsed?.t === "call.audio" || parsed?.t === "call.signal";
    if (!callMedia && !this.allowSocketMessage(ws, attach)) {
      this.send(ws, { t: "err", c: "rate_limited", id: parsed?.t === "put" ? parsed.id : undefined });
      return;
    }
    if (!callMedia && !this.wsMsgWindow.allow(attach.identity)) {
      this.send(ws, { t: "err", c: "rate_limited", id: parsed?.t === "put" ? parsed.id : undefined });
      return;
    }
    this.onSocketText(ws, attach, message);
  }

  async webSocketClose(ws: WebSocket): Promise<void> {
    this.forgetSocket(ws);
    try {
      ws.close();
    } catch {
      /* already closed */
    }
  }

  async webSocketError(ws: WebSocket): Promise<void> {
    this.forgetSocket(ws);
    try {
      ws.close();
    } catch {
      /* ignore */
    }
  }

  private acceptSocket(request: Request): Response {
    const identity = request.headers.get("x-kode-identity") ?? "";
    if (!/^[0-9a-f]{64}$/.test(identity)) {
      return json(401, { ok: false, c: "unsigned" });
    }
    const live = this.ctx.getWebSockets();
    if (live.length >= MAX_WS_GLOBAL) {
      return json(429, { ok: false, c: "ws_full" });
    }
    const mine = live.filter((socket) => this.readAttach(socket)?.identity === identity);
    if (mine.length >= MAX_WS_PER_IDENTITY) {
      return json(429, { ok: false, c: "ws_identity_cap" });
    }
    const pair = new WebSocketPair();
    const client = pair[0];
    const server = pair[1];
    this.ctx.acceptWebSocket(server);
    const sid = this.nextSocketId++;
    server.serializeAttachment({ identity, mailboxes: [], sid } satisfies SocketAttach);
    this.socketRates.set(sid, this.freshSocketRate(identity));
    this.ensureAwake();
    void this.sweepOrphans();
    return new Response(null, { status: 101, webSocket: client });
  }

  private async handleHttp(request: Request, url: URL): Promise<Response> {
    const path = url.pathname;
    if (request.method === "GET" && path === "/v1/debug/stats" && this.env.ALLOW_DEBUG_STATS === "1") {
      return jsonBody(200, {
        ...this.store.stats(),
        sockets: this.ctx.getWebSockets().length,
        diskWrites: this.store.diskWrites,
      });
    }
    if (request.method === "POST" && path === "/v1/alan/put") {
      const body = await readJson(request);
      const slot = typeof body?.s === "string" ? body.s.toLowerCase() : "";
      const blob = typeof body?.b === "string" ? decodeBlob(body.b) : null;
      if (!isHex(slot, INVITE_SLOT_HEX_LEN) || !blob) return json(400, { ok: false, c: "bad_invite" });
      if (!this.alanInvites.has(slot) && this.alanInvites.size >= MAX_ALAN_INVITES) {
        return json(429, { ok: false, c: "invite_full" });
      }
      const record = { blob, expiresAt: Date.now() + 7 * 24 * 60 * 60 * 1000 };
      this.alanInvites.set(slot, record);
      await this.ctx.storage.put(`alan:${slot}`, record);
      this.ensureAwake();
      return json(200, { ok: true });
    }
    if (request.method === "GET" && path === "/v1/alan/peek") {
      const slot = (url.searchParams.get("s") ?? "").toLowerCase();
      if (!isHex(slot, INVITE_SLOT_HEX_LEN)) return json(400, { ok: false, c: "bad_invite" });
      let hit = this.alanInvites.get(slot);
      if (!hit) {
        hit = await this.ctx.storage.get<{ blob: Uint8Array; expiresAt: number }>(`alan:${slot}`);
        if (hit) this.alanInvites.set(slot, hit);
      }
      const exists = !!hit && hit.expiresAt > Date.now();
      return json(200, { ok: true, exists });
    }
    if (request.method === "POST" && path === "/v1/alan/take") {
      const body = await readJson(request);
      const slot = typeof body?.s === "string" ? body.s.toLowerCase() : "";
      if (!isHex(slot, INVITE_SLOT_HEX_LEN)) return json(400, { ok: false, c: "bad_invite" });
      let hit = this.alanInvites.get(slot);
      if (!hit) {
        hit = await this.ctx.storage.get<{ blob: Uint8Array; expiresAt: number }>(`alan:${slot}`);
        if (hit) this.alanInvites.set(slot, hit);
      }
      if (!hit || hit.expiresAt <= Date.now()) {
        this.alanInvites.delete(slot);
        await this.ctx.storage.delete(`alan:${slot}`);
        return json(404, { ok: false, c: "invite_missing" });
      }
      return json(200, { ok: true, b: encodeBlob(hit.blob) });
    }
    if (request.method === "POST" && path === "/v1/alan/kodi") {
      return this.alanKodi(request);
    }
    if (request.method === "POST" && path === "/v1/circle/put") {
      return this.putCircle(request);
    }
    if (request.method === "POST" && path === "/v1/circle/moderate") {
      return this.moderateCircle(request);
    }
    if (request.method === "POST" && path === "/v1/circle/role") {
      return this.circleRoleLookup(request);
    }
    if (request.method === "POST" && path === "/v1/circle/sync") {
      return this.syncCircles(request);
    }
    if (request.method === "POST" && path === "/internal/circle-members") {
      const body = await readJson(request);
      const id = typeof body?.id === "string" ? body.id : "";
      const circle = this.circles.get(id);
      if (!circle) return json(404, { ok: false, c: "not_found" });
      return json(200, {
        ok: true,
        kind: circle.kind,
        owner: circle.owner,
        members: circle.members,
        roles: circle.roles ?? {},
      });
    }
    if (request.method === "POST" && path === "/internal/chat-fanout") {
      const body = await readJson(request);
      const identities = Array.isArray(body?.identities)
        ? body.identities.filter((item): item is string => typeof item === "string")
        : [];
      const event = body?.event && typeof body.event === "object" ? (body.event as Record<string, unknown>) : null;
      if (!event || event.t !== "chat") return json(400, { ok: false, c: "bad_fanout" });
      const wanted = new Set(identities);
      const message: ServerMessage = {
        t: "chat",
        conversation: typeof event.conversation === "string" ? event.conversation : "",
        op: typeof event.op === "string" ? event.op : "",
        id: typeof event.id === "string" ? event.id : null,
      };
      for (const socket of this.ctx.getWebSockets()) {
        const attached = this.readAttach(socket)?.identity;
        if (attached && wanted.has(attached)) this.send(socket, message);
      }
      return json(200, { ok: true });
    }
    if (request.method === "POST" && path === "/v1/circle/cascade") {
      const identity = (request.headers.get("x-kode-identity") ?? "").toLowerCase();
      await this.cascadeIdentity(identity);
      return json(200, { ok: true });
    }
    if (request.method === "POST" && path === "/v1/alan/drop") {
      const body = await readJson(request);
      const slot = typeof body?.s === "string" ? body.s.toLowerCase() : "";
      if (!isHex(slot, INVITE_SLOT_HEX_LEN)) return json(400, { ok: false, c: "bad_invite" });
      this.alanInvites.delete(slot);
      await this.ctx.storage.delete(`alan:${slot}`);
      return json(200, { ok: true });
    }
    if (request.method === "POST" && path === "/v1/send") {
      const body = await readJson(request);
      const items = normalizeSend(body);
      if (!items) return json(400, { ok: false, c: "bad_envelope" });
      const sender = (request.headers.get("x-kode-identity") ?? "").toLowerCase();
      for (const item of items) {
        if (this.alanSendBlocked(sender, item.mailbox)) return json(403, { ok: false, c: "alan_muted" });
        if (!item.ephemeral) await this.noteAlanActivity(sender, item.mailbox);
        if (item.ephemeral) {
          if (!this.hasLiveRecipient(item.mailbox)) continue;
          this.holdEphemeral(item.mailbox, item.id, item.blob);
          this.fanout(item.mailbox, item.id, item.blob);
          this.wakePollers(item.mailbox);
          continue;
        }
        const placed = this.store.putEnvelopeDetailed(item.mailbox, item.id, item.blob, item.soft);
        if (!placed) return json(429, { ok: false, c: "queue_full" });
        if (placed.droppedIncoming) continue;
        if (placed.evicted) await this.durable.remove(placed.evicted.mailbox, placed.evicted.id);
        await this.durable.save(placed.stored);
        this.fanout(item.mailbox, item.id, item.blob);
        this.wakePollers(item.mailbox);
      }
      this.ensureAwake();
      return json(200, { ok: true });
    }
    if (request.method === "POST" && path === "/v1/poll") {
      const body = await readJson(request);
      const mailbox = typeof body?.mailbox === "string" ? body.mailbox.toLowerCase() : "";
      const waitMs = clampWait(body?.waitMs);
      if (!isHex(mailbox, MAILBOX_HEX_LEN)) return json(400, { ok: false, c: "bad_mailbox" });
      const envelopes = await this.waitForMail(mailbox, waitMs);
      return json(200, { ok: true, envelopes });
    }
    if (request.method === "POST" && path === "/v1/ack") {
      const body = await readJson(request);
      const mailbox = typeof body?.mailbox === "string" ? body.mailbox.toLowerCase() : "";
      const ids = normalizeAckIDs(body);
      if (!isHex(mailbox, MAILBOX_HEX_LEN) || !ids) return json(400, { ok: false, c: "bad_ack" });
      for (const id of ids) {
        this.store.ack(mailbox, id);
        await this.durable.remove(mailbox, id);
      }
      return json(200, { ok: true });
    }
    if (request.method === "POST" && path === "/v1/handshake/create") {
      const body = await readJson(request);
      const slot = typeof body?.slot === "string" ? body.slot.toLowerCase() : "";
      const card = typeof body?.b === "string" ? decodeBlob(body.b) : null;
      if (!isHex(slot, MAILBOX_HEX_LEN) || !card) return json(400, { ok: false, c: "bad_handshake" });
      const stored = this.store.createHandshake(slot, card);
      if (stored) {
        const rec = this.store.handshakeRecord(slot);
        if (rec) await this.ctx.storage.put(`hs:${slot}`, rec);
      }
      this.ensureAwake();
      return stored ? json(200, { ok: true }) : json(409, { ok: false, c: "handshake_rejected" });
    }
    if (request.method === "POST" && path === "/v1/handshake/claim") {
      const body = await readJson(request);
      const slot = typeof body?.slot === "string" ? body.slot.toLowerCase() : "";
      const card = typeof body?.b === "string" ? decodeBlob(body.b) : null;
      if (!isHex(slot, MAILBOX_HEX_LEN) || !card) return json(400, { ok: false, c: "bad_handshake" });
      const host = this.store.claimHandshake(slot, card);
      if (!host) return json(404, { ok: false, c: "handshake_missing" });
      const rec = this.store.handshakeRecord(slot);
      if (rec) await this.ctx.storage.put(`hs:${slot}`, rec);
      this.wakeHandshake(slot);
      return json(200, { ok: true, b: encodeBlob(host) });
    }
    if (request.method === "POST" && path === "/v1/handshake/poll") {
      const body = await readJson(request);
      const slot = typeof body?.slot === "string" ? body.slot.toLowerCase() : "";
      if (!isHex(slot, MAILBOX_HEX_LEN)) return json(400, { ok: false, c: "bad_handshake" });
      const waitMs = Math.max(0, Math.min(25_000, typeof body?.waitMs === "number" ? body.waitMs : 0));
      let guest = this.store.pollHandshake(slot);
      if (!guest && waitMs > 0) {
        await this.waitHandshake(slot, waitMs);
        guest = this.store.pollHandshake(slot);
      }
      if (!guest) return json(200, { ok: true, pending: true });
      await this.ctx.storage.delete(`hs:${slot}`);
      return json(200, { ok: true, b: encodeBlob(guest) });
    }
    if (request.method === "POST" && path === "/v1/inbox/purge") {
      const body = await readJson(request);
      const mailbox = typeof body?.mailbox === "string" ? body.mailbox.toLowerCase() : "";
      if (!isHex(mailbox, MAILBOX_HEX_LEN)) return json(400, { ok: false, c: "bad_mailbox" });
      this.store.purgeInbox(mailbox);
      return json(200, { ok: true });
    }
    if (request.method === "POST" && path === "/v1/call-audio") {
      return this.handleCallAudioPost(request, url);
    }
    if (request.method === "GET" && path === "/v1/call-audio") {
      return this.handleCallAudioGet(request, url);
    }
    if (request.method === "POST" && path === "/v1/call-signal") {
      return this.handleCallSignalPost(request, url);
    }
    if (request.method === "GET" && path === "/v1/call-signal") {
      return this.handleCallSignalGet(request, url);
    }
    return new Response(null, { status: 404, headers: { "cache-control": "no-store" } });
  }

  private onSocketText(ws: WebSocket, attach: SocketAttach, raw: string): void {
    const msg = parseClientMessage(raw);
    if (!msg) {
      this.send(ws, { t: "err", c: "bad_msg" });
      return;
    }
    switch (msg.t) {
      case "ping":
        this.send(ws, { t: "pong" });
        return;
      case "sub":
        this.handleSub(ws, attach, msg.m);
        return;
      case "put":
        void this.handlePut(ws, msg.m, msg.id, msg.b, msg.e === true, msg.s === true);
        return;
      case "ack":
        this.store.ack(msg.m, msg.id);
        void this.durable.remove(msg.m, msg.id);
        return;
      case "call.sub":
        attach.room = msg.room;
        attach.peer = msg.peer;
        ws.serializeAttachment(attach);
        this.replayCallSignal(ws, attach);
        this.send(ws, { t: "ok" });
        return;
      case "call.audio":
        this.handleWsCallAudio(ws, attach, msg.room, msg.seq, msg.kind, msg.b);
        return;
      case "call.signal":
        this.handleWsCallSignal(ws, attach, msg.room, msg.seq, msg.b);
        return;
      case "presence":
        this.fanoutPresence(ws, attach, msg.state);
        this.send(ws, { t: "ok" });
        return;
    }
  }

  private handleSub(ws: WebSocket, attach: SocketAttach, mailboxes: string[]): void {
    const wanted = [...new Set(mailboxes)].sort();
    const subKey = wanted.join(",");
    if (attach.subKey === subKey) {
      return;
    }
    if (!this.wsSubWindow.allow(attach.identity)) {
      ws.close(1008, "sub_flood");
      return;
    }
    const previous = new Set(attach.mailboxes);
    const next = new Set(attach.mailboxes);
    for (const mailbox of wanted) {
      if (next.size >= MAX_SUBSCRIPTIONS_PER_SOCKET) break;
      if (previous.has(mailbox)) continue;
      next.add(mailbox);
      for (const env of this.store.list(mailbox)) {
        this.send(ws, { t: "env", m: env.mailbox, id: env.id, b: encodeBlob(env.blob) });
      }
      for (const item of this.takeEphemeral(mailbox)) {
        this.send(ws, { t: "env", m: item.m, id: item.id, b: item.b });
      }
    }
    attach.mailboxes = [...next];
    attach.subKey = [...next].sort().join(",");
    ws.serializeAttachment(attach);
    this.send(ws, { t: "ok" });
  }

  private allowSocketMessage(ws: WebSocket, attach: SocketAttach): boolean {
    const sid = this.socketId(ws, attach);
    const now = Date.now();
    const rate = this.socketRates.get(sid) ?? this.freshSocketRate(attach.identity, now);
    const elapsed = Math.max(0, now - rate.updated) / 1000;
    const burst = this.socketBurst(attach.identity, now);
    rate.tokens = Math.min(burst, rate.tokens + elapsed * WS_SOCKET_MSG_PER_SEC);
    rate.updated = now;
    if (rate.tokens >= 1) {
      rate.tokens -= 1;
      if (rate.floodSince != null && now - rate.lastDrop > 1_000) {
        rate.floodSince = null;
      }
      this.socketRates.set(sid, rate);
      return true;
    }
    rate.lastDrop = now;
    if (rate.floodSince == null) rate.floodSince = now;
    this.socketRates.set(sid, rate);
    if (now - rate.floodSince >= WS_SOCKET_FLOOD_CLOSE_MS) {
      this.identityFloodUntil.set(attach.identity, now + WS_SOCKET_FLOOD_COOLDOWN_MS);
      this.forgetSocket(ws);
      try {
        ws.close(1000, "busy");
      } catch {
        /* already closed */
      }
    }
    return false;
  }

  private freshSocketRate(identity: string, now = Date.now()): SocketRate {
    return {
      tokens: this.socketBurst(identity, now),
      updated: now,
      floodSince: null,
      lastDrop: 0,
    };
  }

  private socketBurst(identity: string, now = Date.now()): number {
    return (this.identityFloodUntil.get(identity) ?? 0) > now ? WS_SOCKET_COOLDOWN_BURST : WS_SOCKET_MSG_BURST;
  }

  private socketId(ws: WebSocket, attach: SocketAttach): number {
    if (typeof attach.sid === "number" && attach.sid > 0) return attach.sid;
    const sid = this.nextSocketId++;
    attach.sid = sid;
    ws.serializeAttachment(attach);
    this.socketRates.set(sid, this.freshSocketRate(attach.identity));
    return sid;
  }

  private forgetSocket(ws: WebSocket): void {
    const attach = this.readAttach(ws);
    if (attach?.sid) this.socketRates.delete(attach.sid);
  }

  private async handlePut(ws: WebSocket, mailbox: string, id: string, b64: string, ephemeral = false, soft = false): Promise<void> {
    const blob = decodeEnvelopeBlob(b64);
    if (!blob) {
      this.send(ws, { t: "err", c: "bad_bucket", id });
      return;
    }
    const sender = this.readAttach(ws)?.identity ?? "";
    if (this.alanSendBlocked(sender, mailbox)) {
      this.send(ws, { t: "err", c: "alan_muted", id });
      return;
    }
    if (!ephemeral) await this.noteAlanActivity(sender, mailbox);
    if (ephemeral) {
      if (this.hasLiveRecipient(mailbox)) {
        this.holdEphemeral(mailbox, id, blob);
        this.fanout(mailbox, id, blob, ws);
        this.wakePollers(mailbox);
      }
      this.send(ws, { t: "ok", id });
      return;
    }
    const placed = this.store.putEnvelopeDetailed(mailbox, id, blob, soft);
    if (!placed) {
      this.send(ws, { t: "err", c: "queue_full", id });
      return;
    }
    if (placed.droppedIncoming) {
      this.send(ws, { t: "ok", id });
      return;
    }
    if (placed.evicted) await this.durable.remove(placed.evicted.mailbox, placed.evicted.id);
    await this.durable.save(placed.stored);
    this.fanout(mailbox, id, blob, ws);
    this.wakePollers(mailbox);
    this.send(ws, { t: "ok", id });
    this.ensureAwake();
  }

  private handleWsCallAudio(
    ws: WebSocket,
    attach: SocketAttach,
    room: string,
    seq: number,
    kindRaw: string,
    b64: string,
  ): void {
    if (!attach.peer || attach.room !== room) {
      this.send(ws, { t: "err", c: "bad_call_audio" });
      return;
    }
    if (!this.callFrameWindow.allow(attach.identity)) {
      this.send(ws, { t: "err", c: "rate_limited" });
      return;
    }
    const kind =
      kindRaw === "hangup" || kindRaw === "decline" || kindRaw === "video" || kindRaw === "video_off"
        ? kindRaw
        : kindRaw === "audio"
          ? "audio"
          : null;
    const data = b64ToBytes(b64);
    if (!kind || !data || data.length > CALL_AUDIO_MAX_BYTES || ((kind === "audio" || kind === "video") && data.length === 0)) {
      this.send(ws, { t: "err", c: "bad_call_audio" });
      return;
    }
    const roomSeq = this.pushCallAudio(room, attach.peer, seq, kind, data);
    this.fanoutCall(ws, attach, {
      t: "call.audio",
      room,
      seq: roomSeq,
      kind,
      b: bytesToB64(data),
      from: attach.peer,
    });
    this.send(ws, { t: "ok" });
  }

  private handleWsCallSignal(ws: WebSocket, attach: SocketAttach, room: string, seq: number, b64: string): void {
    if (!attach.peer || attach.room !== room) {
      this.send(ws, { t: "err", c: "bad_call_signal" });
      return;
    }
    const data = b64ToBytes(b64);
    if (!data || data.length === 0 || data.length > CALL_SIGNAL_MAX_BYTES) {
      this.send(ws, { t: "err", c: "bad_call_signal" });
      return;
    }
    this.pushCallSignal(room, attach.peer, seq, data);
    this.fanoutCall(ws, attach, {
      t: "call.signal",
      room,
      seq,
      b: bytesToB64(data),
      from: attach.peer,
    });
    this.send(ws, { t: "ok" });
  }

  private onCallBinary(ws: WebSocket, attach: SocketAttach, data: Uint8Array): void {
    if (!attach.room || !attach.peer) {
      this.send(ws, { t: "err", c: "bad_frame" });
      return;
    }
    if (!this.callFrameWindow.allow(attach.identity)) {
      this.send(ws, { t: "err", c: "rate_limited" });
      return;
    }
    for (const peer of this.ctx.getWebSockets()) {
      if (peer === ws) continue;
      const other = this.readAttach(peer);
      if (other?.room === attach.room) {
        try {
          peer.send(data);
        } catch {
          /* ignore */
        }
      }
    }
  }

  private fanout(mailbox: string, id: string, blob: Uint8Array, except?: WebSocket): void {
    const payload: ServerMessage = { t: "env", m: mailbox, id, b: encodeBlob(blob) };
    for (const socket of this.ctx.getWebSockets()) {
      if (socket === except) continue;
      const attach = this.readAttach(socket);
      if (attach?.mailboxes.includes(mailbox)) this.send(socket, payload);
    }
  }

  private fanoutCall(except: WebSocket, attach: SocketAttach, payload: ServerMessage): void {
    if (!attach.room) return;
    for (const socket of this.ctx.getWebSockets()) {
      if (socket === except) continue;
      const other = this.readAttach(socket);
      if (other?.room === attach.room && other.peer !== attach.peer) this.send(socket, payload);
    }
  }

  private fanoutPresence(except: WebSocket, attach: SocketAttach, state: string): void {
    void except;
    void attach;
    void state;
    // Presence travels E2EE between contacts. The relay never broadcasts it.
  }

  private holdEphemeral(mailbox: string, id: string, blob: Uint8Array): void {
    const now = Date.now();
    const next = (this.ephemeral.get(mailbox) ?? []).filter((item) => item.expiresAt > now);
    next.push({ id, blob: blob.slice(), expiresAt: now + 5_000 });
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
    for (const socket of this.ctx.getWebSockets()) {
      const attach = this.readAttach(socket);
      if (attach?.mailboxes.includes(mailbox)) return true;
    }
    return false;
  }

  private wakeHandshake(slot: string): void {
    const waiters = this.handshakeWaiters.get(slot);
    if (!waiters) return;
    this.handshakeWaiters.delete(slot);
    for (const wake of waiters) wake();
  }

  private waitHandshake(slot: string, waitMs: number): Promise<void> {
    if (this.store.handshakeRecord(slot)?.guestCard || waitMs <= 0) return Promise.resolve();
    return new Promise((resolve) => {
      let settled = false;
      const finish = () => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        const set = this.handshakeWaiters.get(slot);
        set?.delete(finish);
        if (set && set.size === 0) this.handshakeWaiters.delete(slot);
        resolve();
      };
      const timer = setTimeout(finish, waitMs);
      const set = this.handshakeWaiters.get(slot) ?? new Set();
      set.add(finish);
      this.handshakeWaiters.set(slot, set);
    });
  }

  private wakePollers(mailbox: string): void {
    const waiters = this.pollWaiters.get(mailbox);
    if (!waiters) return;
    this.pollWaiters.delete(mailbox);
    for (const wake of waiters) wake();
  }

  private waitForMail(mailbox: string, waitMs: number): Promise<Array<{ m: string; id: string; b: string }>> {
    const drain = () =>
      this.store.list(mailbox, MAILBOX_DRAIN_PAGE).map((env) => ({
        m: env.mailbox,
        id: env.id,
        b: encodeBlob(env.blob),
      })).concat(this.takeEphemeral(mailbox));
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

  private callAudioRoom(room: string): CallAudioRoom {
    const existing = this.callAudioRooms.get(room);
    if (existing) return existing;
    const created: CallAudioRoom = { frames: [], waiters: new Set(), nextSeq: 0 };
    this.callAudioRooms.set(room, created);
    return created;
  }

  private pruneCallAudio(slot: CallAudioRoom, now = Date.now()): void {
    slot.frames = slot.frames.filter((frame) => now - frame.at <= CALL_AUDIO_TTL_MS);
    if (slot.frames.length > CALL_AUDIO_MAX_FRAMES) {
      slot.frames.splice(0, slot.frames.length - CALL_AUDIO_MAX_FRAMES);
    }
  }

  private takeCallAudio(slot: CallAudioRoom, peer: string, after: number): CallAudioFrame[] {
    this.pruneCallAudio(slot);
    return slot.frames.filter((frame) => frame.sender !== peer && frame.seq > after);
  }

  private pushCallAudio(
    room: string,
    sender: string,
    seq: number,
    kind: CallAudioFrame["kind"],
    data: Uint8Array,
  ): number {
    void seq;
    const slot = this.callAudioRoom(room);
    this.pruneCallAudio(slot);
    slot.nextSeq += 1;
    const roomSeq = slot.nextSeq;
    slot.frames.push({ sender, seq: roomSeq, kind, data, at: Date.now() });
    this.pruneCallAudio(slot);
    for (const waiter of [...slot.waiters]) {
      if (waiter.peer !== sender) waiter.wake();
    }
    this.ensureAwake();
    return roomSeq;
  }

  private async handleCallAudioPost(request: Request, url: URL): Promise<Response> {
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
    if (!ROOM_RE.test(room) || !PEER_RE.test(sender) || !Number.isInteger(seq) || seq < 0 || !kind) {
      return json(400, { ok: false, c: "bad_call_audio" });
    }
    const body = await readBinary(request, CALL_AUDIO_MAX_BYTES);
    if (!body || ((kind === "audio" || kind === "video") && body.length === 0)) {
      return json(400, { ok: false, c: "bad_call_audio" });
    }
    this.pushCallAudio(room, sender, seq, kind, body);
    for (const socket of this.ctx.getWebSockets()) {
      const attach = this.readAttach(socket);
      if (attach?.room === room && attach.peer !== sender) {
        this.send(socket, { t: "call.audio", room, seq, kind, b: bytesToB64(body), from: sender });
      }
    }
    return new Response(null, { status: 204, headers: { "cache-control": "no-store" } });
  }

  private async handleCallAudioGet(request: Request, url: URL): Promise<Response> {
    const room = url.searchParams.get("room") ?? "";
    const peer = url.searchParams.get("peer") ?? "";
    const after = Number(url.searchParams.get("after") ?? "-1");
    const waitMs = Math.min(CALL_AUDIO_WAIT_MS, Math.max(0, Number(url.searchParams.get("wait") ?? CALL_AUDIO_WAIT_MS)));
    if (!ROOM_RE.test(room) || !PEER_RE.test(peer) || !Number.isFinite(after)) {
      return json(400, { ok: false, c: "bad_call_audio" });
    }
    const slot = this.callAudioRoom(room);
    let frames = this.takeCallAudio(slot, peer, after);
    if (!frames.length && waitMs > 0) {
      await new Promise<void>((resolve) => {
        const waiter = {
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
        request.signal.addEventListener("abort", () => waiter.wake());
      });
      frames = this.takeCallAudio(slot, peer, after);
    }
    return jsonBody(200, {
      frames: frames.map((frame) => ({
        seq: frame.seq,
        kind: frame.kind,
        dataBase64: bytesToB64(frame.data),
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

  private takeCallSignal(slot: CallSignalRoom, peer: string, after: number): CallSignalFrame[] {
    this.pruneCallSignal(slot);
    return slot.frames.filter((frame) => frame.sender !== peer && frame.seq > after);
  }

  private replayCallSignal(ws: WebSocket, attach: SocketAttach): void {
    if (!attach.room || !attach.peer) return;
    const slot = this.callSignalRooms.get(attach.room);
    if (!slot) return;
    this.pruneCallSignal(slot);
    for (const frame of slot.frames) {
      if (frame.sender === attach.peer) continue;
      this.send(ws, {
        t: "call.signal",
        room: attach.room,
        seq: frame.seq,
        b: bytesToB64(frame.data),
        from: frame.sender,
      });
    }
  }

  private pushCallSignal(room: string, sender: string, seq: number, data: Uint8Array): void {
    const slot = this.callSignalRoom(room);
    this.pruneCallSignal(slot);
    slot.frames.push({ sender, seq, data, at: Date.now() });
    this.pruneCallSignal(slot);
    for (const waiter of [...slot.waiters]) {
      if (waiter.peer !== sender) waiter.wake();
    }
    this.ensureAwake();
  }

  private async handleCallSignalPost(request: Request, url: URL): Promise<Response> {
    const room = url.searchParams.get("room") ?? "";
    const sender = url.searchParams.get("sender") ?? "";
    const seqRaw = url.searchParams.get("seq");
    const seq = seqRaw == null || seqRaw === "" ? Number.NaN : Number(seqRaw);
    if (!ROOM_RE.test(room) || !PEER_RE.test(sender) || !Number.isInteger(seq) || seq < 0) {
      return json(400, { ok: false, c: "bad_call_signal" });
    }
    const body = await readBinary(request, CALL_SIGNAL_MAX_BYTES);
    if (!body || body.length === 0) return json(400, { ok: false, c: "bad_call_signal" });
    this.pushCallSignal(room, sender, seq, body);
    for (const socket of this.ctx.getWebSockets()) {
      const attach = this.readAttach(socket);
      if (attach?.room === room && attach.peer !== sender) {
        this.send(socket, { t: "call.signal", room, seq, b: bytesToB64(body), from: sender });
      }
    }
    return new Response(null, { status: 204, headers: { "cache-control": "no-store" } });
  }

  private async handleCallSignalGet(request: Request, url: URL): Promise<Response> {
    const room = url.searchParams.get("room") ?? "";
    const peer = url.searchParams.get("peer") ?? "";
    const after = Number(url.searchParams.get("after") ?? "-1");
    const waitMs = Math.min(CALL_SIGNAL_WAIT_MS, Math.max(0, Number(url.searchParams.get("wait") ?? CALL_SIGNAL_WAIT_MS)));
    if (!ROOM_RE.test(room) || !PEER_RE.test(peer) || !Number.isFinite(after)) {
      return json(400, { ok: false, c: "bad_call_signal" });
    }
    const slot = this.callSignalRoom(room);
    let frames = this.takeCallSignal(slot, peer, after);
    if (!frames.length && waitMs > 0) {
      await new Promise<void>((resolve) => {
        const waiter = {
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
        request.signal.addEventListener("abort", () => waiter.wake());
      });
      frames = this.takeCallSignal(slot, peer, after);
    }
    return jsonBody(200, {
      frames: frames.map((frame) => ({
        seq: frame.seq,
        dataBase64: bytesToB64(frame.data),
      })),
    });
  }

  private sweepAll(): void {
    this.store.sweep();
    const now = Date.now();
    for (const [slot, rec] of this.alanInvites) {
      if (rec.expiresAt <= now) {
        this.alanInvites.delete(slot);
        void this.ctx.storage.delete(`alan:${slot}`);
      }
    }
    for (const [mailbox, rows] of this.ephemeral) {
      const live = rows.filter((item) => item.expiresAt > now);
      if (live.length === 0) this.ephemeral.delete(mailbox);
      else if (live.length !== rows.length) this.ephemeral.set(mailbox, live);
    }
    for (const [room, slot] of this.callAudioRooms) {
      this.pruneCallAudio(slot, now);
      if (slot.frames.length === 0 && slot.waiters.size === 0) this.callAudioRooms.delete(room);
    }
    for (const [room, slot] of this.callSignalRooms) {
      this.pruneCallSignal(slot, now);
      if (slot.frames.length === 0 && slot.waiters.size === 0) this.callSignalRooms.delete(room);
    }
  }

  private nextExpiryAt(): number | null {
    let next = this.store.nextExpiryAt();
    const consider = (value: number) => {
      if (next == null || value < next) next = value;
    };
    for (const rec of this.alanInvites.values()) consider(rec.expiresAt);
    for (const rows of this.ephemeral.values()) {
      for (const item of rows) consider(item.expiresAt);
    }
    for (const slot of this.callAudioRooms.values()) {
      for (const frame of slot.frames) consider(frame.at + CALL_AUDIO_TTL_MS);
    }
    for (const slot of this.callSignalRooms.values()) {
      for (const frame of slot.frames) consider(frame.at + CALL_SIGNAL_TTL_MS);
    }
    return next;
  }

  private ensureAwake(): void {
    void this.scheduleSweep();
  }

  private async scheduleSweep(): Promise<void> {
    if (this.env.TEST_NO_KEEPALIVE === "1") return;
    const next = this.nextExpiryAt();
    if (next == null) {
      const existing = await this.ctx.storage.getAlarm();
      if (existing != null) await this.ctx.storage.deleteAlarm();
      return;
    }
    const existing = await this.ctx.storage.getAlarm();
    const when = Math.max(next, Date.now() + 250);
    if (existing == null || existing > when) {
      await this.ctx.storage.setAlarm(when);
    }
  }

  private async dropExpiredPairing(): Promise<void> {
    const liveInvites = new Set(this.store.listInvites().map((rec) => rec.slot));
    const storedInvites = await this.ctx.storage.list({ prefix: "inv:" });
    for (const key of storedInvites.keys()) {
      if (!liveInvites.has(key.slice(4))) await this.ctx.storage.delete(key);
    }
    const liveHands = new Set(this.store.listHandshakes().map((rec) => rec.slot));
    const storedHands = await this.ctx.storage.list({ prefix: "hs:" });
    for (const key of storedHands.keys()) {
      if (!liveHands.has(key.slice(3))) await this.ctx.storage.delete(key);
    }
  }

  private readAttach(ws: WebSocket): SocketAttach | null {
    try {
      const value = ws.deserializeAttachment() as SocketAttach | null;
      if (!value || typeof value.identity !== "string") return null;
      if (!Array.isArray(value.mailboxes)) value.mailboxes = [];
      return value;
    } catch {
      return null;
    }
  }

  private async putCircle(request: Request): Promise<Response> {
    const identity = (request.headers.get("x-kode-identity") ?? "").toLowerCase();
    const body = await readJson(request);
    const id = typeof body?.id === "string" ? body.id : "";
    const kind = body?.kind === "alan" ? "alan" : body?.kind === "group" ? "group" : "";
    const owner = typeof body?.owner === "string" ? body.owner.toLowerCase() : "";
    const members = Array.isArray(body?.members) ? body.members.filter((item): item is string => typeof item === "string").map((item) => item.toLowerCase()) : [];
    const slots = Array.isArray(body?.slots) ? body.slots.filter((item): item is string => typeof item === "string").map((item) => item.toLowerCase()) : [];
    if (!id || !kind || !/^[0-9a-f]{64}$/.test(owner) || !members.includes(identity)) {
      return json(400, { ok: false, c: "bad_circle" });
    }
    const existing = this.circles.get(id);
    if (existing && existing.owner !== identity && !existing.members.includes(identity)) {
      return json(403, { ok: false, c: "forbidden" });
    }
    const banned = new Set(existing?.kodiBans ?? []);
    const nextMembers = [...new Set(members)].filter((member) => !banned.has(member));
    if (existing && nextMembers.length !== new Set(members).size) {
      return json(403, { ok: false, c: "banned" });
    }
    const roles = existing ? { ...(existing.roles ?? {}) } : {};
    const incomingRoles = body?.roles && typeof body.roles === "object" && !Array.isArray(body.roles)
      ? body.roles as Record<string, unknown>
      : null;
    if (existing && incomingRoles) {
      const actor = circleRole(existing, identity);
      if (actor !== "admin") {
        const removed = existing.members.filter((member) => !nextMembers.includes(member));
        const added = nextMembers.filter((member) => !existing.members.includes(member));
        if (added.length > 0 || removed.some((member) => circleRole(existing, member) !== "member" || actor !== "moderator")) {
          return json(403, { ok: false, c: "forbidden" });
        }
      }
      for (const [member, role] of Object.entries(incomingRoles)) {
        const key = member.toLowerCase();
        if (!nextMembers.includes(key)) continue;
        const nextRole: CircleRole = role === "admin" || role === "moderator" ? role : "member";
        const previous = circleRole(existing, key);
        if (nextRole !== previous && actor !== "admin") return json(403, { ok: false, c: "forbidden" });
        roles[key] = nextRole;
      }
    } else if (!existing) {
      roles[owner] = "admin";
      if (incomingRoles) {
        for (const [member, role] of Object.entries(incomingRoles)) {
          const key = member.toLowerCase();
          if (key === owner) continue;
          roles[key] = role === "moderator" ? "moderator" : "member";
        }
      }
    } else if (existing) {
      const actor = circleRole(existing, identity);
      const removed = existing.members.filter((member) => !nextMembers.includes(member));
      if (removed.length > 0 && actor !== "admin" && !(actor === "moderator" && removed.every((member) => circleRole(existing, member) === "member"))) {
        return json(403, { ok: false, c: "forbidden" });
      }
    }
    for (const member of Object.keys(roles)) {
      if (!nextMembers.includes(member)) delete roles[member];
    }
    const record: CircleRecord = {
      id,
      kind,
      owner: existing?.owner ?? owner,
      members: nextMembers,
      slots,
      roles,
      kodi: existing?.kodi === true,
      kodiWelcome: existing?.kodiWelcome,
      kodiJoinSeq: { ...(existing?.kodiJoinSeq ?? {}) },
      kodiBans: existing?.kodiBans,
      kodiMutes: existing?.kodiMutes,
      kodiBoxes: existing?.kodiBoxes,
      kodiGiveaway: existing?.kodiGiveaway,
      kodiEvents: existing?.kodiEvents,
      kodiActivity: existing?.kodiActivity,
      kodiRulesOn: existing?.kodiRulesOn,
      kodiRules: existing?.kodiRules,
      kodiRulesExempt: existing?.kodiRulesExempt,
      kodiRulesAccepted: existing?.kodiRulesAccepted,
      kodiAuto: existing?.kodiAuto,
      kodiFilterOn: existing?.kodiFilterOn,
      kodiFilter: existing?.kodiFilter,
      kodiClaims: existing?.kodiClaims,
    };
    if (existing?.kodiRulesOn && existing.kodiRulesExempt) {
      record.kodiRulesExempt = [...new Set([...(existing.kodiRulesExempt ?? []), ...nextMembers.filter((member) => existing.members.includes(member))])];
    }
    this.circles.set(id, record);
    await this.ctx.storage.put(`cir:${id}`, record);
    if (existing && kind === "alan" && record.kodi) {
      const added = nextMembers.filter((member) => !existing.members.includes(member));
      if (added.length > 0) await this.recordKodiWelcomes(record, added);
    }
    return json(200, { ok: true });
  }

  private async alanKodi(request: Request): Promise<Response> {
    const identity = (request.headers.get("x-kode-identity") ?? "").toLowerCase();
    const body = await readJson(request);
    const id = typeof body?.id === "string" ? body.id : "";
    const action = typeof body?.action === "string" ? body.action : "";
    const circle = this.circles.get(id);
    if (!circle || circle.kind !== "alan" || !circle.members.includes(identity)) {
      return json(403, { ok: false, c: "forbidden" });
    }
    const role = circleRole(circle, identity);
    if (action === "status") {
      if (role !== "admin" && role !== "moderator") return json(403, { ok: false, c: "forbidden" });
      return json(200, { ok: true, on: circle.kodi === true, welcome: circle.kodiWelcome || KODI_WELCOME_DEFAULT, role });
    }
    if (action === "set") {
      if (role !== "admin") return json(403, { ok: false, c: "forbidden" });
      if (body?.on !== true && circle.kodi === true && !KODI_REMOVAL_ENABLED) {
        return json(409, { ok: false, c: "kodi_locked", on: true });
      }
      circle.kodi = body?.on === true;
      this.circles.set(id, circle);
      await this.ctx.storage.put(`cir:${id}`, circle);
      this.pushCircle(circle.members, { t: "circle", event: "kodi", id: circle.id, kind: circle.kind });
      return json(200, { ok: true, on: circle.kodi === true, welcome: circle.kodiWelcome || KODI_WELCOME_DEFAULT });
    }
    if (action === "mailboxes") {
      const boxes = Array.isArray(body?.mailboxes) ? body.mailboxes.filter((item): item is string => typeof item === "string").map((item) => item.toLowerCase()) : [];
      const kept = boxes.filter((box) => /^[0-9a-f]{64}$/.test(box)).slice(0, 24);
      circle.kodiBoxes = [...new Set([...(circle.kodiBoxes ?? []), ...kept])].slice(-24);
      for (const box of kept) {
        this.alanMailboxes.set(box, circle.id);
        await this.ctx.storage.put(`kbox:${box}`, circle.id);
      }
      this.circles.set(id, circle);
      await this.ctx.storage.put(`cir:${id}`, circle);
      return json(200, { ok: true });
    }
    if (action === "mute" || action === "ban" || action === "unban") {
      return this.moderateAlanKodi(circle, identity, role, action, body);
    }
    if (action.startsWith("play-") || action === "rules-accept" || action === "claim") {
      return this.alanPlay(circle, identity, role, action, body);
    }
    if (action === "welcome") {
      if (role !== "admin" || circle.kodi !== true) return json(403, { ok: false, c: "forbidden" });
      const welcome = cleanKodiWelcome(body?.welcome);
      if (!welcome) return json(400, { ok: false, c: "bad_welcome" });
      circle.kodiWelcome = welcome;
      this.circles.set(id, circle);
      await this.ctx.storage.put(`cir:${id}`, circle);
      return json(200, { ok: true, welcome });
    }
    return json(400, { ok: false, c: "bad_action" });
  }

  private async recordKodiWelcomes(circle: CircleRecord, added: string[]): Promise<void> {
    const seq = { ...(circle.kodiJoinSeq ?? {}) };
    const key = `kodi:${circle.id}`;
    const now = Date.now();
    const previous = ((await this.ctx.storage.get<KodiNotice[]>(key)) ?? []).filter((notice) => now - notice.at < KODI_NOTICE_TTL_MS);
    const welcome = circle.kodiWelcome || KODI_WELCOME_DEFAULT;
    for (const member of added) {
      const next = (seq[member] ?? 0) + 1;
      seq[member] = next;
      const id = `${circle.id}:${member}:${next}`;
      if (!previous.some((notice) => notice.id === id)) {
        previous.push({ id, alan: circle.id, member, at: now, welcome });
      }
    }
    circle.kodiJoinSeq = seq;
    this.circles.set(circle.id, circle);
    await this.ctx.storage.put(`cir:${circle.id}`, circle);
    await this.ctx.storage.put(key, previous.slice(-KODI_NOTICE_CAP));
    this.pushCircle(circle.members, { t: "circle", event: "kodi_notice", id: circle.id, kind: circle.kind });
  }

  private async kodiNoticesFor(identity: string, circles: CircleRecord[]): Promise<KodiNotice[]> {
    const now = Date.now();
    const out: KodiNotice[] = [];
    for (const circle of circles) {
      if (circle.kind !== "alan" || !circle.members.includes(identity)) continue;
      const rows = (await this.ctx.storage.get<KodiNotice[]>(`kodi:${circle.id}`)) ?? [];
      for (const notice of rows) {
        if (now - notice.at < KODI_NOTICE_TTL_MS) out.push(notice);
      }
    }
    return out;
  }

  private async moderateCircle(request: Request): Promise<Response> {
    const identity = (request.headers.get("x-kode-identity") ?? "").toLowerCase();
    const body = await readJson(request);
    const id = typeof body?.id === "string" ? body.id : "";
    const action = typeof body?.action === "string" ? body.action : "";
    const target = typeof body?.target === "string" ? body.target.toLowerCase() : "";
    const circle = this.circles.get(id);
    if (!circle || !circle.members.includes(identity) || !/^[0-9a-f]{64}$/.test(target)) {
      return json(400, { ok: false, c: "bad_circle" });
    }
    const actor = circleRole(circle, identity);
    if (action === "leave") {
      if (target !== identity) return json(403, { ok: false, c: "forbidden" });
      if (circle.owner === identity) return json(409, { ok: false, c: "owner_must_transfer_or_delete" });
      circle.members = circle.members.filter((member) => member !== identity);
      if (circle.roles) delete circle.roles[identity];
      this.circles.set(id, circle);
      await this.ctx.storage.put(`cir:${id}`, circle);
      this.pushCircle(circle.members, { t: "circle", event: "member_removed", id: circle.id, kind: circle.kind, member: identity });
      return json(200, { ok: true });
    }
    if (action === "delete") {
      if (circle.owner !== identity) return json(403, { ok: false, c: "forbidden" });
      await this.deleteCircle(circle, circle.kind === "alan" ? "alan_deleted" : "group_deleted");
      return json(200, { ok: true });
    }
    if (action === "role") {
      if (actor !== "admin" || target === circle.owner || !circle.members.includes(target)) return json(403, { ok: false, c: "forbidden" });
      const role = body?.role === "admin" || body?.role === "moderator" ? body.role : "member";
      circle.roles = { ...(circle.roles ?? {}), [target]: role };
      this.circles.set(id, circle);
      await this.ctx.storage.put(`cir:${id}`, circle);
      return json(200, { ok: true, role });
    }
    if (action === "kick") {
      if (!canModerateCircle(circle, identity) || target === identity || target === circle.owner || !circle.members.includes(target)) {
        return json(403, { ok: false, c: "forbidden" });
      }
      const targetRole = circleRole(circle, target);
      if (actor === "moderator" && targetRole !== "member") return json(403, { ok: false, c: "forbidden" });
      if (actor === "admin" && targetRole === "admin" && target !== identity) return json(403, { ok: false, c: "forbidden" });
      circle.members = circle.members.filter((member) => member !== target);
      if (circle.roles) delete circle.roles[target];
      this.circles.set(id, circle);
      await this.ctx.storage.put(`cir:${id}`, circle);
      this.pushCircle(circle.members, { t: "circle", event: "member_removed", id: circle.id, kind: circle.kind, member: target });
      return json(200, { ok: true });
    }
    return json(400, { ok: false, c: "bad_action" });
  }

  private async circleRoleLookup(request: Request): Promise<Response> {
    const identity = (request.headers.get("x-kode-identity") ?? "").toLowerCase();
    const body = await readJson(request);
    const id = typeof body?.id === "string" ? body.id : "";
    const circle = this.circles.get(id);
    if (!circle || !circle.members.includes(identity)) return json(403, { ok: false, c: "forbidden" });
    return json(200, { ok: true, role: circleRole(circle, identity), owner: circle.owner });
  }

  private async syncCircles(request: Request): Promise<Response> {
    const identity = (request.headers.get("x-kode-identity") ?? "").toLowerCase();
    await this.sweepOrphans();
    const mine = [...this.circles.values()].filter((circle) => circle.members.includes(identity));
    const goneRaw = await this.ctx.storage.get<Array<{ id: string; kind: string }>>(`gone:${identity}`);
    await this.ctx.storage.delete(`gone:${identity}`);
    const circleMembers: Record<string, string[]> = {};
    const kodi: Record<string, { on: boolean; welcome: string }> = {};
    for (const circle of mine) {
      circleMembers[circle.id] = circle.members;
      if (circle.kind === "alan") {
        kodi[circle.id] = { on: circle.kodi === true, welcome: circle.kodiWelcome || KODI_WELCOME_DEFAULT };
      }
    }
    const kodiNotices = await this.kodiNoticesFor(identity, mine);
    const kodiBans: Record<string, string[]> = {};
    const kodiMutes: Record<string, Record<string, number>> = {};
    const now = Date.now();
    for (const circle of mine) {
      if (circle.kind !== "alan") continue;
      kodiBans[circle.id] = circle.kodiBans ?? [];
      const live: Record<string, number> = {};
      for (const [member, until] of Object.entries(circle.kodiMutes ?? {})) {
        if (until > now) live[member] = until;
      }
      kodiMutes[circle.id] = live;
    }
    const kodiPlay: Record<string, unknown> = {};
    for (const circle of mine) {
      if (circle.kind !== "alan") continue;
      kodiPlay[circle.id] = {
        giveaway: circle.kodiGiveaway ?? null,
        events: circle.kodiEvents ?? [],
        activity: circle.kodiActivity ?? {},
        rulesOn: circle.kodiRulesOn === true,
        rules: circle.kodiRules ?? "",
        rulesAccepted: (circle.kodiRulesExempt ?? []).includes(identity) || (circle.kodiRulesAccepted ?? []).includes(identity),
        auto: circle.kodiAuto ?? "",
        filterOn: circle.kodiFilterOn === true,
        filter: circle.kodiFilter ?? "",
      };
    }
    return json(200, { ok: true, circles: mine.map((circle) => ({ id: circle.id, kind: circle.kind, owner: circle.owner })), circleMembers, gone: goneRaw ?? [], kodi, kodiNotices, kodiBans, kodiMutes, kodiPlay });
  }

  private async noteAlanActivity(identity: string, mailbox: string): Promise<void> {
    const alan = this.alanMailboxes.get(mailbox);
    if (!alan || !identity) return;
    const circle = this.circles.get(alan);
    if (!circle || circle.kind !== "alan" || !circle.members.includes(identity)) return;
    const next = Math.min(100000, (circle.kodiActivity?.[identity] ?? 0) + 1);
    circle.kodiActivity = { ...(circle.kodiActivity ?? {}), [identity]: next };
    this.circles.set(circle.id, circle);
    await this.ctx.storage.put(`cir:${circle.id}`, circle);
  }

  private async alanPlay(circle: CircleRecord, identity: string, role: CircleRole, action: string, body: Record<string, unknown> | null): Promise<Response> {
    const staff = role === "admin" || role === "moderator";
    const cipher = typeof body?.cipher === "string" ? body.cipher.slice(0, 8000) : "";
    if (action === "rules-accept") {
      if (circle.kodiRulesOn !== true) return json(200, { ok: true });
      circle.kodiRulesAccepted = [...new Set([...(circle.kodiRulesAccepted ?? []), identity])];
      await this.saveCircle(circle);
      return json(200, { ok: true });
    }
    if (action === "claim") {
      const key = typeof body?.key === "string" ? body.key.slice(0, 80) : "";
      if (!key) return json(400, { ok: false, c: "bad_claim" });
      const claims = circle.kodiClaims ?? [];
      if (claims.includes(key)) return json(200, { ok: true, claimed: false });
      circle.kodiClaims = [...claims, key].slice(-120);
      await this.saveCircle(circle);
      return json(200, { ok: true, claimed: true });
    }
    if (action === "play-join") {
      const giveaway = circle.kodiGiveaway;
      if (!giveaway?.open) return json(409, { ok: false, c: "no_giveaway" });
      if (!giveaway.entrants.includes(identity)) giveaway.entrants.push(identity);
      circle.kodiGiveaway = giveaway;
      await this.saveCircle(circle);
      return json(200, { ok: true });
    }
    if (!staff || circle.kodi !== true) return json(403, { ok: false, c: "forbidden" });
    if (action === "play-giveaway") {
      if (!cipher) return json(400, { ok: false, c: "bad_cipher" });
      circle.kodiGiveaway = { id: crypto.randomUUID(), open: true, entrants: [], prize: cipher };
      await this.saveCircle(circle);
      return json(200, { ok: true, giveaway: circle.kodiGiveaway });
    }
    if (action === "play-draw") {
      const giveaway = circle.kodiGiveaway;
      if (!giveaway?.open || giveaway.entrants.length === 0) return json(409, { ok: false, c: "no_giveaway" });
      const winner = giveaway.entrants[Math.floor(Math.random() * giveaway.entrants.length)]!;
      circle.kodiGiveaway = { ...giveaway, open: false, winner };
      await this.saveCircle(circle);
      return json(200, { ok: true, winner });
    }
    if (action === "play-event") {
      const fireAt = typeof body?.fireAt === "number" ? body.fireAt : 0;
      if (!cipher || fireAt < Date.now()) return json(400, { ok: false, c: "bad_event" });
      const event = { id: crypto.randomUUID(), fireAt, title: cipher };
      circle.kodiEvents = [...(circle.kodiEvents ?? []), event].slice(-12);
      await this.saveCircle(circle);
      return json(200, { ok: true, event });
    }
    if (action === "play-rules") {
      if (role !== "admin") return json(403, { ok: false, c: "forbidden" });
      if (body?.on === false) {
        circle.kodiRulesOn = false;
      } else {
        if (!cipher) return json(400, { ok: false, c: "bad_cipher" });
        circle.kodiRulesOn = true;
        circle.kodiRules = cipher;
        circle.kodiRulesExempt = [...circle.members];
        circle.kodiRulesAccepted = [...circle.members];
      }
      await this.saveCircle(circle);
      return json(200, { ok: true });
    }
    if (action === "play-auto") {
      if (role !== "admin" || !cipher) return json(403, { ok: false, c: "forbidden" });
      circle.kodiAuto = cipher;
      await this.saveCircle(circle);
      return json(200, { ok: true });
    }
    if (action === "play-filter") {
      if (role !== "admin") return json(403, { ok: false, c: "forbidden" });
      circle.kodiFilterOn = body?.on === true;
      if (cipher) circle.kodiFilter = cipher;
      await this.saveCircle(circle);
      return json(200, { ok: true });
    }
    return json(400, { ok: false, c: "bad_action" });
  }

  private async saveCircle(circle: CircleRecord): Promise<void> {
    this.circles.set(circle.id, circle);
    await this.ctx.storage.put(`cir:${circle.id}`, circle);
  }

  private alanSendBlocked(identity: string, mailbox: string): boolean {
    const alan = this.alanMailboxes.get(mailbox);
    if (!alan || !identity) return false;
    const circle = this.circles.get(alan);
    if (!circle) return false;
    if ((circle.kodiBans ?? []).includes(identity)) return true;
    const until = circle.kodiMutes?.[identity] ?? 0;
    if (until > Date.now()) return true;
    if (circle.kodiRulesOn === true) {
      const exempt = (circle.kodiRulesExempt ?? []).includes(identity) || (circle.kodiRulesAccepted ?? []).includes(identity);
      if (!exempt) return true;
    }
    return false;
  }

  private async moderateAlanKodi(circle: CircleRecord, identity: string, role: CircleRole, action: string, body: Record<string, unknown> | null): Promise<Response> {
    if (role !== "admin" && role !== "moderator") return json(403, { ok: false, c: "forbidden" });
    if (circle.kodi !== true) return json(403, { ok: false, c: "kodi_off" });
    const target = typeof body?.target === "string" ? body.target.toLowerCase() : "";
    if (!/^[0-9a-f]{64}$/.test(target) || target === identity || target === circle.owner) return json(403, { ok: false, c: "forbidden" });
    if (action === "unban") {
      circle.kodiBans = (circle.kodiBans ?? []).filter((member) => member !== target);
      this.circles.set(circle.id, circle);
      await this.ctx.storage.put(`cir:${circle.id}`, circle);
      return json(200, { ok: true });
    }
    if (!circle.members.includes(target)) return json(403, { ok: false, c: "forbidden" });
    const targetRole = circleRole(circle, target);
    if (targetRole === "admin") return json(403, { ok: false, c: "forbidden" });
    if (role === "moderator" && targetRole !== "member") return json(403, { ok: false, c: "forbidden" });
    if (action === "mute") {
      const seconds = typeof body?.seconds === "number" ? body.seconds : 600;
      const clamped = Math.max(60, Math.min(seconds, 24 * 3600));
      circle.kodiMutes = { ...(circle.kodiMutes ?? {}), [target]: Date.now() + clamped * 1000 };
    } else {
      circle.kodiBans = [...new Set([...(circle.kodiBans ?? []), target])].slice(-80);
      circle.members = circle.members.filter((member) => member !== target);
      if (circle.roles) delete circle.roles[target];
      if (circle.kodiMutes) delete circle.kodiMutes[target];
      this.pushCircle(circle.members, { t: "circle", event: "member_removed", id: circle.id, kind: circle.kind, member: target });
    }
    this.circles.set(circle.id, circle);
    await this.ctx.storage.put(`cir:${circle.id}`, circle);
    return json(200, { ok: true });
  }

  private async cascadeIdentity(identity: string): Promise<void> {
    if (!/^[0-9a-f]{64}$/.test(identity)) return;
    for (const circle of [...this.circles.values()]) {
      if (circle.owner === identity) {
        await this.deleteCircle(circle, circle.kind === "alan" ? "alan_deleted" : "group_deleted");
      } else if (circle.members.includes(identity)) {
        circle.members = circle.members.filter((member) => member !== identity);
        this.circles.set(circle.id, circle);
        await this.ctx.storage.put(`cir:${circle.id}`, circle);
        this.pushCircle(circle.members, { t: "circle", event: "member_removed", id: circle.id, kind: circle.kind, member: identity });
      }
    }
  }

  private async sweepOrphans(force = false): Promise<void> {
    if (this.circles.size === 0) return;
    const now = Date.now();
    if (!force && now - this.lastOrphanSweepAt < 15 * 60 * 1000) return;
    this.lastOrphanSweepAt = now;
    try {
      await this.ctx.storage.put("meta:lastOrphanSweep", now);
      const checked = new Map<string, boolean>();
      for (const circle of [...this.circles.values()]) {
        let exists = checked.get(circle.owner);
        if (exists === undefined) {
          exists = await this.accountExists(circle.owner);
          checked.set(circle.owner, exists);
        }
        if (exists) continue;
        await this.deleteCircle(circle, circle.kind === "alan" ? "alan_deleted" : "group_deleted");
      }
    } catch {
      /* account directory may be resetting */
    }
  }

  private async deleteCircle(circle: CircleRecord, event: string): Promise<void> {
    this.circles.delete(circle.id);
    await this.ctx.storage.delete(`cir:${circle.id}`);
    await this.ctx.storage.delete(`kodi:${circle.id}`);
    for (const box of circle.kodiBoxes ?? []) {
      this.alanMailboxes.delete(box);
      await this.ctx.storage.delete(`kbox:${box}`);
    }
    for (const slot of circle.slots) {
      this.alanInvites.delete(slot);
      await this.ctx.storage.delete(`alan:${slot}`);
    }
    for (const member of circle.members) {
      const prev = (await this.ctx.storage.get<Array<{ id: string; kind: string }>>(`gone:${member}`)) ?? [];
      prev.push({ id: circle.id, kind: circle.kind });
      await this.ctx.storage.put(`gone:${member}`, prev);
    }
    this.pushCircle(circle.members, { t: "circle", event, id: circle.id, kind: circle.kind });
  }

  private pushCircleMessage(members: string[], payload: ServerMessage): void {
    const wanted = new Set(members);
    for (const socket of this.ctx.getWebSockets()) {
      const identity = this.readAttach(socket)?.identity;
      if (identity && wanted.has(identity)) this.send(socket, payload);
    }
  }

  private pushCircle(members: string[], payload: Record<string, string>): void {
    const wanted = new Set(members);
    for (const socket of this.ctx.getWebSockets()) {
      const identity = this.readAttach(socket)?.identity;
      if (identity && wanted.has(identity)) this.send(socket, payload as unknown as ServerMessage);
    }
  }

  private async accountExists(identity: string): Promise<boolean> {
    const stub = this.env.ACCOUNTS.get(this.env.ACCOUNTS.idFromName("accounts"));
    try {
      const response = await stub.fetch("https://accounts/exists", {
        method: "POST",
        headers: { "x-kode-identity": identity },
      });
      if (!response.ok) return true;
      const body = (await response.json()) as { exists?: boolean };
      return body.exists !== false;
    } catch {
      return true;
    }
  }

  private send(socket: WebSocket, msg: ServerMessage): void {
    try {
      socket.send(JSON.stringify(msg));
    } catch {
      /* ignore */
    }
  }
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
    if (!isHex(id, ENVELOPE_ID_HEX_LEN)) return null;
    ids.push(id);
  }
  return ids.length > 0 ? ids : null;
}

function normalizeSend(
  body: Record<string, unknown> | null,
): Array<{ mailbox: string; id: string; blob: Uint8Array; ephemeral: boolean; soft: boolean }> | null {
  if (!body) return null;
  const rawItems = Array.isArray(body.envelopes) ? body.envelopes : [body];
  const items: Array<{ mailbox: string; id: string; blob: Uint8Array; ephemeral: boolean; soft: boolean }> = [];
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
    const blob = typeof item.b === "string" ? decodeEnvelopeBlob(item.b) : null;
    if (!isHex(mailbox, MAILBOX_HEX_LEN) || !isHex(id, ENVELOPE_ID_HEX_LEN) || !blob) return null;
    items.push({ mailbox, id, blob, ephemeral: item.e === true, soft: item.s === true });
  }
  return items.length > 0 ? items : null;
}

async function readJson(request: Request): Promise<Record<string, unknown> | null> {
  const buf = await readBinary(request, MAX_JSON_BYTES);
  if (!buf) return null;
  try {
    const parsed = JSON.parse(new TextDecoder().decode(buf)) as unknown;
    return parsed && typeof parsed === "object" ? (parsed as Record<string, unknown>) : null;
  } catch {
    return null;
  }
}

async function readBinary(request: Request, maxBytes: number): Promise<Uint8Array | null> {
  const buf = await request.arrayBuffer();
  if (buf.byteLength > maxBytes) return null;
  return new Uint8Array(buf);
}

function asBytes(value: unknown): Uint8Array | null {
  if (value instanceof Uint8Array) return value.slice();
  if (value instanceof ArrayBuffer) return new Uint8Array(value.slice(0));
  return null;
}
