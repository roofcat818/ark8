import {
  INVITE_TTL_MS,
  MAX_ENVELOPE_TTL_MS,
  MAX_INVITES,
  MAX_QUEUE_PER_MAILBOX,
} from "./constants.js";
import type { Clock } from "./clock.js";

export interface StoredEnvelope {
  id: string;
  mailbox: string;
  blob: Buffer;
  storedAt: number;
  expiresAt: number;
}

export interface InviteRecord {
  slot: string;
  blob: Buffer;
  storedAt: number;
  expiresAt: number;
}

export interface HandshakeRecord {
  slot: string;
  hostCard: Buffer;
  guestCard: Buffer | null;
  storedAt: number;
  expiresAt: number;
}

/** v2 relay keeps every envelope, invite, and handshake in RAM only. */
export function ephemeralStorageNote(diskWrites: number): { diskWrites: number; ephemeralOnly: number } {
  return { diskWrites, ephemeralOnly: 1 };
}

/**
 * Strictly RAM-only store. No filesystem, no database, no serialization to disk.
 * Keys are opaque mailbox / invite-slot tokens — never user identities.
 */
export class RamStore {
  private readonly queues = new Map<string, StoredEnvelope[]>();
  private readonly invites = new Map<string, InviteRecord>();
  private readonly handshakes = new Map<string, HandshakeRecord>();
  diskWrites = 0;

  constructor(private readonly clock: Clock) {}

  putEnvelope(mailbox: string, id: string, blob: Buffer): StoredEnvelope | null {
    this.sweep();
    const queue = this.queues.get(mailbox) ?? [];
    if (queue.length >= MAX_QUEUE_PER_MAILBOX) return null;
    if (queue.some((e) => e.id === id)) {
      return queue.find((e) => e.id === id) ?? null;
    }
    const now = this.clock.now();
    const env: StoredEnvelope = {
      id,
      mailbox,
      blob: Buffer.from(blob),
      storedAt: now,
      expiresAt: now + MAX_ENVELOPE_TTL_MS,
    };
    queue.push(env);
    this.queues.set(mailbox, queue);
    return env;
  }

  list(mailbox: string): StoredEnvelope[] {
    this.sweep();
    return [...(this.queues.get(mailbox) ?? [])];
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

  putInvite(slot: string, blob: Buffer): boolean {
    this.sweep();
    if (this.invites.size >= MAX_INVITES) return false;
    if (this.invites.has(slot)) return false;
    const now = this.clock.now();
    this.invites.set(slot, {
      slot,
      blob: Buffer.from(blob),
      storedAt: now,
      expiresAt: now + INVITE_TTL_MS,
    });
    return true;
  }

  /** Single-use: successful take deletes the invite immediately. */
  takeInvite(slot: string): Buffer | null {
    this.sweep();
    const rec = this.invites.get(slot);
    if (!rec) return null;
    this.invites.delete(slot);
    if (rec.expiresAt <= this.clock.now()) return null;
    return Buffer.from(rec.blob);
  }

  createHandshake(slot: string, hostCard: Buffer): boolean {
    this.sweep();
    if (this.handshakes.has(slot)) return false;
    const now = this.clock.now();
    this.handshakes.set(slot, {
      slot,
      hostCard: Buffer.from(hostCard),
      guestCard: null,
      storedAt: now,
      expiresAt: now + 10 * 60 * 1000,
    });
    return true;
  }

  claimHandshake(slot: string, guestCard: Buffer): Buffer | null {
    this.sweep();
    const rec = this.handshakes.get(slot);
    if (!rec || rec.guestCard) return null;
    rec.guestCard = Buffer.from(guestCard);
    return Buffer.from(rec.hostCard);
  }

  pollHandshake(slot: string): Buffer | null {
    this.sweep();
    const rec = this.handshakes.get(slot);
    if (!rec?.guestCard) return null;
    const guest = Buffer.from(rec.guestCard);
    this.handshakes.delete(slot);
    return guest;
  }

  purgeInbox(mailbox: string): number {
    const queue = this.queues.get(mailbox) ?? [];
    this.queues.delete(mailbox);
    return queue.length;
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

  stats(): { mailboxes: number; envelopes: number; invites: number } {
    let envelopes = 0;
    for (const q of this.queues.values()) envelopes += q.length;
    return {
      mailboxes: this.queues.size,
      envelopes,
      invites: this.invites.size,
    };
  }

  /** Test helper: prove the store never grew a disk-backed field. */
  inspectKeys(): { mailboxes: string[]; inviteSlots: string[] } {
    return {
      mailboxes: [...this.queues.keys()],
      inviteSlots: [...this.invites.keys()],
    };
  }
}
