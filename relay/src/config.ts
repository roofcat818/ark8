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
  turnTtlSec: number;
  authSkewMs: number;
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
  return {
    host: env.RELAY_HOST ?? '0.0.0.0',
    port: Number(env.RELAY_PORT ?? env.PORT ?? 8443),
    dataDir: env.RELAY_DATA_DIR ?? './data',
    inviteRequired: (env.INVITE_REQUIRED ?? 'false').toLowerCase() === 'true',
    inviteCodes: splitList(env.INVITE_CODES),
    inviteSingleUse: (env.INVITE_SINGLE_USE ?? 'false').toLowerCase() === 'true',
    envelopeTtlMs: clampTtl(env.ENVELOPE_TTL_MS),
    maxEnvelopeBytes: Number(env.MAX_ENVELOPE_BYTES ?? 2 * 1024 * 1024),
    tlsCert: env.TLS_CERT,
    tlsKey: env.TLS_KEY,
    turnSecret: env.TURN_SECRET ?? 'change-me-turn-secret',
    turnUrls: splitList(env.TURN_URLS ?? 'turn:127.0.0.1:3478'),
    turnTtlSec: Number(env.TURN_TTL_SEC ?? 3600),
    authSkewMs: Number(env.AUTH_SKEW_MS ?? 30_000),
  };
}
