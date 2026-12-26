/** Fixed envelope buckets. Observers only ever see one of these sizes. */
export const BUCKET_SIZES = [4096, 16384, 65536, 524288, 1048576, 2097152, 4194304] as const;
export type BucketSize = (typeof BUCKET_SIZES)[number];

export const MAILBOX_HEX_LEN = 64; // 32-byte HKDF mailbox token
export const ENVELOPE_ID_HEX_LEN = 32; // 16-byte random id
export const INVITE_SLOT_HEX_LEN = 64;

export const MAX_ENVELOPE_TTL_MS = 24 * 60 * 60 * 1000;
export const INVITE_TTL_MS = 10 * 60 * 1000;
export const HANDSHAKE_TTL_MS = 10 * 60 * 1000;
export const SWEEP_INTERVAL_MS = 15_000;
export const MAX_QUEUE_PER_MAILBOX = 256;
export const MAX_SUBSCRIPTIONS_PER_SOCKET = 64;
export const MAX_INVITES = 10_000;

export function isBucketSize(n: number): n is BucketSize {
  return (BUCKET_SIZES as readonly number[]).includes(n);
}

export function isHex(value: string, length: number): boolean {
  if (value.length !== length) return false;
  for (let i = 0; i < value.length; i++) {
    const c = value.charCodeAt(i);
    const ok =
      (c >= 48 && c <= 57) || (c >= 97 && c <= 102) || (c >= 65 && c <= 70);
    if (!ok) return false;
  }
  return true;
}
