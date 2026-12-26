import { hkdf } from '@noble/hashes/hkdf.js';
import { sha256 } from '@noble/hashes/sha2.js';
import { hmac } from '@noble/hashes/hmac.js';
import { concat, utf8 } from './bytes.js';

export function hkdfSha256(
  ikm: Uint8Array,
  salt: Uint8Array | undefined,
  info: string,
  length: number,
): Uint8Array {
  return hkdf(sha256, ikm, salt, utf8(info), length);
}

/** Signal-style chain KDF: HMAC-SHA256 with distinct constants. */
export function kdfChain(chainKey: Uint8Array): { nextChainKey: Uint8Array; messageKey: Uint8Array } {
  const messageKey = hmac(sha256, chainKey, new Uint8Array([0x01]));
  const nextChainKey = hmac(sha256, chainKey, new Uint8Array([0x02]));
  return { nextChainKey, messageKey };
}

/** Root KDF: HKDF-SHA256 over DH output, salted with the current root key. */
export function kdfRoot(rootKey: Uint8Array, dhOut: Uint8Array): { rootKey: Uint8Array; chainKey: Uint8Array } {
  const okm = hkdfSha256(dhOut, rootKey, 'ARK8-Root-v1', 64);
  return { rootKey: okm.slice(0, 32), chainKey: okm.slice(32, 64) };
}

export function deriveAeadKey(messageKey: Uint8Array): Uint8Array {
  return hkdfSha256(messageKey, undefined, 'ARK8-AEAD-v1', 32);
}

export function x3dhMasterSecret(dhConcat: Uint8Array): Uint8Array {
  const salt = new Uint8Array(32);
  return hkdfSha256(dhConcat, salt, 'ARK8-X3DH-v1', 32);
}

export function fingerprintMaterial(a: Uint8Array, b: Uint8Array): Uint8Array {
  const [first, second] = compareBytes(a, b) <= 0 ? [a, b] : [b, a];
  return concat(utf8('ARK8-FP-v1'), first, second);
}

function compareBytes(a: Uint8Array, b: Uint8Array): number {
  const n = Math.min(a.length, b.length);
  for (let i = 0; i < n; i++) {
    if (a[i]! !== b[i]!) return a[i]! - b[i]!;
  }
  return a.length - b.length;
}
