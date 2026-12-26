import { xchacha20poly1305 } from '@noble/ciphers/chacha.js';
import { random } from './bytes.js';

export const NONCE_LEN = 24;
export const KEY_LEN = 32;

export function aeadEncrypt(key: Uint8Array, plaintext: Uint8Array, aad: Uint8Array): Uint8Array {
  if (key.length !== KEY_LEN) throw new Error('AEAD key must be 32 bytes');
  const nonce = random(NONCE_LEN);
  const ct = xchacha20poly1305(key, nonce, aad).encrypt(plaintext);
  const out = new Uint8Array(NONCE_LEN + ct.length);
  out.set(nonce, 0);
  out.set(ct, NONCE_LEN);
  return out;
}

export function aeadDecrypt(key: Uint8Array, packed: Uint8Array, aad: Uint8Array): Uint8Array {
  if (key.length !== KEY_LEN) throw new Error('AEAD key must be 32 bytes');
  if (packed.length < NONCE_LEN + 16) throw new Error('ciphertext too short');
  const nonce = packed.slice(0, NONCE_LEN);
  const ct = packed.slice(NONCE_LEN);
  return xchacha20poly1305(key, nonce, aad).decrypt(ct);
}
