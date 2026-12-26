/** GIF attachments travel inside Double Ratchet and obey the 24h ceiling. */
export const MAX_GIF_BYTES = 1_500_000;
export const GIF_MIME = 'image/gif';

export const MAX_VOICE_BYTES = 1_500_000;
export const MAX_PHOTO_BYTES = 1_500_000;
export const MAX_VIDEO_BYTES = 4_500_000;
export const VOICE_MIME = 'audio/mp4';
export const PHOTO_MIME = 'image/jpeg';
export const VIDEO_MIME = 'video/mp4';
export const VIEW_ONCE_KINDS = ['photo', 'video'] as const;
export const EPHEMERAL_MEDIA_KINDS = ['voice_note', 'photo', 'video'] as const;

export function isVoiceNoteKind(kind: string | undefined): boolean {
  return kind === 'voice_note';
}

export function isViewOnceKind(kind: string | undefined): boolean {
  return kind === 'photo' || kind === 'video';
}

export function isEphemeralMediaKind(kind: string | undefined): boolean {
  return kind === 'voice_note' || kind === 'photo' || kind === 'video';
}

export function isJpegBytes(bytes: Uint8Array): boolean {
  return bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff;
}

export function isPngBytes(bytes: Uint8Array): boolean {
  return (
    bytes.length >= 8 &&
    bytes[0] === 0x89 &&
    bytes[1] === 0x50 &&
    bytes[2] === 0x4e &&
    bytes[3] === 0x47
  );
}

export function isMp4Bytes(bytes: Uint8Array): boolean {
  if (bytes.length < 12) return false;
  return bytes[4] === 0x66 && bytes[5] === 0x74 && bytes[6] === 0x79 && bytes[7] === 0x70;
}

export function assertVoicePayload(bytes: Uint8Array): void {
  if (bytes.length < 8) throw new Error('voice note is empty');
  if (bytes.length > MAX_VOICE_BYTES) throw new Error('voice note exceeds size limit');
}

export function isWebpBytes(bytes: Uint8Array): boolean {
  if (bytes.length < 12) return false;
  return bytes[0] === 0x52 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x46
    && bytes[8] === 0x57 && bytes[9] === 0x45 && bytes[10] === 0x42 && bytes[11] === 0x50;
}

export function assertPhotoPayload(bytes: Uint8Array): void {
  if (!isJpegBytes(bytes) && !isPngBytes(bytes) && !isGifBytes(bytes) && !isWebpBytes(bytes)) {
    throw new Error('photo must be JPEG, PNG, GIF, or WebP');
  }
  if (bytes.length > MAX_PHOTO_BYTES) throw new Error('photo exceeds size limit');
}

export function assertVideoPayload(bytes: Uint8Array): void {
  if (!isMp4Bytes(bytes)) throw new Error('video must be MP4 or MOV');
  if (bytes.length > MAX_VIDEO_BYTES) throw new Error('video exceeds size limit');
}

export function isGifBytes(bytes: Uint8Array): boolean {
  if (bytes.length < 6) return false;
  const sig = String.fromCharCode(bytes[0]!, bytes[1]!, bytes[2]!, bytes[3]!, bytes[4]!, bytes[5]!);
  return sig === 'GIF87a' || sig === 'GIF89a';
}

export function assertGifPayload(bytes: Uint8Array): void {
  if (!isGifBytes(bytes)) throw new Error('attachment is not a GIF');
  if (bytes.length > MAX_GIF_BYTES) throw new Error('GIF exceeds size limit');
}
