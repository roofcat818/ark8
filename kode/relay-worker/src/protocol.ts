import {
  ENVELOPE_ID_HEX_LEN,
  INVITE_SLOT_HEX_LEN,
  MAILBOX_HEX_LEN,
  ROOM_RE,
  MAX_ENVELOPE_BYTES,
  isBucketSize,
  isHex,
} from "./constants";

export type ClientMessage =
  | { t: "sub"; m: string[] }
  | { t: "put"; m: string; id: string; b: string; e?: boolean; s?: boolean }
  | { t: "ack"; m: string; id: string }
  | { t: "inv.put"; s: string; b: string }
  | { t: "inv.take"; s: string }
  | { t: "ping" }
  | { t: "call.sub"; room: string; peer: string }
  | { t: "call.audio"; room: string; seq: number; kind: string; b: string }
  | { t: "call.signal"; room: string; seq: number; b: string }
  | { t: "presence"; state: string };

export type ServerMessage =
  | { t: "ok"; id?: string }
  | { t: "env"; m: string; id: string; b: string }
  | { t: "inv.ok" }
  | { t: "inv.blob"; b: string }
  | { t: "err"; c: string; id?: string }
  | { t: "pong" }
  | { t: "call.audio"; room: string; seq: number; kind: string; b: string; from: string }
  | { t: "call.signal"; room: string; seq: number; b: string; from: string }
  | { t: "presence"; state: string }
  | { t: "circle"; event: string; id: string; kind: string; member?: string }
  | { t: "chat"; conversation: string; op: string; id: string | null };

const CALL_KINDS = new Set(["audio", "video", "video_off", "hangup", "decline"]);
const PRESENCE = new Set(["online", "available", "busy", "invisible", "offline"]);

export function parseClientMessage(raw: string): ClientMessage | null {
  let obj: unknown;
  try {
    obj = JSON.parse(raw);
  } catch {
    return null;
  }
  if (!obj || typeof obj !== "object") return null;
  const msg = obj as Record<string, unknown>;
  const t = msg.t;
  if (t === "ping") return { t: "ping" };
  if (t === "sub") {
    if (!Array.isArray(msg.m) || msg.m.length === 0 || msg.m.length > 64) return null;
    const mailboxes: string[] = [];
    for (const item of msg.m) {
      if (typeof item !== "string" || !isHex(item, MAILBOX_HEX_LEN)) return null;
      mailboxes.push(item.toLowerCase());
    }
    return { t: "sub", m: mailboxes };
  }
  if (t === "put") {
    if (typeof msg.m !== "string" || typeof msg.id !== "string" || typeof msg.b !== "string") return null;
    if (!isHex(msg.m, MAILBOX_HEX_LEN) || !isHex(msg.id, ENVELOPE_ID_HEX_LEN)) return null;
    return { t: "put", m: msg.m.toLowerCase(), id: msg.id.toLowerCase(), b: msg.b, e: msg.e === true, s: msg.s === true };
  }
  if (t === "ack") {
    if (typeof msg.m !== "string" || typeof msg.id !== "string") return null;
    if (!isHex(msg.m, MAILBOX_HEX_LEN) || !isHex(msg.id, ENVELOPE_ID_HEX_LEN)) return null;
    return { t: "ack", m: msg.m.toLowerCase(), id: msg.id.toLowerCase() };
  }
  if (t === "inv.put") {
    if (typeof msg.s !== "string" || typeof msg.b !== "string") return null;
    if (!isHex(msg.s, INVITE_SLOT_HEX_LEN)) return null;
    return { t: "inv.put", s: msg.s.toLowerCase(), b: msg.b };
  }
  if (t === "inv.take") {
    if (typeof msg.s !== "string" || !isHex(msg.s, INVITE_SLOT_HEX_LEN)) return null;
    return { t: "inv.take", s: msg.s.toLowerCase() };
  }
  if (t === "call.sub") {
    if (typeof msg.room !== "string" || typeof msg.peer !== "string") return null;
    if (!ROOM_RE.test(msg.room) || !PEER_RE_OK(msg.peer)) return null;
    return { t: "call.sub", room: msg.room, peer: msg.peer };
  }
  if (t === "call.audio") {
    if (typeof msg.room !== "string" || typeof msg.b !== "string") return null;
    const seq = typeof msg.seq === "number" ? msg.seq : Number(msg.seq);
    const kind = typeof msg.kind === "string" ? msg.kind : "audio";
    if (!ROOM_RE.test(msg.room) || !Number.isInteger(seq) || seq < 0 || !CALL_KINDS.has(kind)) return null;
    return { t: "call.audio", room: msg.room, seq, kind, b: msg.b };
  }
  if (t === "call.signal") {
    if (typeof msg.room !== "string" || typeof msg.b !== "string") return null;
    const seq = typeof msg.seq === "number" ? msg.seq : Number(msg.seq);
    if (!ROOM_RE.test(msg.room) || !Number.isInteger(seq) || seq < 0) return null;
    return { t: "call.signal", room: msg.room, seq, b: msg.b };
  }
  if (t === "presence") {
    if (typeof msg.state !== "string" || !PRESENCE.has(msg.state)) return null;
    return { t: "presence", state: msg.state };
  }
  return null;
}

function PEER_RE_OK(value: string): boolean {
  return /^[A-Za-z0-9_-]{8,64}$/.test(value);
}

export function decodeBlob(b64: string): Uint8Array | null {
  try {
    const buf = b64ToBytes(b64);
    if (!buf || !isBucketSize(buf.length)) return null;
    return buf;
  } catch {
    return null;
  }
}

/** Message put/send. Bucket sizes stay valid; legacy unpadded blobs of 1..MAX are accepted too. */
export function decodeEnvelopeBlob(b64: string): Uint8Array | null {
  try {
    const buf = b64ToBytes(b64);
    if (!buf || buf.length < 1 || buf.length > MAX_ENVELOPE_BYTES) return null;
    return buf;
  } catch {
    return null;
  }
}

export function encodeBlob(buf: Uint8Array): string {
  return bytesToB64(buf);
}

export function b64ToBytes(b64: string): Uint8Array | null {
  try {
    const clean = b64.replace(/\s/g, "");
    const bin = atob(clean);
    const out = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
    return out;
  } catch {
    return null;
  }
}

export function bytesToB64(buf: Uint8Array): string {
  let bin = "";
  const chunk = 0x8000;
  for (let i = 0; i < buf.length; i += chunk) {
    bin += String.fromCharCode(...buf.subarray(i, i + chunk));
  }
  return btoa(bin);
}

export function bytesToHex(buf: Uint8Array): string {
  return [...buf].map((b) => b.toString(16).padStart(2, "0")).join("");
}

export function hexToBytes(hex: string): Uint8Array | null {
  if (hex.length % 2 !== 0) return null;
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) {
    const n = Number.parseInt(hex.slice(i * 2, i * 2 + 2), 16);
    if (!Number.isFinite(n)) return null;
    out[i] = n;
  }
  return out;
}

export function b64urlToBytes(value: string): Uint8Array | null {
  const padded = value.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((value.length + 3) % 4);
  return b64ToBytes(padded);
}

export function bytesToB64url(buf: Uint8Array): string {
  return bytesToB64(buf).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}
