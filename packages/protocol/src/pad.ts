import { concat, random, u32be } from './bytes.js';

/** Versioned 256-byte bucket padding so ciphertext length hides exact payload size. */
export const PAD_MAGIC = utf8Magic();
export const PAD_BUCKET = 256;

function utf8Magic(): Uint8Array {
  return new TextEncoder().encode('ARK8PAD1');
}

export function padPayload(plaintext: Uint8Array): Uint8Array {
  const header = concat(PAD_MAGIC, u32be(plaintext.length));
  const minLen = header.length + plaintext.length;
  const paddedLen = Math.ceil(minLen / PAD_BUCKET) * PAD_BUCKET;
  const out = new Uint8Array(paddedLen);
  out.set(header, 0);
  out.set(plaintext, header.length);
  if (paddedLen > minLen) out.set(random(paddedLen - minLen), minLen);
  return out;
}

export function unpadPayload(padded: Uint8Array): Uint8Array {
  if (padded.length >= PAD_MAGIC.length + 4 && startsWith(padded, PAD_MAGIC)) {
    const len = new DataView(padded.buffer, padded.byteOffset + PAD_MAGIC.length, 4).getUint32(0, false);
    const start = PAD_MAGIC.length + 4;
    if (len > padded.length - start) throw new Error('invalid padded payload');
    return padded.slice(start, start + len);
  }
  return padded;
}

function startsWith(bytes: Uint8Array, prefix: Uint8Array): boolean {
  if (bytes.length < prefix.length) return false;
  for (let i = 0; i < prefix.length; i++) {
    if (bytes[i] !== prefix[i]) return false;
  }
  return true;
}
