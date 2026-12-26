/** Testing window: nudges are unlimited on both sender and receiver. */
export const NUDGE_LIMIT_PER_WINDOW = Number.POSITIVE_INFINITY;
export const NUDGE_WINDOW_MS = 86_400_000;
export const NUDGE_UNLIMITED = true;

export interface NudgeSnapshot {
  sent: Record<string, number[]>;
  received: Record<string, number[]>;
}

export class NudgeLedger {
  sent = new Map<string, number[]>();
  received = new Map<string, number[]>();

  remaining(_chatPin: string, _now = Date.now()): number {
    return Number.POSITIVE_INFINITY;
  }

  label(_chatPin: string, _now = Date.now()): string {
    return '∞';
  }

  trySend(chatPin: string, now = Date.now()): boolean {
    const next = [...(this.sent.get(chatPin) ?? []), now];
    this.sent.set(chatPin, next);
    return true;
  }

  tryAccept(chatPin: string, now = Date.now()): boolean {
    const next = [...(this.received.get(chatPin) ?? []), now];
    this.received.set(chatPin, next);
    return true;
  }

  purge(_now = Date.now()): void {
    this.sent.clear();
    this.received.clear();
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
