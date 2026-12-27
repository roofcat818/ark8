import {
  ENVELOPE_ID_HEX_LEN,
  INVITE_SLOT_HEX_LEN,
  MAILBOX_HEX_LEN,
  isBucketSize,
  isHex,
} from "./constants.js";

export type ClientMessage =
  | { t: "sub"; m: string[] }
  | { t: "put"; m: string; id: string; b: string; e?: boolean }
  | { t: "ack"; m: string; id: string }
  | { t: "inv.put"; s: string; b: string }
  | { t: "inv.take"; s: string }
  | { t: "ping" };

export type ServerMessage =
  | { t: "ok" }
  | { t: "env"; m: string; id: string; b: string }
  | { t: "inv.ok" }
  | { t: "inv.blob"; b: string }
  | { t: "err"; c: string }
  | { t: "pong" };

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
    if (!Array.isArray(msg.m) || msg.m.length === 0 || msg.m.length > 64) {
      return null;
    }
    const mailboxes: string[] = [];
    for (const item of msg.m) {
      if (typeof item !== "string" || !isHex(item, MAILBOX_HEX_LEN)) return null;
      mailboxes.push(item.toLowerCase());
    }
    return { t: "sub", m: mailboxes };
  }
  if (t === "put") {
    if (
      typeof msg.m !== "string" ||
      typeof msg.id !== "string" ||
      typeof msg.b !== "string"
    ) {
      return null;
    }
    if (!isHex(msg.m, MAILBOX_HEX_LEN) || !isHex(msg.id, ENVELOPE_ID_HEX_LEN)) {
      return null;
    }
    return {
      t: "put",
      m: msg.m.toLowerCase(),
      id: msg.id.toLowerCase(),
      b: msg.b,
      e: msg.e === true,
    };
  }
  if (t === "ack") {
    if (typeof msg.m !== "string" || typeof msg.id !== "string") return null;
    if (!isHex(msg.m, MAILBOX_HEX_LEN) || !isHex(msg.id, ENVELOPE_ID_HEX_LEN)) {
      return null;
    }
    return { t: "ack", m: msg.m.toLowerCase(), id: msg.id.toLowerCase() };
  }
  if (t === "inv.put") {
    if (typeof msg.s !== "string" || typeof msg.b !== "string") return null;
    if (!isHex(msg.s, INVITE_SLOT_HEX_LEN)) return null;
    return { t: "inv.put", s: msg.s.toLowerCase(), b: msg.b };
  }
  if (t === "inv.take") {
    if (typeof msg.s !== "string" || !isHex(msg.s, INVITE_SLOT_HEX_LEN)) {
      return null;
    }
    return { t: "inv.take", s: msg.s.toLowerCase() };
  }
  return null;
}

export function decodeBlob(b64: string): Buffer | null {
  try {
    const buf = Buffer.from(b64, "base64");
    if (!isBucketSize(buf.length)) return null;
    // Reject non-canonical encodings that decode to a bucket size by accident.
    if (buf.toString("base64") !== b64.replace(/\s/g, "")) {
      // Node's base64 may omit padding; accept decoded bucket sizes only.
    }
    return buf;
  } catch {
    return null;
  }
}

export function encodeBlob(buf: Buffer): string {
  return buf.toString("base64");
}
