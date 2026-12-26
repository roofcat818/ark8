import fs from 'node:fs';
import path from 'node:path';
import { pairHash, tombstoneHash } from '@ark8/protocol';

export const MAX_RETENTION_MS = 8 * 86_400_000;
export const TOMBSTONE_TTL_MS = 86_400_000;

export type StoreKind = 'postgres' | 'sqlite';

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

export interface RelayStoreApi {
  readonly kind: StoreKind;
  ttlMs: number;
  ready(): Promise<void>;
  close(): Promise<void>;
  seedInvites(codes: string[], singleUse: boolean): Promise<void>;
  consumeInvite(code: string): Promise<boolean>;
  hasInvite(code: string): Promise<boolean>;
  putAccount(account: StoredAccount): Promise<void>;
  getAccount(pin: string): Promise<StoredAccount | undefined>;
  sweepAliases(now?: number): Promise<void>;
  putAlias(aliasPin: string, ownerPin: string, ttlMs?: number, now?: number): Promise<AliasRecord>;
  resolvePin(pin: string, now?: number): Promise<string | undefined>;
  takeBundle(pin: string): Promise<StoredAccount | undefined>;
  replenishOneTime(pin: string, keys: { id: number; pub: string }[]): Promise<void>;
  putEnvelope(env: StoredEnvelope): Promise<void>;
  getEnvelope(id: string, now?: number): Promise<StoredEnvelope | undefined>;
  envelopesFor(pin: string, now?: number): Promise<StoredEnvelope[]>;
  deleteEnvelope(id: string): Promise<StoredEnvelope | undefined>;
  envelopesBetween(pinA: string, pinB: string): Promise<StoredEnvelope[]>;
  purgePairEnvelopes(pinA: string, pinB: string): Promise<number>;
  recordChatDelete(fromPin: string, peerPin: string, now?: number): Promise<{ mutual: boolean; hash: string; purged: number }>;
  getTombstone(fromPin: string, peerPin: string, now?: number): Promise<Tombstone | undefined>;
  sweepExpired(ttlMs: number, now?: number): Promise<number>;
  envelopeCount(): Promise<number>;
  tombstoneCount(): Promise<number>;
}

interface DiskState {
  accounts: Record<string, StoredAccount>;
  envelopes: StoredEnvelope[];
  invites: Record<string, InviteRecord>;
  tombstones: Record<string, Tombstone>;
  aliases: Record<string, AliasRecord>;
}

export class RelayStore implements RelayStoreApi {
  readonly kind: StoreKind = 'sqlite';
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
    this.sweepExpiredSync(this.ttlMs);
  }

  async ready(): Promise<void> {}

  async close(): Promise<void> {
    this.persist();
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

  async seedInvites(codes: string[], singleUse: boolean): Promise<void> {
    for (const code of codes) {
      if (!this.invites.has(code)) {
        this.invites.set(code, { code, remaining: singleUse ? 1 : null });
      }
    }
    this.persist();
  }

  async consumeInvite(code: string): Promise<boolean> {
    const rec = this.invites.get(code);
    if (!rec) return false;
    if (rec.remaining === null) return true;
    if (rec.remaining <= 0) return false;
    rec.remaining -= 1;
    this.persist();
    return true;
  }

  async hasInvite(code: string): Promise<boolean> {
    const rec = this.invites.get(code);
    if (!rec) return false;
    return rec.remaining === null || rec.remaining > 0;
  }

  async putAccount(account: StoredAccount): Promise<void> {
    this.accounts.set(account.pin, account);
    this.persist();
  }

  async getAccount(pin: string): Promise<StoredAccount | undefined> {
    return this.accounts.get(pin);
  }

  async sweepAliases(now = Date.now()): Promise<void> {
    this.sweepAliasesSync(now);
  }

  private sweepAliasesSync(now = Date.now()): void {
    let changed = false;
    for (const [pin, alias] of this.aliases) {
      if (alias.expiresAt <= now) {
        this.aliases.delete(pin);
        changed = true;
      }
    }
    if (changed) this.persist();
  }

  async putAlias(aliasPin: string, ownerPin: string, ttlMs = 75_000, now = Date.now()): Promise<AliasRecord> {
    this.sweepAliasesSync(now);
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

  async resolvePin(pin: string, now = Date.now()): Promise<string | undefined> {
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

  async takeBundle(pin: string): Promise<StoredAccount | undefined> {
    this.sweepAliasesSync();
    const resolved = await this.resolvePin(pin);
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

  async replenishOneTime(pin: string, keys: { id: number; pub: string }[]): Promise<void> {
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

  async putEnvelope(env: StoredEnvelope): Promise<void> {
    this.sweepExpiredSync(this.ttlMs);
    this.envelopes.set(env.id, env);
    this.persist();
  }

  async getEnvelope(id: string, now = Date.now()): Promise<StoredEnvelope | undefined> {
    const env = this.envelopes.get(id);
    if (!env) return undefined;
    if (this.expired(env.createdAt, now)) {
      this.envelopes.delete(id);
      this.persist();
      return undefined;
    }
    return env;
  }

  async envelopesFor(pin: string, now = Date.now()): Promise<StoredEnvelope[]> {
    this.sweepExpiredSync(this.ttlMs, now);
    return [...this.envelopes.values()].filter((e) => e.to === pin).sort((a, b) => a.createdAt - b.createdAt);
  }

  async deleteEnvelope(id: string): Promise<StoredEnvelope | undefined> {
    const env = this.envelopes.get(id);
    if (env) {
      this.envelopes.delete(id);
      this.persist();
    }
    return env;
  }

  async envelopesBetween(pinA: string, pinB: string): Promise<StoredEnvelope[]> {
    return [...this.envelopes.values()].filter(
      (e) => (e.from === pinA && e.to === pinB) || (e.from === pinB && e.to === pinA),
    );
  }

  async purgePairEnvelopes(pinA: string, pinB: string): Promise<number> {
    let n = 0;
    for (const env of await this.envelopesBetween(pinA, pinB)) {
      this.envelopes.delete(env.id);
      n += 1;
    }
    if (n) this.persist();
    return n;
  }

  async recordChatDelete(fromPin: string, peerPin: string, now = Date.now()): Promise<{ mutual: boolean; hash: string; purged: number }> {
    this.sweepExpiredSync(this.ttlMs, now);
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
      purged = await this.purgePairEnvelopes(fromPin, peerPin);
      this.tombstones.delete(hash);
    }
    this.persist();
    return { mutual, hash, purged };
  }

  async getTombstone(fromPin: string, peerPin: string, now = Date.now()): Promise<Tombstone | undefined> {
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

  async sweepExpired(ttlMs: number, now = Date.now()): Promise<number> {
    return this.sweepExpiredSync(ttlMs, now);
  }

  private sweepExpiredSync(ttlMs: number, now = Date.now()): number {
    const ttl = Math.min(ttlMs, MAX_RETENTION_MS);
    let n = 0;
    this.sweepAliasesSync(now);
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

  async envelopeCount(): Promise<number> {
    this.sweepExpiredSync(this.ttlMs);
    return this.envelopes.size;
  }

  async tombstoneCount(): Promise<number> {
    this.sweepExpiredSync(this.ttlMs);
    return this.tombstones.size;
  }
}
