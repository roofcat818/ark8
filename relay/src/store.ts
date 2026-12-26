import fs from 'node:fs';
import path from 'node:path';
import { pairHash, tombstoneHash } from '@ark8/protocol';

export const MAX_RETENTION_MS = 8 * 86_400_000;
export const TOMBSTONE_TTL_MS = 86_400_000;

export interface StoredAccount {
  pin: string;
  identitySignPub: string;
  identityDhPub: string;
  signedPreKey: { id: number; pub: string; sig: string };
  oneTimePreKeys: { id: number; pub: string }[];
  createdAt: number;
}

export interface StoredEnvelope {
  id: string;
  to: string;
  from: string;
  blob: string;
  createdAt: number;
}

export interface InviteRecord {
  code: string;
  remaining: number | null;
}

export interface Tombstone {
  hash: string;
  pair: string;
  deletedBy: string[];
  createdAt: number;
}

export interface AliasRecord {
  aliasPin: string;
  ownerPin: string;
  expiresAt: number;
}

interface DiskState {
  accounts: Record<string, StoredAccount>;
  envelopes: StoredEnvelope[];
  invites: Record<string, InviteRecord>;
  tombstones: Record<string, Tombstone>;
  aliases: Record<string, AliasRecord>;
}

export class RelayStore {
  private accounts = new Map<string, StoredAccount>();
  private envelopes = new Map<string, StoredEnvelope>();
  private invites = new Map<string, InviteRecord>();
  private tombstones = new Map<string, Tombstone>();
  private aliases = new Map<string, AliasRecord>();
  private readonly file: string | null;
  ttlMs = MAX_RETENTION_MS;

  constructor(dataDir: string | null, ttlMs = MAX_RETENTION_MS) {
    this.file = dataDir ? path.join(dataDir, 'relay-state.json') : null;
    this.ttlMs = Math.min(ttlMs, MAX_RETENTION_MS);
    if (dataDir) fs.mkdirSync(dataDir, { recursive: true });
    this.load();
    this.sweepExpired(this.ttlMs);
  }

  private load(): void {
    if (!this.file || !fs.existsSync(this.file)) return;
    const raw = JSON.parse(fs.readFileSync(this.file, 'utf8')) as DiskState;
    for (const [k, v] of Object.entries(raw.accounts ?? {})) this.accounts.set(k, v);
    for (const env of raw.envelopes ?? []) this.envelopes.set(env.id, env);
    for (const [k, v] of Object.entries(raw.invites ?? {})) this.invites.set(k, v);
    for (const [k, v] of Object.entries(raw.tombstones ?? {})) this.tombstones.set(k, v);
    for (const [k, v] of Object.entries(raw.aliases ?? {})) this.aliases.set(k, v);
  }

  persist(): void {
    if (!this.file) return;
    const state: DiskState = {
      accounts: Object.fromEntries(this.accounts),
      envelopes: [...this.envelopes.values()],
      invites: Object.fromEntries(this.invites),
      tombstones: Object.fromEntries(this.tombstones),
      aliases: Object.fromEntries(this.aliases),
    };
    const tmp = `${this.file}.tmp`;
    fs.writeFileSync(tmp, JSON.stringify(state));
    fs.renameSync(tmp, this.file);
  }

  seedInvites(codes: string[], singleUse: boolean): void {
    for (const code of codes) {
      if (!this.invites.has(code)) {
        this.invites.set(code, { code, remaining: singleUse ? 1 : null });
      }
    }
    this.persist();
  }

  consumeInvite(code: string): boolean {
    const rec = this.invites.get(code);
    if (!rec) return false;
    if (rec.remaining === null) return true;
    if (rec.remaining <= 0) return false;
    rec.remaining -= 1;
    this.persist();
    return true;
  }

  hasInvite(code: string): boolean {
    const rec = this.invites.get(code);
    if (!rec) return false;
    return rec.remaining === null || rec.remaining > 0;
  }

  putAccount(account: StoredAccount): void {
    this.accounts.set(account.pin, account);
    this.persist();
  }

  getAccount(pin: string): StoredAccount | undefined {
    return this.accounts.get(pin);
  }

  sweepAliases(now = Date.now()): void {
    let changed = false;
    for (const [pin, alias] of this.aliases) {
      if (alias.expiresAt <= now) {
        this.aliases.delete(pin);
        changed = true;
      }
    }
    if (changed) this.persist();
  }

  putAlias(aliasPin: string, ownerPin: string, ttlMs = 75_000, now = Date.now()): AliasRecord {
    this.sweepAliases(now);
    if (this.accounts.has(aliasPin)) {
      throw new Error('alias_taken');
    }
    const existing = this.aliases.get(aliasPin);
    if (existing && existing.ownerPin !== ownerPin && existing.expiresAt > now) {
      throw new Error('alias_taken');
    }
    for (const [pin, alias] of this.aliases) {
      if (alias.ownerPin === ownerPin) this.aliases.delete(pin);
    }
    const record = { aliasPin, ownerPin, expiresAt: now + ttlMs };
    this.aliases.set(aliasPin, record);
    this.persist();
    return record;
  }

  resolvePin(pin: string, now = Date.now()): string | undefined {
    if (this.accounts.has(pin)) return pin;
    const alias = this.aliases.get(pin);
    if (!alias) return undefined;
    if (alias.expiresAt <= now) {
      this.aliases.delete(pin);
      this.persist();
      return undefined;
    }
    return alias.ownerPin;
  }

  takeBundle(pin: string): StoredAccount | undefined {
    this.sweepAliases();
    const resolved = this.resolvePin(pin);
    if (!resolved) return undefined;
    const acc = this.accounts.get(resolved);
    if (!acc) return undefined;
    const oneTime = acc.oneTimePreKeys.shift();
    this.persist();
    return {
      ...acc,
      oneTimePreKeys: oneTime ? [oneTime] : [],
    };
  }

  replenishOneTime(pin: string, keys: { id: number; pub: string }[]): void {
    const acc = this.accounts.get(pin);
    if (!acc) throw new Error('unknown account');
    const seen = new Set(acc.oneTimePreKeys.map((k) => k.id));
    for (const k of keys) {
      if (!seen.has(k.id)) acc.oneTimePreKeys.push(k);
    }
    this.persist();
  }

  private expired(createdAt: number, now = Date.now()): boolean {
    return now - createdAt >= this.ttlMs;
  }

  putEnvelope(env: StoredEnvelope): void {
    this.sweepExpired(this.ttlMs);
    this.envelopes.set(env.id, env);
    this.persist();
  }

  getEnvelope(id: string, now = Date.now()): StoredEnvelope | undefined {
    const env = this.envelopes.get(id);
    if (!env) return undefined;
    if (this.expired(env.createdAt, now)) {
      this.envelopes.delete(id);
      this.persist();
      return undefined;
    }
    return env;
  }

  envelopesFor(pin: string, now = Date.now()): StoredEnvelope[] {
    this.sweepExpired(this.ttlMs, now);
    return [...this.envelopes.values()].filter((e) => e.to === pin).sort((a, b) => a.createdAt - b.createdAt);
  }

  deleteEnvelope(id: string): StoredEnvelope | undefined {
    const env = this.envelopes.get(id);
    if (env) {
      this.envelopes.delete(id);
      this.persist();
    }
    return env;
  }

  envelopesBetween(pinA: string, pinB: string): StoredEnvelope[] {
    return [...this.envelopes.values()].filter(
      (e) => (e.from === pinA && e.to === pinB) || (e.from === pinB && e.to === pinA),
    );
  }

  purgePairEnvelopes(pinA: string, pinB: string): number {
    let n = 0;
    for (const env of this.envelopesBetween(pinA, pinB)) {
      this.envelopes.delete(env.id);
      n += 1;
    }
    if (n) this.persist();
    return n;
  }

  recordChatDelete(fromPin: string, peerPin: string, now = Date.now()): { mutual: boolean; hash: string; purged: number } {
    this.sweepExpired(this.ttlMs, now);
    const hash = tombstoneHash(fromPin, peerPin);
    const pair = pairHash(fromPin, peerPin);
    const existing = this.tombstones.get(hash);
    const deletedBy = new Set(existing && now - existing.createdAt < TOMBSTONE_TTL_MS ? existing.deletedBy : []);
    deletedBy.add(fromPin);
    const tomb: Tombstone = {
      hash,
      pair,
      deletedBy: [...deletedBy],
      createdAt: existing?.createdAt ?? now,
    };
    this.tombstones.set(hash, tomb);
    const mutual = deletedBy.has(fromPin) && deletedBy.has(peerPin);
    let purged = 0;
    if (mutual) {
      purged = this.purgePairEnvelopes(fromPin, peerPin);
      this.tombstones.delete(hash);
    }
    this.persist();
    return { mutual, hash, purged };
  }

  getTombstone(fromPin: string, peerPin: string, now = Date.now()): Tombstone | undefined {
    const hash = tombstoneHash(fromPin, peerPin);
    const tomb = this.tombstones.get(hash);
    if (!tomb) return undefined;
    if (now - tomb.createdAt >= TOMBSTONE_TTL_MS) {
      this.tombstones.delete(hash);
      this.persist();
      return undefined;
    }
    return tomb;
  }

  sweepExpired(ttlMs: number, now = Date.now()): number {
    const ttl = Math.min(ttlMs, MAX_RETENTION_MS);
    let n = 0;
    this.sweepAliases(now);
    for (const env of [...this.envelopes.values()]) {
      if (now - env.createdAt >= ttl) {
        this.envelopes.delete(env.id);
        n += 1;
      }
    }
    for (const [hash, tomb] of [...this.tombstones.entries()]) {
      if (now - tomb.createdAt >= TOMBSTONE_TTL_MS) {
        this.tombstones.delete(hash);
        n += 1;
      }
    }
    if (n) this.persist();
    return n;
  }

  envelopeCount(): number {
    this.sweepExpired(this.ttlMs);
    return this.envelopes.size;
  }

  tombstoneCount(): number {
    this.sweepExpired(this.ttlMs);
    return this.tombstones.size;
  }
}
