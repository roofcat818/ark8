const TTL_MS = 5 * 60 * 1000;

export class MemoryCache<T> {
  private readonly items = new Map<string, { value: T; expiresAt: number }>();
  constructor(private readonly ttlMs = TTL_MS, private readonly now: () => number = () => Date.now()) {}

  get(key: string): T | undefined {
    const hit = this.items.get(key);
    if (!hit) return undefined;
    if (hit.expiresAt <= this.now()) return undefined;
    return hit.value;
  }

  peek(key: string): T | undefined {
    return this.items.get(key)?.value;
  }

  isFresh(key: string): boolean {
    const hit = this.items.get(key);
    return !!hit && hit.expiresAt > this.now();
  }

  set(key: string, value: T): void {
    this.items.set(key, { value, expiresAt: this.now() + this.ttlMs });
  }
}
