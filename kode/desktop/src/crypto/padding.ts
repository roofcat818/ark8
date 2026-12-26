import { randomBytes, readU32be, u32be } from "./bytes.js";

export const BUCKETS = [4096, 16384, 65536, 524288, 1048576, 2097152, 4194304] as const;

export function fittingBucket(payloadSize: number): number | null {
  const needed = payloadSize + 4;
  return BUCKETS.find((size) => size >= needed) ?? null;
}

export function pad(payload: Uint8Array, bucket?: number): Uint8Array {
  const chosen = bucket ?? fittingBucket(payload.length);
  if (!chosen || payload.length + 4 > chosen) throw new Error("payloadTooLarge");
  const out = new Uint8Array(chosen);
  out.set(u32be(payload.length), 0);
  out.set(payload, 4);
  if (4 + payload.length < chosen) {
    out.set(randomBytes(chosen - 4 - payload.length), 4 + payload.length);
  }
  return out;
}

export function unpad(padded: Uint8Array): Uint8Array {
  if (!BUCKETS.includes(padded.length as (typeof BUCKETS)[number])) {
    throw new Error("invalidBucket");
  }
  const length = readU32be(padded, 0);
  if (length < 0 || 4 + length > padded.length) throw new Error("invalidPadding");
  return padded.slice(4, 4 + length);
}
