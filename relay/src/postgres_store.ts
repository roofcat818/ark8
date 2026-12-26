import { Pool, type PoolConfig, type QueryResult, type QueryResultRow } from 'pg';
import { pairHash, tombstoneHash } from '@ark8/protocol';
import {
  MAX_RETENTION_MS,
  TOMBSTONE_TTL_MS,
  type AliasRecord,
  type InviteRecord,
  type RelayStoreApi,
  type StoredAccount,
  type StoredEnvelope,
  type StoreKind,
  type Tombstone,
} from './store.js';

export const POSTGRES_SCHEMA_SQL = `
CREATE TABLE IF NOT EXISTS accounts (
  pin TEXT PRIMARY KEY,
  identity_sign_pub TEXT NOT NULL,
  identity_dh_pub TEXT NOT NULL,
  signed_pre_key JSONB NOT NULL,
  one_time_pre_keys JSONB NOT NULL,
  created_at BIGINT NOT NULL
);
CREATE TABLE IF NOT EXISTS envelopes (
  id TEXT PRIMARY KEY,
  dest TEXT NOT NULL,
  sender TEXT NOT NULL,
  blob TEXT NOT NULL,
  created_at BIGINT NOT NULL
);
CREATE INDEX IF NOT EXISTS envelopes_dest_idx ON envelopes (dest, created_at);
CREATE INDEX IF NOT EXISTS envelopes_pair_idx ON envelopes (sender, dest);
CREATE TABLE IF NOT EXISTS invites (
  code TEXT PRIMARY KEY,
  remaining INTEGER
);
CREATE TABLE IF NOT EXISTS tombstones (
  hash TEXT PRIMARY KEY,
  pair TEXT NOT NULL,
  deleted_by JSONB NOT NULL,
  created_at BIGINT NOT NULL
);
CREATE TABLE IF NOT EXISTS aliases (
  alias_pin TEXT PRIMARY KEY,
  owner_pin TEXT NOT NULL,
  expires_at BIGINT NOT NULL
);
CREATE INDEX IF NOT EXISTS aliases_owner_idx ON aliases (owner_pin);
`;

export interface PgQueryable {
  query<T extends QueryResultRow = QueryResultRow>(text: string, params?: unknown[]): Promise<QueryResult<T>>;
  end?: () => Promise<void>;
}

export function pgSslConfig(databaseUrl: string, env: NodeJS.ProcessEnv = process.env): PoolConfig['ssl'] {
  const mode = (env.PGSSLMODE ?? env.DATABASE_SSL ?? '').trim().toLowerCase();
  if (mode === 'disable' || mode === 'false' || mode === '0') return false;
  if (mode === 'require' || mode === 'true' || mode === '1' || mode === 'verify-full' || mode === 'verify-ca') {
    return { rejectUnauthorized: false };
  }
  try {
    const parsed = new URL(databaseUrl);
    const host = parsed.hostname.toLowerCase();
    const sslmode = (parsed.searchParams.get('sslmode') ?? '').toLowerCase();
    if (sslmode === 'disable') return false;
    if (sslmode === 'require' || sslmode === 'verify-ca' || sslmode === 'verify-full') {
      return { rejectUnauthorized: false };
    }
    const local = host === 'localhost' || host === '127.0.0.1' || host === '::1';
    const internal = host.endsWith('.internal') || !host.includes('.');
    if (local || internal) return false;
    return { rejectUnauthorized: false };
  } catch {
    return { rejectUnauthorized: false };
  }
}

function asJson<T>(value: unknown, fallback: T): T {
  if (value == null) return fallback;
  if (typeof value === 'string') return JSON.parse(value) as T;
  return value as T;
}

export class PostgresRelayStore implements RelayStoreApi {
  readonly kind: StoreKind = 'postgres';
  ttlMs = MAX_RETENTION_MS;
  private readonly db: PgQueryable;
  private readonly ownsPool: boolean;

  constructor(databaseUrlOrClient: string | PgQueryable, ttlMs = MAX_RETENTION_MS, env: NodeJS.ProcessEnv = process.env) {
    this.ttlMs = Math.min(ttlMs, MAX_RETENTION_MS);
    if (typeof databaseUrlOrClient === 'string') {
      this.db = new Pool({
        connectionString: databaseUrlOrClient,
        ssl: pgSslConfig(databaseUrlOrClient, env),
        max: 8,
        idleTimeoutMillis: 30_000,
        connectionTimeoutMillis: 10_000,
      });
      this.ownsPool = true;
    } else {
      this.db = databaseUrlOrClient;
      this.ownsPool = false;
    }
  }

  async ready(): Promise<void> {
    await this.db.query(POSTGRES_SCHEMA_SQL);
    await this.sweepExpired(this.ttlMs);
  }

  async close(): Promise<void> {
    if (this.ownsPool) await this.db.end?.();
  }

  async seedInvites(codes: string[], singleUse: boolean): Promise<void> {
    for (const code of codes) {
      await this.db.query(
        `INSERT INTO invites (code, remaining) VALUES ($1, $2) ON CONFLICT (code) DO NOTHING`,
        [code, singleUse ? 1 : null],
      );
    }
  }

  async consumeInvite(code: string): Promise<boolean> {
    const rec = await this.readInvite(code);
    if (!rec) return false;
    if (rec.remaining === null) return true;
    if (rec.remaining <= 0) return false;
    await this.db.query(`UPDATE invites SET remaining = remaining - 1 WHERE code = $1 AND remaining > 0`, [code]);
    return true;
  }

  async hasInvite(code: string): Promise<boolean> {
    const rec = await this.readInvite(code);
    if (!rec) return false;
    return rec.remaining === null || rec.remaining > 0;
  }

  private async readInvite(code: string): Promise<InviteRecord | undefined> {
    const res = await this.db.query<{ code: string; remaining: number | null }>(
      `SELECT code, remaining FROM invites WHERE code = $1`,
      [code],
    );
    const row = res.rows[0];
    return row ? { code: row.code, remaining: row.remaining } : undefined;
  }

  async putAccount(account: StoredAccount): Promise<void> {
    await this.db.query(
      `INSERT INTO accounts (pin, identity_sign_pub, identity_dh_pub, signed_pre_key, one_time_pre_keys, created_at)
       VALUES ($1, $2, $3, $4::jsonb, $5::jsonb, $6)
       ON CONFLICT (pin) DO UPDATE SET
         identity_sign_pub = EXCLUDED.identity_sign_pub,
         identity_dh_pub = EXCLUDED.identity_dh_pub,
         signed_pre_key = EXCLUDED.signed_pre_key,
         one_time_pre_keys = EXCLUDED.one_time_pre_keys`,
      [
        account.pin,
        account.identitySignPub,
        account.identityDhPub,
        JSON.stringify(account.signedPreKey),
        JSON.stringify(account.oneTimePreKeys),
        account.createdAt,
      ],
    );
  }

  async getAccount(pin: string): Promise<StoredAccount | undefined> {
    const res = await this.db.query<{
      pin: string;
      identity_sign_pub: string;
      identity_dh_pub: string;
      signed_pre_key: unknown;
      one_time_pre_keys: unknown;
      created_at: string | number;
    }>(`SELECT pin, identity_sign_pub, identity_dh_pub, signed_pre_key, one_time_pre_keys, created_at FROM accounts WHERE pin = $1`, [pin]);
    const row = res.rows[0];
    if (!row) return undefined;
    return {
      pin: row.pin,
      identitySignPub: row.identity_sign_pub,
      identityDhPub: row.identity_dh_pub,
      signedPreKey: asJson(row.signed_pre_key, { id: 0, pub: '', sig: '' }),
      oneTimePreKeys: asJson(row.one_time_pre_keys, []),
      createdAt: Number(row.created_at),
    };
  }

  async sweepAliases(now = Date.now()): Promise<void> {
    await this.db.query(`DELETE FROM aliases WHERE expires_at <= $1`, [now]);
  }

  async putAlias(aliasPin: string, ownerPin: string, ttlMs = 75_000, now = Date.now()): Promise<AliasRecord> {
    await this.sweepAliases(now);
    if (await this.getAccount(aliasPin)) throw new Error('alias_taken');
    const existing = await this.db.query<{ owner_pin: string; expires_at: string | number }>(
      `SELECT owner_pin, expires_at FROM aliases WHERE alias_pin = $1`,
      [aliasPin],
    );
    const row = existing.rows[0];
    if (row && row.owner_pin !== ownerPin && Number(row.expires_at) > now) {
      throw new Error('alias_taken');
    }
    await this.db.query(`DELETE FROM aliases WHERE owner_pin = $1`, [ownerPin]);
    const record = { aliasPin, ownerPin, expiresAt: now + ttlMs };
    await this.db.query(
      `INSERT INTO aliases (alias_pin, owner_pin, expires_at) VALUES ($1, $2, $3)
       ON CONFLICT (alias_pin) DO UPDATE SET owner_pin = EXCLUDED.owner_pin, expires_at = EXCLUDED.expires_at`,
      [aliasPin, ownerPin, record.expiresAt],
    );
    return record;
  }

  async resolvePin(pin: string, now = Date.now()): Promise<string | undefined> {
    if (await this.getAccount(pin)) return pin;
    const res = await this.db.query<{ owner_pin: string; expires_at: string | number }>(
      `SELECT owner_pin, expires_at FROM aliases WHERE alias_pin = $1`,
      [pin],
    );
    const alias = res.rows[0];
    if (!alias) return undefined;
    if (Number(alias.expires_at) <= now) {
      await this.db.query(`DELETE FROM aliases WHERE alias_pin = $1`, [pin]);
      return undefined;
    }
    return alias.owner_pin;
  }

  async takeBundle(pin: string): Promise<StoredAccount | undefined> {
    await this.sweepAliases();
    const resolved = await this.resolvePin(pin);
    if (!resolved) return undefined;
    const acc = await this.getAccount(resolved);
    if (!acc) return undefined;
    const oneTime = acc.oneTimePreKeys.shift();
    await this.putAccount(acc);
    return { ...acc, oneTimePreKeys: oneTime ? [oneTime] : [] };
  }

  async replenishOneTime(pin: string, keys: { id: number; pub: string }[]): Promise<void> {
    const acc = await this.getAccount(pin);
    if (!acc) throw new Error('unknown account');
    const seen = new Set(acc.oneTimePreKeys.map((k) => k.id));
    for (const k of keys) {
      if (!seen.has(k.id)) acc.oneTimePreKeys.push(k);
    }
    await this.putAccount(acc);
  }

  async putEnvelope(env: StoredEnvelope): Promise<void> {
    await this.sweepExpired(this.ttlMs);
    await this.db.query(
      `INSERT INTO envelopes (id, dest, sender, blob, created_at) VALUES ($1, $2, $3, $4, $5)
       ON CONFLICT (id) DO UPDATE SET dest = EXCLUDED.dest, sender = EXCLUDED.sender, blob = EXCLUDED.blob, created_at = EXCLUDED.created_at`,
      [env.id, env.to, env.from, env.blob, env.createdAt],
    );
  }

  async getEnvelope(id: string, now = Date.now()): Promise<StoredEnvelope | undefined> {
    const res = await this.db.query<{ id: string; dest: string; sender: string; blob: string; created_at: string | number }>(
      `SELECT id, dest, sender, blob, created_at FROM envelopes WHERE id = $1`,
      [id],
    );
    const row = res.rows[0];
    if (!row) return undefined;
    const env = this.rowToEnvelope(row);
    if (now - env.createdAt >= this.ttlMs) {
      await this.deleteEnvelope(id);
      return undefined;
    }
    return env;
  }

  async envelopesFor(pin: string, now = Date.now()): Promise<StoredEnvelope[]> {
    await this.sweepExpired(this.ttlMs, now);
    const res = await this.db.query<{ id: string; dest: string; sender: string; blob: string; created_at: string | number }>(
      `SELECT id, dest, sender, blob, created_at FROM envelopes WHERE dest = $1 ORDER BY created_at ASC`,
      [pin],
    );
    return res.rows.map((row) => this.rowToEnvelope(row));
  }

  async deleteEnvelope(id: string): Promise<StoredEnvelope | undefined> {
    const env = await this.getEnvelope(id);
    await this.db.query(`DELETE FROM envelopes WHERE id = $1`, [id]);
    return env;
  }

  async envelopesBetween(pinA: string, pinB: string): Promise<StoredEnvelope[]> {
    const res = await this.db.query<{ id: string; dest: string; sender: string; blob: string; created_at: string | number }>(
      `SELECT id, dest, sender, blob, created_at FROM envelopes
       WHERE (sender = $1 AND dest = $2) OR (sender = $2 AND dest = $1)`,
      [pinA, pinB],
    );
    return res.rows.map((row) => this.rowToEnvelope(row));
  }

  async purgePairEnvelopes(pinA: string, pinB: string): Promise<number> {
    const res = await this.db.query(
      `DELETE FROM envelopes WHERE (sender = $1 AND dest = $2) OR (sender = $2 AND dest = $1)`,
      [pinA, pinB],
    );
    return res.rowCount ?? 0;
  }

  async recordChatDelete(fromPin: string, peerPin: string, now = Date.now()): Promise<{ mutual: boolean; hash: string; purged: number }> {
    await this.sweepExpired(this.ttlMs, now);
    const hash = tombstoneHash(fromPin, peerPin);
    const pair = pairHash(fromPin, peerPin);
    const existing = await this.readTombstone(hash, now);
    const deletedBy = new Set(existing?.deletedBy ?? []);
    deletedBy.add(fromPin);
    const tomb: Tombstone = {
      hash,
      pair,
      deletedBy: [...deletedBy],
      createdAt: existing?.createdAt ?? now,
    };
    const mutual = deletedBy.has(fromPin) && deletedBy.has(peerPin);
    let purged = 0;
    if (mutual) {
      purged = await this.purgePairEnvelopes(fromPin, peerPin);
      await this.db.query(`DELETE FROM tombstones WHERE hash = $1`, [hash]);
    } else {
      await this.db.query(
        `INSERT INTO tombstones (hash, pair, deleted_by, created_at) VALUES ($1, $2, $3::jsonb, $4)
         ON CONFLICT (hash) DO UPDATE SET deleted_by = EXCLUDED.deleted_by`,
        [hash, pair, JSON.stringify(tomb.deletedBy), tomb.createdAt],
      );
    }
    return { mutual, hash, purged };
  }

  async getTombstone(fromPin: string, peerPin: string, now = Date.now()): Promise<Tombstone | undefined> {
    return this.readTombstone(tombstoneHash(fromPin, peerPin), now);
  }

  private async readTombstone(hash: string, now: number): Promise<Tombstone | undefined> {
    const res = await this.db.query<{ hash: string; pair: string; deleted_by: unknown; created_at: string | number }>(
      `SELECT hash, pair, deleted_by, created_at FROM tombstones WHERE hash = $1`,
      [hash],
    );
    const row = res.rows[0];
    if (!row) return undefined;
    const createdAt = Number(row.created_at);
    if (now - createdAt >= TOMBSTONE_TTL_MS) {
      await this.db.query(`DELETE FROM tombstones WHERE hash = $1`, [hash]);
      return undefined;
    }
    return { hash: row.hash, pair: row.pair, deletedBy: asJson(row.deleted_by, []), createdAt };
  }

  async sweepExpired(ttlMs: number, now = Date.now()): Promise<number> {
    const ttl = Math.min(ttlMs, MAX_RETENTION_MS);
    await this.sweepAliases(now);
    const envelopes = await this.db.query(`DELETE FROM envelopes WHERE $1 - created_at >= $2`, [now, ttl]);
    const tombs = await this.db.query(`DELETE FROM tombstones WHERE $1 - created_at >= $2`, [now, TOMBSTONE_TTL_MS]);
    return (envelopes.rowCount ?? 0) + (tombs.rowCount ?? 0);
  }

  async envelopeCount(): Promise<number> {
    await this.sweepExpired(this.ttlMs);
    const res = await this.db.query<{ n: string | number }>(`SELECT COUNT(*)::int AS n FROM envelopes`);
    return Number(res.rows[0]?.n ?? 0);
  }

  async tombstoneCount(): Promise<number> {
    await this.sweepExpired(this.ttlMs);
    const res = await this.db.query<{ n: string | number }>(`SELECT COUNT(*)::int AS n FROM tombstones`);
    return Number(res.rows[0]?.n ?? 0);
  }

  private rowToEnvelope(row: { id: string; dest: string; sender: string; blob: string; created_at: string | number }): StoredEnvelope {
    return {
      id: row.id,
      to: row.dest,
      from: row.sender,
      blob: row.blob,
      createdAt: Number(row.created_at),
    };
  }
}
