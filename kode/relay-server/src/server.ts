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
import { RamStore } from "./store.js";

export interface RelayOptions {
  host?: string;
  port?: number;
  clock?: Clock;
  log?: ZeroLog;
  sweepIntervalMs?: number;
}

interface SocketState {
  mailboxes: Set<string>;
}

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
  private httpServer: http.Server | null = null;
  private wss: WebSocketServer | null = null;
  private sweepTimer: NodeJS.Timeout | null = null;
  private readonly sockets = new Map<WebSocket, SocketState>();
  private readonly subscribers = new Map<string, Set<WebSocket>>();

  constructor(opts: RelayOptions = {}) {
    this.host = opts.host ?? "127.0.0.1";
    this.port = opts.port ?? 8787;
    this.clock = opts.clock ?? systemClock;
    this.log = opts.log ?? new ZeroLog("info");
    this.store = new RamStore(this.clock);
    this.sweepIntervalMs = opts.sweepIntervalMs ?? SWEEP_INTERVAL_MS;
  }

  async listen(): Promise<{ port: number }> {
    this.httpServer = http.createServer((req, res) => {
      // Health only. Do not read or log headers, URL query, or socket addresses.
      if (req.method === "GET" && req.url === "/health") {
        res.writeHead(200, {
          "content-type": "application/json",
          "cache-control": "no-store",
        });
        res.end(JSON.stringify({ ok: true }));
        return;
      }
      res.writeHead(404, { "cache-control": "no-store" });
      res.end();
    });

    this.wss = new WebSocketServer({ server: this.httpServer });
    this.wss.on("connection", (socket) => this.onConnection(socket));

    await new Promise<void>((resolve, reject) => {
      this.httpServer!.once("error", reject);
      this.httpServer!.listen(this.port, this.host, () => resolve());
    });

    this.sweepTimer = setInterval(() => {
      const swept = this.store.sweep();
      if (swept.envelopes || swept.invites) {
        this.log.info("sweep", swept);
      }
    }, this.sweepIntervalMs);
    this.sweepTimer.unref();

    const address = this.httpServer.address();
    const port =
      address && typeof address === "object" ? address.port : this.port;
    this.log.info("listen", { port });
    return { port };
  }

  async close(): Promise<void> {
    if (this.sweepTimer) clearInterval(this.sweepTimer);
    this.sweepTimer = null;
    for (const socket of this.sockets.keys()) {
      try {
        socket.close();
      } catch {
        /* ignore */
      }
    }
    this.sockets.clear();
    this.subscribers.clear();
    await new Promise<void>((resolve) => {
      this.wss?.close(() => resolve());
      if (!this.wss) resolve();
    });
    await new Promise<void>((resolve) => {
      this.httpServer?.close(() => resolve());
      if (!this.httpServer) resolve();
    });
    this.wss = null;
    this.httpServer = null;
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
        this.handlePut(socket, msg.m, msg.id, msg.b);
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
  ): void {
    const blob = decodeBlob(b64);
    if (!blob) {
      this.send(socket, { t: "err", c: "bad_bucket" });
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
    const live = this.subscribers.get(mailbox);
    if (live) {
      for (const peer of live) {
        if (peer !== socket && peer.readyState === peer.OPEN) {
          this.send(peer, payload);
        }
      }
    }
    this.send(socket, { t: "ok" });
    this.log.info("put", { bytes: blob.length });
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
