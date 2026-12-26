import { ed25519 } from '@noble/curves/ed25519.js';
import { authChallengeMessage, b64ToBytes, formatPin } from '@ark8/protocol';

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
  if (Math.abs(now - opts.timestamp) > opts.skewMs) return false;
  try {
    const pin = formatPin(opts.pin);
    const msg = authChallengeMessage(pin, opts.timestamp, opts.nonce);
    return ed25519.verify(b64ToBytes(opts.signature), msg, b64ToBytes(opts.identitySignPub));
  } catch {
    return false;
  }
}
