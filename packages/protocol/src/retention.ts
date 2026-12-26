/** Hard maximum retention: 24 hours. Nothing message-related may live longer. */
export const MAX_RETENTION_SECONDS = 86_400;
export const MAX_RETENTION_MS = MAX_RETENTION_SECONDS * 1000;

/** Per-chat disappearing timers. 24h is the ceiling; there is no "off" / forever. */
export const DISAPPEAR_CHOICES_SECONDS = [30, 300, 3600, 21600, 86400] as const;
export const DEFAULT_DISAPPEAR_SECONDS = MAX_RETENTION_SECONDS;

export function clampRetentionMs(requestedMs: number | undefined): number {
  if (requestedMs === undefined || Number.isNaN(requestedMs) || requestedMs <= 0) {
    return MAX_RETENTION_MS;
  }
  return Math.min(requestedMs, MAX_RETENTION_MS);
}

export function clampDisappearSeconds(value: number | null | undefined): number {
  if (value === null || value === undefined || !Number.isFinite(value) || value <= 0) {
    return DEFAULT_DISAPPEAR_SECONDS;
  }
  return Math.min(Math.floor(value), MAX_RETENTION_SECONDS);
}

export function expiresAtMs(createdAtMs: number, disappearSeconds: number = DEFAULT_DISAPPEAR_SECONDS): number {
  return createdAtMs + clampDisappearSeconds(disappearSeconds) * 1000;
}

export function isExpired(expiresAt: number, now = Date.now()): boolean {
  return now >= expiresAt;
}

export function isOlderThanMaxRetention(createdAtMs: number, now = Date.now()): boolean {
  return now - createdAtMs >= MAX_RETENTION_MS;
}

export function purgeExpired<T extends { expiresAt: number }>(items: T[], now = Date.now()): T[] {
  return items.filter((item) => !isExpired(item.expiresAt, now));
}

export function purgeOlderThanMaxRetention<T extends { createdAt: number }>(items: T[], now = Date.now()): T[] {
  return items.filter((item) => !isOlderThanMaxRetention(item.createdAt, now));
}
