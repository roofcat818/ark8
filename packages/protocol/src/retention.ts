/** Read / opened-within-24h ceiling. Per-chat timers cannot exceed this. */
export const MAX_RETENTION_SECONDS = 86_400;
export const MAX_RETENTION_MS = MAX_RETENTION_SECONDS * 1000;

/** Unread local messages and undelivered relay envelopes may live up to 8 days. */
export const MAX_UNREAD_RETENTION_SECONDS = 8 * MAX_RETENTION_SECONDS;
export const MAX_UNREAD_RETENTION_MS = MAX_UNREAD_RETENTION_SECONDS * 1000;

/** Opening a message older than 24h starts an 8-minute chat-history wipe. */
export const LATE_OPEN_TTL_SECONDS = 8 * 60;
export const LATE_OPEN_TTL_MS = LATE_OPEN_TTL_SECONDS * 1000;

/** Per-chat disappearing timers. 24h is the ceiling; there is no "off" / forever. */
export const DISAPPEAR_CHOICES_SECONDS = [30, 300, 3600, 21600, 86400] as const;
export const DEFAULT_DISAPPEAR_SECONDS = MAX_RETENTION_SECONDS;

export function clampRetentionMs(requestedMs: number | undefined): number {
  if (requestedMs === undefined || Number.isNaN(requestedMs) || requestedMs <= 0) {
    return MAX_RETENTION_MS;
  }
  return Math.min(requestedMs, MAX_RETENTION_MS);
}

export function clampUnreadRetentionMs(requestedMs: number | undefined): number {
  if (requestedMs === undefined || Number.isNaN(requestedMs) || requestedMs <= 0) {
    return MAX_UNREAD_RETENTION_MS;
  }
  return Math.min(requestedMs, MAX_UNREAD_RETENTION_MS);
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

export function unreadExpiresAtMs(createdAtMs: number): number {
  return createdAtMs + MAX_UNREAD_RETENTION_MS;
}

export function isExpired(expiresAt: number, now = Date.now()): boolean {
  return now >= expiresAt;
}

export function isOlderThanMaxRetention(createdAtMs: number, now = Date.now()): boolean {
  return now - createdAtMs >= MAX_RETENTION_MS;
}

export function isOlderThanUnreadRetention(createdAtMs: number, now = Date.now()): boolean {
  return now - createdAtMs >= MAX_UNREAD_RETENTION_MS;
}

export function isLateOpen(sentAtMs: number, openedAtMs: number): boolean {
  return openedAtMs - sentAtMs > MAX_RETENTION_MS;
}

export function lateOpenWipeAtMs(openedAtMs: number): number {
  return openedAtMs + LATE_OPEN_TTL_MS;
}

export function formatCountdown(remainingMs: number): string {
  const total = Math.max(0, Math.ceil(remainingMs / 1000));
  const minutes = Math.floor(total / 60);
  const seconds = total % 60;
  return `${String(minutes).padStart(2, '0')}:${String(seconds).padStart(2, '0')}`;
}

export function purgeExpired<T extends { expiresAt: number }>(items: T[], now = Date.now()): T[] {
  return items.filter((item) => !isExpired(item.expiresAt, now));
}

export function purgeOlderThanMaxRetention<T extends { createdAt: number }>(items: T[], now = Date.now()): T[] {
  return items.filter((item) => !isOlderThanMaxRetention(item.createdAt, now));
}
