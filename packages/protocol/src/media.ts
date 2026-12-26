/** GIF attachments travel inside Double Ratchet and obey the 24h ceiling. */
export const MAX_GIF_BYTES = 400_000;
export const GIF_MIME = 'image/gif';

export function isGifBytes(bytes: Uint8Array): boolean {
  if (bytes.length < 6) return false;
  const sig = String.fromCharCode(bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5]);
  return sig === 'GIF87a' || sig === 'GIF89a';
}

export function assertGifPayload(bytes: Uint8Array): void {
  if (!isGifBytes(bytes)) throw new Error('attachment is not a GIF');
  if (bytes.length > MAX_GIF_BYTES) throw new Error('GIF exceeds 400 KB limit');
}
