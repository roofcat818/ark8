import { createHash, randomBytes } from "node:crypto";
import WebSocket from "ws";
import { BUCKET_SIZES } from "../src/constants.js";
import { ManualClock } from "../src/clock.js";
import { ZeroLog } from "../src/log.js";
import { RelayServer } from "../src/server.js";

export function hex(bytes: Buffer): string {
  return bytes.toString("hex");
}

export function mailbox(): string {
  return hex(randomBytes(32));
}

export function envelopeId(): string {
  return hex(randomBytes(16));
}

export function inviteSlot(): string {
  return hex(randomBytes(32));
}

export function paddedBlob(size: (typeof BUCKET_SIZES)[number] = 4096): Buffer {
  return randomBytes(size);
}

export function b64(buf: Buffer): string {
  return buf.toString("base64");
}

/** Pairwise rotating mailbox token — computed only on clients, never on the relay. */
export function deriveMailbox(
  sharedSecret: Buffer,
  epoch: number,
  direction: "a2b" | "b2a",
): string {
  return createHash("sha256")
    .update(sharedSecret)
    .update(`kode-mailbox-v1|${epoch}|${direction}`)
    .digest("hex");
}

export async function startRelay(clock?: ManualClock): Promise<{
  relay: RelayServer;
  port: number;
  log: ZeroLog;
  clock: ManualClock;
}> {
  const manual = clock ?? new ManualClock(1_700_000_000_000);
  const log = new ZeroLog("info", () => {});
  const relay = new RelayServer({
    host: "127.0.0.1",
    port: 0,
    clock: manual,
    log,
    sweepIntervalMs: 60_000,
    fetchImpl: async () => ({ ok: false, status: 404, text: async () => "" }),
  });
  const { port } = await relay.listen();
  return { relay, port, log, clock: manual };
}

export function connect(port: number): Promise<WebSocket> {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(`ws://127.0.0.1:${port}`);
    ws.once("open", () => resolve(ws));
    ws.once("error", reject);
  });
}

export function waitFor(
  ws: WebSocket,
  predicate: (msg: Record<string, unknown>) => boolean,
  timeoutMs = 2000,
): Promise<Record<string, unknown>> {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      ws.off("message", onMsg);
      reject(new Error("timeout waiting for ws message"));
    }, timeoutMs);
    const onMsg = (data: WebSocket.RawData) => {
      const msg = JSON.parse(data.toString()) as Record<string, unknown>;
      if (predicate(msg)) {
        clearTimeout(timer);
        ws.off("message", onMsg);
        resolve(msg);
      }
    };
    ws.on("message", onMsg);
  });
}

export function send(ws: WebSocket, msg: unknown): void {
  ws.send(JSON.stringify(msg));
}

export async function closeAll(
  relay: RelayServer,
  sockets: WebSocket[],
): Promise<void> {
  for (const s of sockets) {
    try {
      s.close();
    } catch {
      /* ignore */
    }
  }
  await relay.close();
}
