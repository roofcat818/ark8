export type OutboxStatus = 'queued' | 'sending' | 'sent' | 'failed';

export interface OutboxItem {
  id: string;
  toPin: string;
  blob: string;
  createdAt: number;
  attempts: number;
  status: OutboxStatus;
  lastError?: string;
}

export interface OutboxStore {
  load(): OutboxItem[];
  save(items: OutboxItem[]): void;
}

export class MemoryOutboxStore implements OutboxStore {
  private items: OutboxItem[] = [];
  load(): OutboxItem[] {
    return this.items.map((i) => ({ ...i }));
  }
  save(items: OutboxItem[]): void {
    this.items = items.map((i) => ({ ...i }));
  }
}

export class OfflineOutbox {
  constructor(private readonly store: OutboxStore) {}

  enqueue(item: Omit<OutboxItem, 'attempts' | 'status'>): OutboxItem {
    const items = this.store.load();
    const queued: OutboxItem = { ...item, attempts: 0, status: 'queued' };
    items.push(queued);
    this.store.save(items);
    return queued;
  }

  pending(): OutboxItem[] {
    return this.store.load().filter((i) => i.status === 'queued' || i.status === 'failed' || i.status === 'sending');
  }

  purgeExpired(now = Date.now(), maxAgeMs = 8 * 86_400_000): number {
    const items = this.store.load();
    const kept = items.filter((i) => now - i.createdAt < maxAgeMs);
    this.store.save(kept);
    return items.length - kept.length;
  }

  markSent(id: string): void {
    const items = this.store.load().filter((i) => i.id !== id);
    this.store.save(items);
  }

  markFailed(id: string, error: string): void {
    const items = this.store.load().map((i) =>
      i.id === id ? { ...i, status: 'failed' as const, attempts: i.attempts + 1, lastError: error } : i,
    );
    this.store.save(items);
  }

  async flush(send: (item: OutboxItem) => Promise<void>): Promise<{ sent: number; failed: number }> {
    let sent = 0;
    let failed = 0;
    const snapshot = this.pending();
    for (const item of snapshot) {
      try {
        await send(item);
        this.markSent(item.id);
        sent += 1;
      } catch (err) {
        this.markFailed(item.id, err instanceof Error ? err.message : String(err));
        failed += 1;
      }
    }
    return { sent, failed };
  }
}
