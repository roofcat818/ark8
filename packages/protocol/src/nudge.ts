import { MAX_RETENTION_MS } from './retention.js';

/** Classic MSN-style nudge: at most 2 per chat in any rolling 24-hour window. */
export const NUDGE_LIMIT_PER_WINDOW = 2;
export const NUDGE_WINDOW_MS = MAX_RETENTION_MS;

export interface NudgeSnapshot {
  sent: Record<string, number[]>;
  received: Record<string, number[]>;
}

function prune(stamps: number[], now: number): number[] {
  return stamps.filter((t) => now - t < NUDGE_WINDOW_MS);
}

export class NudgeLedger {
  sent = new Map<string, number[]>();
  received = new Map<string, number[]>();

  remaining(chatPin: string, now = Date.now()): number {
    const used = prune(this.sent.get(chatPin) ?? [], now);
    this.sent.set(chatPin, used);
    return Math.max(0, NUDGE_LIMIT_PER_WINDOW - used.length);
  }

  label(chatPin: string, now = Date.now()): string {
    return `${this.remaining(chatPin, now)}/${NUDGE_LIMIT_PER_WINDOW}`;
  }

  trySend(chatPin: string, now = Date.now()): boolean {
    if (this.remaining(chatPin, now) <= 0) return false;
    const next = [...(this.sent.get(chatPin) ?? []), now];
    this.sent.set(chatPin, next);
    return true;
  }

  /** Drop flood nudges from a modified peer; at most 2 accepted per 24h. */
  tryAccept(chatPin: string, now = Date.now()): boolean {
    const used = prune(this.received.get(chatPin) ?? [], now);
    if (used.length >= NUDGE_LIMIT_PER_WINDOW) {
      this.received.set(chatPin, used);
      return false;
    }
    used.push(now);
    this.received.set(chatPin, used);
    return true;
  }

  purge(now = Date.now()): void {
    for (const [pin, stamps] of [...this.sent.entries()]) {
      const next = prune(stamps, now);
      if (next.length === 0) this.sent.delete(pin);
      else this.sent.set(pin, next);
    }
    for (const [pin, stamps] of [...this.received.entries()]) {
      const next = prune(stamps, now);
      if (next.length === 0) this.received.delete(pin);
      else this.received.set(pin, next);
    }
  }

  wipe(chatPin: string): void {
    this.sent.delete(chatPin);
    this.received.delete(chatPin);
  }

  snapshot(): NudgeSnapshot {
    return {
      sent: Object.fromEntries(this.sent),
      received: Object.fromEntries(this.received),
    };
  }
}
