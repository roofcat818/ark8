import { b64ToBytes } from './bytes.js';

/** Curated encrypted winks. Unknown ids are rejected. */
export const WINK_IDS = ['kiss', 'water_balloon', 'hug', 'spark'] as const;
export type WinkId = (typeof WINK_IDS)[number];

export const WINK_LABELS: Record<WinkId, string> = {
  kiss: 'Kiss',
  water_balloon: 'Water Balloon',
  hug: 'Hug',
  spark: 'Ping/Spark',
};

export const AVATAR_KINDS = ['monogram', 'icon', 'image'] as const;
export type AvatarKind = (typeof AVATAR_KINDS)[number];

export const AVATAR_ICONS = ['ark', 'eight', 'phosphor', 'pin', 'sanctuary', 'relay'] as const;
export type AvatarIcon = (typeof AVATAR_ICONS)[number];

/** Compact avatar snapshots travel inside wink payloads. */
export const MAX_AVATAR_BYTES = 48_000;
export const AVATAR_IMAGE_MIMES = ['image/png', 'image/jpeg', 'image/webp'] as const;

export interface WinkAvatar {
  kind: AvatarKind;
  glyph: string;
  mime?: string;
  imageB64?: string;
}

export function isWinkId(value: string | undefined | null): value is WinkId {
  return !!value && (WINK_IDS as readonly string[]).includes(value);
}

export function winkLabel(id: string): string {
  return isWinkId(id) ? WINK_LABELS[id] : 'Wink';
}

export function isAvatarKind(value: string | undefined | null): value is AvatarKind {
  return !!value && (AVATAR_KINDS as readonly string[]).includes(value);
}

export function isAvatarIcon(value: string | undefined | null): value is AvatarIcon {
  return !!value && (AVATAR_ICONS as readonly string[]).includes(value);
}

export function defaultMonogram(pin: string): string {
  const compact = pin.replace(/[^0-9A-Za-z]/g, '').toUpperCase();
  return (compact.slice(0, 2) || 'A8').padEnd(2, '8');
}

export function isAvatarImageBytes(bytes: Uint8Array): boolean {
  if (bytes.length >= 8 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47) {
    return true;
  }
  if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    return true;
  }
  if (
    bytes.length >= 12 &&
    bytes[0] === 0x52 &&
    bytes[1] === 0x49 &&
    bytes[2] === 0x46 &&
    bytes[3] === 0x46 &&
    bytes[8] === 0x57 &&
    bytes[9] === 0x45 &&
    bytes[10] === 0x42 &&
    bytes[11] === 0x50
  ) {
    return true;
  }
  return false;
}

export function avatarMimeForBytes(bytes: Uint8Array): string | null {
  if (bytes.length >= 8 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47) {
    return 'image/png';
  }
  if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    return 'image/jpeg';
  }
  if (
    bytes.length >= 12 &&
    bytes[0] === 0x52 &&
    bytes[1] === 0x49 &&
    bytes[2] === 0x46 &&
    bytes[3] === 0x46 &&
    bytes[8] === 0x57 &&
    bytes[9] === 0x45 &&
    bytes[10] === 0x42 &&
    bytes[11] === 0x50
  ) {
    return 'image/webp';
  }
  return null;
}

export function assertAvatarImage(bytes: Uint8Array): void {
  if (!isAvatarImageBytes(bytes)) throw new Error('avatar is not a PNG, JPEG, or WebP image');
  if (bytes.length > MAX_AVATAR_BYTES) throw new Error('avatar image exceeds 48 KB limit');
}

export function monogramAvatar(pin: string): WinkAvatar {
  return { kind: 'monogram', glyph: defaultMonogram(pin) };
}

export function assertWinkAvatar(avatar: WinkAvatar): void {
  if (!isAvatarKind(avatar.kind)) throw new Error('unknown avatar kind');
  if (avatar.kind === 'monogram') {
    if (!/^[0-9A-Z]{1,2}$/.test(avatar.glyph)) throw new Error('invalid monogram');
    return;
  }
  if (avatar.kind === 'icon') {
    if (!isAvatarIcon(avatar.glyph)) throw new Error('unknown avatar icon');
    return;
  }
  if (!avatar.imageB64) throw new Error('image avatar missing bytes');
  if (avatar.mime && !(AVATAR_IMAGE_MIMES as readonly string[]).includes(avatar.mime)) {
    throw new Error('unsupported avatar mime');
  }
  assertAvatarImage(b64ToBytes(avatar.imageB64));
}

export function winkAvatarFromPayload(payload: {
  avatarKind?: string;
  avatarGlyph?: string;
  mediaMime?: string;
  mediaB64?: string;
}, fallbackPin: string): WinkAvatar {
  if (!payload.avatarKind) return monogramAvatar(fallbackPin);
  const avatar: WinkAvatar = {
    kind: payload.avatarKind as AvatarKind,
    glyph: payload.avatarGlyph ?? defaultMonogram(fallbackPin),
    mime: payload.mediaMime,
    imageB64: payload.mediaB64,
  };
  try {
    assertWinkAvatar(avatar);
    return avatar;
  } catch {
    return monogramAvatar(fallbackPin);
  }
}
