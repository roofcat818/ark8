import { ed25519 } from '@noble/curves/ed25519.js';
import {
  authChallengeMessage,
  b64ToBytes,
  bodyHashHex,
  formatPin,
  signedRequestMessage,
} from '@ark8/protocol';

export function verifyAuth(opts: {
  pin: string;
  timestamp: number;
  nonce: string;
  signature: string;
  identitySignPub: string;
  skewMs: number;
  now?: number;
}): boolean {
  const now = opts.now ?? Date.now();
  if (!Number.isFinite(opts.timestamp) || Math.abs(now - opts.timestamp) > opts.skewMs) return false;
  try {
    const pin = formatPin(opts.pin);
    const msg = authChallengeMessage(pin, opts.timestamp, opts.nonce);
    return ed25519.verify(b64ToBytes(opts.signature), msg, b64ToBytes(opts.identitySignPub));
  } catch {
    return false;
  }
}

export function verifySignedRequest(opts: {
  method: string;
  path: string;
  timestamp: number;
  signature: string;
  body: string;
  identitySignPub: string;
  skewMs: number;
  now?: number;
}): boolean {
  const now = opts.now ?? Date.now();
  if (!Number.isFinite(opts.timestamp) || Math.abs(now - opts.timestamp) > opts.skewMs) return false;
  try {
    const msg = signedRequestMessage(opts.method, opts.path, opts.timestamp, bodyHashHex(opts.body));
    return ed25519.verify(b64ToBytes(opts.signature), msg, b64ToBytes(opts.identitySignPub));
  } catch {
    return false;
  }
}
