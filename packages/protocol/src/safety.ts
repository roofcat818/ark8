import { sha512 } from '@noble/hashes/sha2.js';
import { concat, u32be, utf8 } from './bytes.js';

const VERSION = u32be(1);
const ITERATIONS = 5200;

function iterateHash(identityPub: Uint8Array, stableId: Uint8Array): Uint8Array {
  let hash: Uint8Array = concat(VERSION, identityPub, stableId);
  for (let i = 0; i < ITERATIONS; i++) {
    hash = sha512(concat(hash, identityPub));
  }
  return hash;
}

function digitsFromHash(hash: Uint8Array): string {
  let out = '';
  for (let i = 0; i < 30; i += 5) {
    const chunk = hash.slice(i, i + 5);
    let n = 0n;
    for (const b of chunk) n = (n << 8n) + BigInt(b);
    out += (n % 100000n).toString().padStart(5, '0');
  }
  return out;
}

export function safetyNumber(
  localSignPub: Uint8Array,
  localPin: string,
  remoteSignPub: Uint8Array,
  remotePin: string,
): string {
  const a = digitsFromHash(iterateHash(localSignPub, utf8(localPin)));
  const b = digitsFromHash(iterateHash(remoteSignPub, utf8(remotePin)));
  const combined = a < b ? a + b : b + a;
  return combined.match(/.{1,5}/g)!.join(' ');
}

export function safetyQrPayload(number: string): string {
  return `ark8:safety:v1:${number.replace(/\s+/g, '')}`;
}
