import { sha256 } from '@noble/hashes/sha2.js';
import { concat, utf8 } from './bytes.js';

/** Crockford Base32 without I, L, O, U. */
const ALPHABET = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

export function derivePin(identitySignPub: Uint8Array, identityDhPub: Uint8Array): string {
  const digest = sha256(concat(utf8('ARK8-PIN-v1'), identitySignPub, identityDhPub));
  return formatPin(encodeCrockford(digest.slice(0, 5)));
}

export function formatPin(raw: string): string {
  const n = normalizePin(raw);
  return `${n.slice(0, 4)}-${n.slice(4, 8)}`;
}

export function normalizePin(pin: string): string {
  const cleaned = pin.toUpperCase().replace(/[^0-9A-Z]/g, '');
  if (cleaned.length !== 8) throw new Error('PIN must be 8 characters');
  for (const ch of cleaned) {
    if (!ALPHABET.includes(ch) && ch !== 'I' && ch !== 'L' && ch !== 'O' && ch !== 'U') {
      throw new Error('PIN contains invalid characters');
    }
  }
  return cleaned
    .replace(/O/g, '0')
    .replace(/I/g, '1')
    .replace(/L/g, '1')
    .replace(/U/g, 'V');
}

export function pinsEqual(a: string, b: string): boolean {
  return normalizePin(a) === normalizePin(b);
}

function encodeCrockford(bytes: Uint8Array): string {
  let bits = 0;
  let value = 0;
  let out = '';
  for (const b of bytes) {
    value = (value << 8) | b;
    bits += 8;
    while (bits >= 5) {
      out += ALPHABET[(value >>> (bits - 5)) & 31];
      bits -= 5;
    }
  }
  if (bits > 0) out += ALPHABET[(value << (5 - bits)) & 31];
  return out.slice(0, 8);
}

export interface QrIdentity {
  v: 1;
  pin: string;
  signPub: string;
  dhPub: string;
}

export function encodeQrPayload(pin: string, signPubB64: string, dhPubB64: string): string {
  const payload: QrIdentity = { v: 1, pin: formatPin(pin), signPub: signPubB64, dhPub: dhPubB64 };
  return `ark8:v1:${Buffer.from(JSON.stringify(payload), 'utf8').toString('base64url')}`;
}

export function decodeQrPayload(raw: string): QrIdentity {
  const trimmed = raw.trim();
  if (!trimmed.startsWith('ark8:v1:')) throw new Error('not an ARK8 QR payload');
  const json = Buffer.from(trimmed.slice('ark8:v1:'.length), 'base64url').toString('utf8');
  const parsed = JSON.parse(json) as QrIdentity;
  if (parsed.v !== 1 || !parsed.pin || !parsed.signPub || !parsed.dhPub) {
    throw new Error('invalid ARK8 QR payload');
  }
  parsed.pin = formatPin(parsed.pin);
  return parsed;
}
