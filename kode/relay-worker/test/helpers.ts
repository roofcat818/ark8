import { SELF } from "cloudflare:test";
import { bytesToB64, bytesToB64url, bytesToHex } from "../src/protocol";

export interface TestIdentity {
  publicKey: Uint8Array;
  privateKey: CryptoKey;
  ip: string;
}

export async function makeIdentity(ip = randomIp()): Promise<TestIdentity> {
  const pair = (await crypto.subtle.generateKey({ name: "Ed25519" }, true, ["sign", "verify"])) as CryptoKeyPair;
  const publicKey = new Uint8Array(await crypto.subtle.exportKey("raw", pair.publicKey) as ArrayBuffer);
  return { publicKey, privateKey: pair.privateKey, ip };
}

export function randomIp(): string {
  const n = crypto.getRandomValues(new Uint8Array(3));
  return `203.0.${n[0]}.${(n[1]! % 250) + 1}`;
}

export function mailbox(): string {
  return bytesToHex(crypto.getRandomValues(new Uint8Array(32)));
}

export function envelopeId(): string {
  return bytesToHex(crypto.getRandomValues(new Uint8Array(16)));
}

export function inviteSlot(): string {
  return bytesToHex(crypto.getRandomValues(new Uint8Array(32)));
}

export function paddedBlob(size = 4096): Uint8Array {
  const out = new Uint8Array(size);
  for (let offset = 0; offset < size; offset += 65536) {
    crypto.getRandomValues(out.subarray(offset, Math.min(size, offset + 65536)));
  }
  return out;
}

export function b64(buf: Uint8Array): string {
  return bytesToB64(buf);
}

async function sha256Hex(data: ArrayBuffer): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", data);
  return bytesToHex(new Uint8Array(digest));
}

export async function signHeaders(
  identity: TestIdentity,
  method: string,
  pathWithQuery: string,
  body: ArrayBuffer,
): Promise<Record<string, string>> {
  const ts = String(Date.now());
  const nonce = bytesToB64url(crypto.getRandomValues(new Uint8Array(18)));
  const bodyHash = await sha256Hex(body);
  const payload = ["kode-relay-auth-v1", method.toUpperCase(), pathWithQuery, ts, nonce, bodyHash].join("\n");
  const sig = new Uint8Array(
    await crypto.subtle.sign({ name: "Ed25519" }, identity.privateKey, new TextEncoder().encode(payload)),
  );
  return {
    "x-kode-key": bytesToB64url(identity.publicKey),
    "x-kode-ts": ts,
    "x-kode-nonce": nonce,
    "x-kode-sig": bytesToB64url(sig),
    "cf-connecting-ip": identity.ip,
    "cf-ipcountry": "TR",
    "x-kode-client": "3",
  };
}

const registered = new WeakSet<TestIdentity>();

export async function ensureRegistered(identity: TestIdentity): Promise<void> {
  if (registered.has(identity)) return;
  const digest = await crypto.subtle.digest("SHA-256", identity.publicKey);
  const id = bytesToHex(new Uint8Array(digest));
  const username = `t${id.slice(0, 12)}`;
  await SELF.fetch("https://kode-relay.test/v1/account/register", {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "cf-ipcountry": "TR",
      "cf-connecting-ip": identity.ip,
      "x-kode-client": "3",
    },
    body: JSON.stringify({
      username,
      auth: "a".repeat(64),
      blob: "b".repeat(80),
      identity: id,
      agreementPub: "YWdyZWVtZW50",
      signingPub: "c2lnbmluZw",
      displayName: "Test",
      inbox: id,
    }),
  });
  registered.add(identity);
}

export async function signedFetch(
  identity: TestIdentity,
  path: string,
  init: { method?: string; body?: BodyInit | null; headers?: Record<string, string> } = {},
): Promise<Response> {
  await ensureRegistered(identity);
  const method = init.method ?? "GET";
  let bodyBuf = new ArrayBuffer(0);
  if (init.body != null && method !== "GET" && method !== "HEAD") {
    if (typeof init.body === "string") bodyBuf = new TextEncoder().encode(init.body).buffer as ArrayBuffer;
    else if (init.body instanceof Uint8Array) {
      bodyBuf = init.body.buffer.slice(init.body.byteOffset, init.body.byteOffset + init.body.byteLength) as ArrayBuffer;
    } else if (init.body instanceof ArrayBuffer) bodyBuf = init.body;
  }
  const send = async () =>
    SELF.fetch(`https://kode-relay.test${path}`, {
      method,
      headers: {
        ...(await signHeaders(identity, method, path, bodyBuf)),
        ...(init.headers ?? {}),
      },
      body: method === "GET" || method === "HEAD" ? undefined : bodyBuf,
    });
  let lastError: unknown;
  for (let attempt = 0; attempt < 4; attempt++) {
    try {
      const response = await send();
      if (response.status < 500) return response;
    } catch (error) {
      lastError = error;
      if (!String(error).includes("invalidating this Durable Object")) throw error;
    }
    await new Promise((resolve) => setTimeout(resolve, 30));
  }
  if (lastError) throw lastError;
  return send();
}

export async function signedJson(
  identity: TestIdentity,
  path: string,
  body: unknown,
): Promise<Response> {
  return signedFetch(identity, path, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body),
  });
}

export async function openWs(identity: TestIdentity): Promise<WebSocket> {
  await ensureRegistered(identity);
  const path = "/v1/ws";
  const headers = {
    ...(await signHeaders(identity, "GET", path, new ArrayBuffer(0))),
    Upgrade: "websocket",
    "x-kode-client": "3",
  };
  let lastError: unknown;
  for (let attempt = 0; attempt < 4; attempt++) {
    try {
      const response = await SELF.fetch(`https://kode-relay.test${path}`, {
      headers: {
        ...(await signHeaders(identity, "GET", path, new ArrayBuffer(0))),
        Upgrade: "websocket",
        "cf-ipcountry": "TR",
        "x-kode-client": "3",
      },
      });
      const socket = response.webSocket;
      if (socket) {
        socket.accept();
        return socket;
      }
      if (response.status < 500) throw new Error(`ws upgrade failed: ${response.status}`);
    } catch (error) {
      lastError = error;
      if (!String(error).includes("invalidating this Durable Object") && !(error instanceof Error && error.message.startsWith("ws upgrade"))) {
        throw error;
      }
    }
    await new Promise((resolve) => setTimeout(resolve, 30));
  }
  throw lastError ?? new Error("ws upgrade failed");
}

export function waitFor(
  ws: WebSocket,
  predicate: (msg: Record<string, unknown>) => boolean,
  timeoutMs = 2000,
): Promise<Record<string, unknown>> {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      ws.removeEventListener("message", onMsg);
      reject(new Error("timeout waiting for ws message"));
    }, timeoutMs);
    const onMsg = (event: MessageEvent) => {
      const msg = JSON.parse(String(event.data)) as Record<string, unknown>;
      if (predicate(msg)) {
        clearTimeout(timer);
        ws.removeEventListener("message", onMsg);
        resolve(msg);
      }
    };
    ws.addEventListener("message", onMsg);
  });
}

export function send(ws: WebSocket, msg: unknown): void {
  ws.send(JSON.stringify(msg));
}
