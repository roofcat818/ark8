import { gcm } from "@noble/ciphers/aes";
import { b64decode, b64encode, concatBytes, hexEncode, randomBytes, readU32be, u32be } from "./bytes.js";
import { pad, unpad } from "./padding.js";
import { nextRecv, nextSend, type RatchetState } from "./ratchet.js";

export type PayloadKind =
  | "text"
  | "voice"
  | "nudge"
  | "viewOnce"
  | "receipt"
  | "typing"
  | "screenshotAlert"
  | "callSignal"
  | "profile"
  | "intro"
  | "voiceListened"
  | "dummy"
  | "destructNotice"
  | "accountDestroyed"
  | "videoNote"
  | "reaction"
  | "viewOnceOpened"
  | "feedVideo";

export interface InnerPayload {
  kind: PayloadKind;
  senderKodeID: string;
  senderAgreementPub: Uint8Array;
  senderSigningPub: Uint8Array;
  body: Uint8Array;
  sentAt: number;
  replyTo?: string;
  reaction?: string;
  messageID?: string;
}

export interface SealedPacket {
  mailboxHex: string;
  envelopeID: string;
  blob: Uint8Array;
}

function encodePayload(payload: InnerPayload): Uint8Array {
  const json: Record<string, unknown> = {
    kind: payload.kind,
    senderKodeID: payload.senderKodeID,
    senderAgreementPub: b64encode(payload.senderAgreementPub),
    senderSigningPub: b64encode(payload.senderSigningPub),
    body: b64encode(payload.body),
    sentAt: payload.sentAt,
  };
  if (payload.replyTo) json.replyTo = payload.replyTo;
  if (payload.reaction) json.reaction = payload.reaction;
  if (payload.messageID) json.messageID = payload.messageID;
  return new TextEncoder().encode(JSON.stringify(json));
}

function decodePayload(data: Uint8Array): InnerPayload {
  const json = JSON.parse(new TextDecoder().decode(data)) as Record<string, unknown>;
  return {
    kind: json.kind as PayloadKind,
    senderKodeID: String(json.senderKodeID),
    senderAgreementPub: b64decode(String(json.senderAgreementPub)),
    senderSigningPub: b64decode(String(json.senderSigningPub)),
    body: b64decode(String(json.body)),
    sentAt: Number(json.sentAt),
    replyTo: typeof json.replyTo === "string" ? json.replyTo : undefined,
    reaction: typeof json.reaction === "string" ? json.reaction : undefined,
    messageID: typeof json.messageID === "string" ? json.messageID : undefined,
  };
}

function sealAes(plaintext: Uint8Array, key: Uint8Array, aad: Uint8Array): Uint8Array {
  const nonce = randomBytes(12);
  const sealed = gcm(key, nonce, aad).encrypt(plaintext);
  return concatBytes(nonce, sealed);
}

function openAes(combined: Uint8Array, key: Uint8Array, aad: Uint8Array): Uint8Array {
  if (combined.length < 28) throw new Error("decryptFailed");
  const nonce = combined.slice(0, 12);
  const sealed = combined.slice(12);
  return gcm(key, nonce, aad).decrypt(sealed);
}

export function sealPayload(payload: InnerPayload, state: RatchetState, mailboxHex: string): SealedPacket {
  const inner = encodePayload(payload);
  const padded = pad(inner);
  const step = nextSend(state);
  const header = concatBytes(u32be(step.n), u32be(step.pn));
  const ciphertext = sealAes(padded, step.key, header);
  const framed = pad(concatBytes(header, ciphertext));
  return {
    mailboxHex,
    envelopeID: hexEncode(randomBytes(16)),
    blob: framed,
  };
}

export function openPacket(blob: Uint8Array, state: RatchetState): InnerPayload {
  const framed = unpad(blob);
  if (framed.length <= 8) throw new Error("decryptFailed");
  const header = framed.slice(0, 8);
  const n = readU32be(header, 0);
  const key = nextRecv(state, n);
  const padded = openAes(framed.slice(8), key, header);
  return decodePayload(unpad(padded));
}
