import { createHash, randomBytes } from 'node:crypto';

const PROCESS_SALT = randomBytes(16);

/** In-memory only. Keys are salted hashes; raw addresses are never stored or logged. */
export class MemoryRateLimiter {
  private readonly hits = new Map<string, number[]>();

  keyFor(remoteAddress: string | undefined): string {
    return createHash('sha256').update(PROCESS_SALT).update(remoteAddress ?? 'unknown').digest('hex');
  }

  allow(key: string, limit: number, windowMs: number, now = Date.now()): boolean {
    const recent = (this.hits.get(key) ?? []).filter((t) => now - t < windowMs);
    if (recent.length >= limit) {
      this.hits.set(key, recent);
      return false;
    }
    recent.push(now);
    this.hits.set(key, recent);
    return true;
  }

  sweep(now = Date.now(), windowMs = 60_000): void {
    for (const [key, times] of this.hits) {
      const recent = times.filter((t) => now - t < windowMs);
      if (recent.length === 0) this.hits.delete(key);
      else this.hits.set(key, recent);
    }
  }
}

export class ReplayCache {
  private readonly seen = new Map<string, number>();

  remember(id: string, ttlMs: number, now = Date.now()): boolean {
    this.sweep(now);
    const exp = this.seen.get(id);
    if (exp && exp > now) return false;
    this.seen.set(id, now + ttlMs);
    return true;
  }

  sweep(now = Date.now()): void {
    for (const [id, exp] of this.seen) {
      if (exp <= now) this.seen.delete(id);
    }
  }
}
