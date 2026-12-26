import { sha256 } from "@noble/hashes/sha256";
import { b64decode, b64encode, hexEncode, utf8 } from "./bytes.js";
import { pad, unpad } from "./padding.js";

const WORDS = [
  "KIZIL", "KURT", "MUHUR", "KALE", "NEHIR", "YILDIZ", "PUSULA", "KULE",
  "CINAR", "LALE", "KALKAN", "KUZGUN", "DEFNE", "RUZGAR", "LIMAN", "ATLAS",
];

export function generateMeetCode(): string {
  const left = WORDS[Math.floor(Math.random() * WORDS.length)];
  const right = WORDS[Math.floor(Math.random() * WORDS.length)];
  const digits = String(Math.floor(Math.random() * 1000)).padStart(3, "0");
  return `${left}-${digits}-${right}`;
}

export function normalizeMeetCode(raw: string): string {
  const trimmed = raw.trim().toUpperCase();
  if (trimmed.startsWith("KODE://MEET/")) return trimmed.slice("KODE://MEET/".length);
  return trimmed.replaceAll(" ", "");
}

export function meetSlotToken(code: string): string {
  return hexEncode(sha256(utf8(`kode-meet-v2|${normalizeMeetCode(code)}`)));
}

export interface HandshakeCard {
  kodeID: string;
  displayName: string;
  avatarStyle: string;
  agreementPub: Uint8Array;
  signingPub: Uint8Array;
  inboxToken: string;
  bio?: string;
  presence?: string;
  photoJPEG?: Uint8Array;
  avatarHidden: boolean;
  aboutHidden: boolean;
}

export function sealHandshake(card: HandshakeCard): Uint8Array {
  const json: Record<string, unknown> = {
    kodeID: card.kodeID,
    displayName: card.displayName,
    avatarStyle: card.avatarStyle,
    agreementPub: b64encode(card.agreementPub),
    signingPub: b64encode(card.signingPub),
    inboxToken: card.inboxToken,
    avatarHidden: card.avatarHidden,
    aboutHidden: card.aboutHidden,
  };
  if (card.bio) json.bio = card.bio;
  if (card.presence) json.presence = card.presence;
  if (card.photoJPEG) json.photoJPEG = b64encode(card.photoJPEG);
  return pad(new TextEncoder().encode(JSON.stringify(json)));
}

export function openHandshake(blob: Uint8Array): HandshakeCard {
  const json = JSON.parse(new TextDecoder().decode(unpad(blob))) as Record<string, unknown>;
  return {
    kodeID: String(json.kodeID),
    displayName: String(json.displayName),
    avatarStyle: typeof json.avatarStyle === "string" ? json.avatarStyle : "anonim",
    agreementPub: b64decode(String(json.agreementPub)),
    signingPub: b64decode(String(json.signingPub)),
    inboxToken: String(json.inboxToken),
    bio: typeof json.bio === "string" ? json.bio : undefined,
    presence: typeof json.presence === "string" ? json.presence : undefined,
    photoJPEG: typeof json.photoJPEG === "string" ? b64decode(json.photoJPEG) : undefined,
    avatarHidden: Boolean(json.avatarHidden),
    aboutHidden: Boolean(json.aboutHidden),
  };
}
