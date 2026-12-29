/** Fixed envelope buckets. Observers only ever see one of these sizes. */
export const BUCKET_SIZES = [4096, 16384, 65536, 524288, 1048576, 2097152, 4194304] as const;
/** Largest padded bucket plus AES-GCM nonce and tag, for legacy and newly sealed envelopes. */
export const MAX_ENVELOPE_BYTES = 4_194_304 + 32;
export type BucketSize = (typeof BUCKET_SIZES)[number];

export const MAILBOX_HEX_LEN = 64;
export const ENVELOPE_ID_HEX_LEN = 32;
export const INVITE_SLOT_HEX_LEN = 64;

export const MAX_ENVELOPE_TTL_MS = 24 * 60 * 60 * 1000;
export const INVITE_TTL_MS = 10 * 60 * 1000;
export const HANDSHAKE_TTL_MS = 10 * 60 * 1000;
export const SWEEP_INTERVAL_MS = 15_000;
export const MAX_QUEUE_PER_MAILBOX = 256;
export const MAX_SUBSCRIPTIONS_PER_SOCKET = 64;
export const MAX_INVITES = 10_000;

export const CALL_AUDIO_MAX_BYTES = 64 * 1024;
export const CALL_AUDIO_MAX_FRAMES = 40;
export const CALL_AUDIO_TTL_MS = 8_000;
export const CALL_AUDIO_WAIT_MS = 10_000;
export const CALL_SIGNAL_MAX_BYTES = 64 * 1024;
export const CALL_SIGNAL_MAX_FRAMES = 120;
export const CALL_SIGNAL_TTL_MS = 60_000;
export const CALL_SIGNAL_WAIT_MS = 10_000;
export const CALL_FRAME_MAX_B64 = 24_000;
export const CALL_FRAME_MAX_QUEUE = 64;

export const MAX_JSON_BYTES = 8_000_000;
export const MAX_WS_MESSAGE_BYTES = 6_000_000;
export const MAX_WS_PER_IDENTITY = 4;
export const MAX_WS_GLOBAL = 4_000;
export const WS_MSG_PER_SEC = 40;
export const WS_SOCKET_MSG_PER_SEC = 20;
export const WS_SOCKET_MSG_BURST = 40;
export const WS_SOCKET_FLOOD_CLOSE_MS = 3_000;
export const WS_SOCKET_FLOOD_COOLDOWN_MS = 30_000;
export const WS_SOCKET_COOLDOWN_BURST = 5;
export const WS_SUB_PER_10S = 4;
export const MAX_ALAN_INVITES = 2_000;
export const CALL_FRAMES_PER_SEC = 50;
export const AUTH_SKEW_MS = 5 * 60 * 1000;
export const AUTH_NONCE_TTL_MS = 5 * 60 * 1000;
export const TURN_TTL_SEC = 3600;

export const ROOM_RE = /^[A-Za-z0-9_-]{16,128}$/;
export const PEER_RE = /^[A-Za-z0-9_-]{8,64}$/;

/** Shared product limits. Keep in sync with KODECore `KodeLimits`. */
export const GROUP_MEMBERS_MAX = 8;
export const VOICE_PARTICIPANTS_MAX = 8;
export const SIMULTANEOUS_CAMERAS_MAX = 4;
export const ROOMS_PER_ALAN_MAX = 8;
export const ALAN_MEMBERS_MAX = 50;

export const SFU_JSON_MAX_BYTES = 256_000;
export const SFU_SESSION_IDLE_MS = 45_000;
export const GIF_MAX_BYTES = 6 * 1024 * 1024;
export const GIF_PROXY_TTL_SEC = 7 * 24 * 60 * 60;
export const GIPHY_MEDIA_CACHE_SEC = 24 * 60 * 60;
export const GIPHY_MEDIA_MEMORY_BYTES = 24 * 1024 * 1024;
export const SFU_API_BASE = "https://rtc.live.cloudflare.com/v1";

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
