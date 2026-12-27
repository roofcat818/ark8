/** Isolate-local token bucket used when a Rate Limiting binding is missing. */
export class TokenBucket {
  private readonly buckets = new Map<string, { tokens: number; updated: number }>();

  constructor(
    private readonly ratePerSec: number,
    private readonly burst: number,
  ) {}

  take(key: string, now = Date.now(), cost = 1): boolean {
    const current = this.buckets.get(key) ?? { tokens: this.burst, updated: now };
    const elapsed = Math.max(0, now - current.updated) / 1000;
    const tokens = Math.min(this.burst, current.tokens + elapsed * this.ratePerSec);
    if (tokens < cost) {
      this.buckets.set(key, { tokens, updated: now });
      return false;
    }
    this.buckets.set(key, { tokens: tokens - cost, updated: now });
    if (this.buckets.size > 20_000) {
      const first = this.buckets.keys().next().value;
      if (first) this.buckets.delete(first);
    }
    return true;
  }
}

export class SlidingWindow {
  private readonly hits = new Map<string, number[]>();

  constructor(
    private readonly limit: number,
    private readonly windowMs: number,
  ) {}

  allow(key: string, now = Date.now()): boolean {
    const cutoff = now - this.windowMs;
    const next = (this.hits.get(key) ?? []).filter((t) => t > cutoff);
    if (next.length >= this.limit) {
      this.hits.set(key, next);
      return false;
    }
    next.push(now);
    this.hits.set(key, next);
    return true;
  }
}

export class NonceCache {
  private readonly seen = new Map<string, number>();

  remember(nonce: string, ttlMs: number, now = Date.now()): boolean {
    this.sweep(now);
    if (this.seen.has(nonce)) return false;
    this.seen.set(nonce, now + ttlMs);
    return true;
  }

  private sweep(now: number): void {
    for (const [nonce, exp] of this.seen) {
      if (exp <= now) this.seen.delete(nonce);
    }
    if (this.seen.size > 50_000) {
      const first = this.seen.keys().next().value;
      if (first) this.seen.delete(first);
    }
  }
}
