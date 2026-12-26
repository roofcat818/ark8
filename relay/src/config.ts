export interface RelayConfig {
  host: string;
  port: number;
  dataDir: string;
  inviteRequired: boolean;
  inviteCodes: string[];
  inviteSingleUse: boolean;
  envelopeTtlMs: number;
  maxEnvelopeBytes: number;
  tlsCert?: string;
  tlsKey?: string;
  turnSecret: string;
  turnUrls: string[];
  iceTransportPolicy: 'all' | 'relay';
  turnTtlSec: number;
  authSkewMs: number;
}

export const DEFAULT_STUN_URLS = [
  'stun:stun.l.google.com:19302',
  'stun:stun1.l.google.com:19302',
  'stun:stun.cloudflare.com:3478',
];

export function isPublicTurnUrl(url: string): boolean {
  const value = url.trim().toLowerCase();
  if (!value.startsWith('turn:') && !value.startsWith('turns:')) return false;
  return !value.includes('127.0.0.1') && !value.includes('localhost') && !value.includes('[::1]');
}

export function resolveIceServers(turnUrls: string[]): { urls: string[]; iceTransportPolicy: 'all' | 'relay' } {
  const publicTurn = turnUrls.filter(isPublicTurnUrl);
  if (publicTurn.length > 0) {
    return { urls: [...publicTurn, ...DEFAULT_STUN_URLS], iceTransportPolicy: 'relay' };
  }
  return { urls: [...DEFAULT_STUN_URLS], iceTransportPolicy: 'all' };
}

function splitList(value: string | undefined): string[] {
  if (!value) return [];
  return value.split(',').map((s) => s.trim()).filter(Boolean);
}

const MAX_ENVELOPE_TTL_MS = 8 * 86_400_000;

function clampTtl(raw: string | undefined): number {
  const n = Number(raw ?? MAX_ENVELOPE_TTL_MS);
  if (!Number.isFinite(n) || n <= 0) return MAX_ENVELOPE_TTL_MS;
  return Math.min(n, MAX_ENVELOPE_TTL_MS);
}

export function loadConfig(env: NodeJS.ProcessEnv = process.env): RelayConfig {
  const ice = resolveIceServers(splitList(env.TURN_URLS));
  return {
    host: env.RELAY_HOST ?? '0.0.0.0',
    port: Number(env.RELAY_PORT ?? env.PORT ?? 8443),
    dataDir: env.RELAY_DATA_DIR ?? './data',
    inviteRequired: (env.INVITE_REQUIRED ?? 'false').toLowerCase() === 'true',
    inviteCodes: splitList(env.INVITE_CODES),
    inviteSingleUse: (env.INVITE_SINGLE_USE ?? 'false').toLowerCase() === 'true',
    envelopeTtlMs: clampTtl(env.ENVELOPE_TTL_MS),
    maxEnvelopeBytes: Number(env.MAX_ENVELOPE_BYTES ?? 8 * 1024 * 1024),
    tlsCert: env.TLS_CERT,
    tlsKey: env.TLS_KEY,
    turnSecret: env.TURN_SECRET ?? 'change-me-turn-secret',
    turnUrls: ice.urls,
    iceTransportPolicy: ice.iceTransportPolicy,
    turnTtlSec: Number(env.TURN_TTL_SEC ?? 3600),
    authSkewMs: Number(env.AUTH_SKEW_MS ?? 30_000),
  };
}
