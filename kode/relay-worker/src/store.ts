import {
  HANDSHAKE_TTL_MS,
  INVITE_TTL_MS,
  MAX_ENVELOPE_TTL_MS,
  MAX_INVITES,
  MAX_QUEUE_PER_MAILBOX,
} from "./constants";

export interface Clock {
  now(): number;
}

export const systemClock: Clock = { now: () => Date.now() };

export interface StoredEnvelope {
  id: string;
  mailbox: string;
  blob: Uint8Array;
  storedAt: number;
  expiresAt: number;
  soft?: boolean;
}

export interface InviteRecord {
  slot: string;
  blob: Uint8Array;
  storedAt: number;
  expiresAt: number;
}

export interface HandshakeRecord {
  slot: string;
  hostCard: Uint8Array;
  guestCard: Uint8Array | null;
  storedAt: number;
  expiresAt: number;
}

/** Strictly RAM-only store. No Durable Object storage writes of message data. */
export class RamStore {
  private readonly queues = new Map<string, StoredEnvelope[]>();
  private readonly invites = new Map<string, InviteRecord>();
  private readonly handshakes = new Map<string, HandshakeRecord>();
  diskWrites = 0;

  constructor(private readonly clock: Clock = systemClock) {}

  putEnvelope(mailbox: string, id: string, blob: Uint8Array, soft = false): StoredEnvelope | null {
    return this.putEnvelopeDetailed(mailbox, id, blob, soft)?.stored ?? null;
  }

  /** Keeps user mail. When full, drops the oldest low-value envelope first and never silently drops a real message. */
  putEnvelopeDetailed(
    mailbox: string,
    id: string,
    blob: Uint8Array,
    soft = false,
  ): { stored: StoredEnvelope; evicted: StoredEnvelope | null; droppedIncoming: boolean } | null {
    this.sweep();
    const queue = this.queues.get(mailbox) ?? [];
    const existing = queue.find((e) => e.id === id);
    if (existing) return { stored: existing, evicted: null, droppedIncoming: false };
    let evicted: StoredEnvelope | null = null;
    if (queue.length >= MAX_QUEUE_PER_MAILBOX) {
      const softIndex = queue.findIndex((item) => item.soft);
      if (softIndex >= 0) {
        evicted = queue.splice(softIndex, 1)[0] ?? null;
      } else if (soft) {
        const now = this.clock.now();
        return {
          stored: { id, mailbox, blob: blob.slice(), storedAt: now, expiresAt: now + MAX_ENVELOPE_TTL_MS, soft: true },
          evicted: null,
          droppedIncoming: true,
        };
      } else {
        return null;
      }
    }
    const now = this.clock.now();
    const env: StoredEnvelope = {
      id,
      mailbox,
      blob: blob.slice(),
      storedAt: now,
      expiresAt: now + MAX_ENVELOPE_TTL_MS,
      soft,
    };
    queue.push(env);
    this.queues.set(mailbox, queue);
    return { stored: env, evicted, droppedIncoming: false };
  }

  list(mailbox: string, limit?: number): StoredEnvelope[] {
    this.sweep();
    const queue = this.queues.get(mailbox) ?? [];
    if (limit == null || limit >= queue.length) return [...queue];
    return queue.slice(0, Math.max(0, limit));
  }

  ack(mailbox: string, id: string): boolean {
    const queue = this.queues.get(mailbox);
    if (!queue) return false;
    const next = queue.filter((e) => e.id !== id);
    const removed = next.length !== queue.length;
    if (next.length === 0) this.queues.delete(mailbox);
    else this.queues.set(mailbox, next);
    return removed;
  }

  putInvite(slot: string, blob: Uint8Array): boolean {
    this.sweep();
    if (this.invites.size >= MAX_INVITES) return false;
    if (this.invites.has(slot)) return false;
    const now = this.clock.now();
    this.invites.set(slot, {
      slot,
      blob: blob.slice(),
      storedAt: now,
      expiresAt: now + INVITE_TTL_MS,
    });
    return true;
  }

  takeInvite(slot: string): Uint8Array | null {
    this.sweep();
    const rec = this.invites.get(slot);
    if (!rec) return null;
    this.invites.delete(slot);
    if (rec.expiresAt <= this.clock.now()) return null;
    return rec.blob.slice();
  }

  restoreInvite(rec: InviteRecord): void {
    if (rec.expiresAt <= this.clock.now()) return;
    this.invites.set(rec.slot, {
      slot: rec.slot,
      blob: rec.blob.slice(),
      storedAt: rec.storedAt,
      expiresAt: rec.expiresAt,
    });
  }

  inviteRecord(slot: string): InviteRecord | null {
    const rec = this.invites.get(slot);
    return rec ? { ...rec, blob: rec.blob.slice() } : null;
  }

  listInvites(): InviteRecord[] {
    return [...this.invites.values()].map((rec) => ({ ...rec, blob: rec.blob.slice() }));
  }

  createHandshake(slot: string, hostCard: Uint8Array): boolean {
    this.sweep();
    if (this.handshakes.has(slot)) return false;
    const now = this.clock.now();
    this.handshakes.set(slot, {
      slot,
      hostCard: hostCard.slice(),
      guestCard: null,
      storedAt: now,
      expiresAt: now + HANDSHAKE_TTL_MS,
    });
    return true;
  }

  claimHandshake(slot: string, guestCard: Uint8Array): Uint8Array | null {
    this.sweep();
    const rec = this.handshakes.get(slot);
    if (!rec || rec.guestCard) return null;
    rec.guestCard = guestCard.slice();
    return rec.hostCard.slice();
  }

  pollHandshake(slot: string): Uint8Array | null {
    this.sweep();
    const rec = this.handshakes.get(slot);
    if (!rec?.guestCard) return null;
    const guest = rec.guestCard.slice();
    this.handshakes.delete(slot);
    return guest;
  }

  restoreHandshake(rec: HandshakeRecord): void {
    if (rec.expiresAt <= this.clock.now()) return;
    this.handshakes.set(rec.slot, {
      slot: rec.slot,
      hostCard: rec.hostCard.slice(),
      guestCard: rec.guestCard ? rec.guestCard.slice() : null,
      storedAt: rec.storedAt,
      expiresAt: rec.expiresAt,
    });
  }

  handshakeRecord(slot: string): HandshakeRecord | null {
    const rec = this.handshakes.get(slot);
    if (!rec) return null;
    return {
      slot: rec.slot,
      hostCard: rec.hostCard.slice(),
      guestCard: rec.guestCard ? rec.guestCard.slice() : null,
      storedAt: rec.storedAt,
      expiresAt: rec.expiresAt,
    };
  }

  listHandshakes(): HandshakeRecord[] {
    return [...this.handshakes.values()].map((rec) => ({
      slot: rec.slot,
      hostCard: rec.hostCard.slice(),
      guestCard: rec.guestCard ? rec.guestCard.slice() : null,
      storedAt: rec.storedAt,
      expiresAt: rec.expiresAt,
    }));
  }

  nextExpiryAt(): number | null {
    let next: number | null = null;
    const consider = (value: number) => {
      if (next == null || value < next) next = value;
    };
    for (const queue of this.queues.values()) {
      for (const env of queue) consider(env.expiresAt);
    }
    for (const rec of this.invites.values()) consider(rec.expiresAt);
    for (const rec of this.handshakes.values()) consider(rec.expiresAt);
    return next;
  }

  purgeInbox(mailbox: string): number {
    const queue = this.queues.get(mailbox) ?? [];
    this.queues.delete(mailbox);
    return queue.length;
  }

  mailboxIds(): string[] {
    return [...this.queues.keys()];
  }

  clearPairing(): void {
    this.invites.clear();
    this.handshakes.clear();
  }

  handshakeCount(): number {
    this.sweep();
    return this.handshakes.size;
  }

  sweep(): { envelopes: number; invites: number } {
    const now = this.clock.now();
    let envelopes = 0;
    let invites = 0;
    for (const [mailbox, queue] of this.queues) {
      const kept = queue.filter((e) => e.expiresAt > now);
      envelopes += queue.length - kept.length;
      if (kept.length === 0) this.queues.delete(mailbox);
      else this.queues.set(mailbox, kept);
    }
    for (const [slot, rec] of this.invites) {
      if (rec.expiresAt <= now) {
        this.invites.delete(slot);
        invites += 1;
      }
    }
    for (const [slot, rec] of this.handshakes) {
      if (rec.expiresAt <= now) this.handshakes.delete(slot);
    }
    return { envelopes, invites };
  }

  stats(): { mailboxes: number; envelopes: number; invites: number; handshakes: number } {
    let envelopes = 0;
    for (const q of this.queues.values()) envelopes += q.length;
    return {
      mailboxes: this.queues.size,
      envelopes,
      invites: this.invites.size,
      handshakes: this.handshakes.size,
    };
  }

  inspectKeys(): { mailboxes: string[]; inviteSlots: string[] } {
    return {
      mailboxes: [...this.queues.keys()],
      inviteSlots: [...this.invites.keys()],
    };
  }

  hasState(): boolean {
    return this.queues.size > 0 || this.invites.size > 0 || this.handshakes.size > 0;
  }
}
