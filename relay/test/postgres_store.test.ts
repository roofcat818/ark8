import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { POSTGRES_SCHEMA_SQL, PostgresRelayStore, pgSslConfig, type PgQueryable } from '../src/postgres_store.js';
import { openRelayStore } from '../src/open_store.js';

class MemoryPg implements PgQueryable {
  accounts = new Map<string, Record<string, unknown>>();
  envelopes = new Map<string, Record<string, unknown>>();
  invites = new Map<string, { code: string; remaining: number | null }>();
  tombstones = new Map<string, Record<string, unknown>>();
  aliases = new Map<string, Record<string, unknown>>();
  schemaReady = false;

  async query<T extends Record<string, unknown> = Record<string, unknown>>(text: string, params: unknown[] = []) {
    const sql = text.replace(/\s+/g, ' ').trim();
    if (sql.includes('CREATE TABLE IF NOT EXISTS accounts')) {
      this.schemaReady = true;
      return { rows: [] as T[], rowCount: 0, command: 'CREATE', oid: 0, fields: [] };
    }
    if (sql.startsWith('INSERT INTO invites')) {
      const code = String(params[0]);
      if (!this.invites.has(code)) this.invites.set(code, { code, remaining: params[1] as number | null });
      return { rows: [] as T[], rowCount: 1, command: 'INSERT', oid: 0, fields: [] };
    }
    if (sql.startsWith('SELECT code, remaining FROM invites')) {
      const rec = this.invites.get(String(params[0]));
      return { rows: (rec ? [rec] : []) as T[], rowCount: rec ? 1 : 0, command: 'SELECT', oid: 0, fields: [] };
    }
    if (sql.startsWith('UPDATE invites SET remaining')) {
      const rec = this.invites.get(String(params[0]));
      if (rec && rec.remaining != null && rec.remaining > 0) rec.remaining -= 1;
      return { rows: [] as T[], rowCount: 1, command: 'UPDATE', oid: 0, fields: [] };
    }
    if (sql.startsWith('INSERT INTO accounts')) {
      this.accounts.set(String(params[0]), {
        pin: params[0],
        identity_sign_pub: params[1],
        identity_dh_pub: params[2],
        signed_pre_key: JSON.parse(String(params[3])),
        one_time_pre_keys: JSON.parse(String(params[4])),
        created_at: params[5],
      });
      return { rows: [] as T[], rowCount: 1, command: 'INSERT', oid: 0, fields: [] };
    }
    if (sql.startsWith('SELECT pin, identity_sign_pub')) {
      const row = this.accounts.get(String(params[0]));
      return { rows: (row ? [row] : []) as T[], rowCount: row ? 1 : 0, command: 'SELECT', oid: 0, fields: [] };
    }
    if (sql.startsWith('DELETE FROM aliases WHERE expires_at')) {
      const now = Number(params[0]);
      for (const [pin, alias] of this.aliases) {
        if (Number(alias.expires_at) <= now) this.aliases.delete(pin);
      }
      return { rows: [] as T[], rowCount: 0, command: 'DELETE', oid: 0, fields: [] };
    }
    if (sql.startsWith('SELECT owner_pin, expires_at FROM aliases')) {
      const row = this.aliases.get(String(params[0]));
      return { rows: (row ? [row] : []) as T[], rowCount: row ? 1 : 0, command: 'SELECT', oid: 0, fields: [] };
    }
    if (sql.startsWith('DELETE FROM aliases WHERE owner_pin')) {
      for (const [pin, alias] of this.aliases) {
        if (alias.owner_pin === params[0]) this.aliases.delete(pin);
      }
      return { rows: [] as T[], rowCount: 0, command: 'DELETE', oid: 0, fields: [] };
    }
    if (sql.startsWith('DELETE FROM aliases WHERE alias_pin')) {
      this.aliases.delete(String(params[0]));
      return { rows: [] as T[], rowCount: 1, command: 'DELETE', oid: 0, fields: [] };
    }
    if (sql.startsWith('INSERT INTO aliases')) {
      this.aliases.set(String(params[0]), { alias_pin: params[0], owner_pin: params[1], expires_at: params[2] });
      return { rows: [] as T[], rowCount: 1, command: 'INSERT', oid: 0, fields: [] };
    }
    if (sql.startsWith('INSERT INTO envelopes')) {
      this.envelopes.set(String(params[0]), {
        id: params[0], dest: params[1], sender: params[2], blob: params[3], created_at: params[4],
      });
      return { rows: [] as T[], rowCount: 1, command: 'INSERT', oid: 0, fields: [] };
    }
    if (sql.startsWith('SELECT id, dest, sender, blob, created_at FROM envelopes WHERE id')) {
      const row = this.envelopes.get(String(params[0]));
      return { rows: (row ? [row] : []) as T[], rowCount: row ? 1 : 0, command: 'SELECT', oid: 0, fields: [] };
    }
    if (sql.startsWith('SELECT id, dest, sender, blob, created_at FROM envelopes WHERE dest')) {
      const rows = [...this.envelopes.values()].filter((e) => e.dest === params[0]);
      return { rows: rows as T[], rowCount: rows.length, command: 'SELECT', oid: 0, fields: [] };
    }
    if (sql.startsWith('DELETE FROM envelopes WHERE id')) {
      this.envelopes.delete(String(params[0]));
      return { rows: [] as T[], rowCount: 1, command: 'DELETE', oid: 0, fields: [] };
    }
    if (sql.includes('FROM envelopes') && sql.includes('sender = $1 AND dest = $2')) {
      const rows = [...this.envelopes.values()].filter((e) =>
        (e.sender === params[0] && e.dest === params[1]) || (e.sender === params[1] && e.dest === params[0]),
      );
      return { rows: rows as T[], rowCount: rows.length, command: 'SELECT', oid: 0, fields: [] };
    }
    if (sql.startsWith('DELETE FROM envelopes WHERE (sender')) {
      let n = 0;
      for (const [id, env] of this.envelopes) {
        if ((env.sender === params[0] && env.dest === params[1]) || (env.sender === params[1] && env.dest === params[0])) {
          this.envelopes.delete(id);
          n += 1;
        }
      }
      return { rows: [] as T[], rowCount: n, command: 'DELETE', oid: 0, fields: [] };
    }
    if (sql.startsWith('DELETE FROM envelopes WHERE $1 - created_at')) {
      const now = Number(params[0]);
      const ttl = Number(params[1]);
      let n = 0;
      for (const [id, env] of this.envelopes) {
        if (now - Number(env.created_at) >= ttl) {
          this.envelopes.delete(id);
          n += 1;
        }
      }
      return { rows: [] as T[], rowCount: n, command: 'DELETE', oid: 0, fields: [] };
    }
    if (sql.startsWith('SELECT COUNT(*)::int AS n FROM envelopes')) {
      return { rows: [{ n: this.envelopes.size }] as T[], rowCount: 1, command: 'SELECT', oid: 0, fields: [] };
    }
    if (sql.startsWith('SELECT hash, pair, deleted_by, created_at FROM tombstones')) {
      const row = this.tombstones.get(String(params[0]));
      return { rows: (row ? [row] : []) as T[], rowCount: row ? 1 : 0, command: 'SELECT', oid: 0, fields: [] };
    }
    if (sql.startsWith('INSERT INTO tombstones')) {
      this.tombstones.set(String(params[0]), {
        hash: params[0], pair: params[1], deleted_by: JSON.parse(String(params[2])), created_at: params[3],
      });
      return { rows: [] as T[], rowCount: 1, command: 'INSERT', oid: 0, fields: [] };
    }
    if (sql.startsWith('DELETE FROM tombstones WHERE hash')) {
      this.tombstones.delete(String(params[0]));
      return { rows: [] as T[], rowCount: 1, command: 'DELETE', oid: 0, fields: [] };
    }
    if (sql.startsWith('DELETE FROM tombstones WHERE $1 - created_at')) {
      return { rows: [] as T[], rowCount: 0, command: 'DELETE', oid: 0, fields: [] };
    }
    if (sql.startsWith('SELECT COUNT(*)::int AS n FROM tombstones')) {
      return { rows: [{ n: this.tombstones.size }] as T[], rowCount: 1, command: 'SELECT', oid: 0, fields: [] };
    }
    throw new Error(`unhandled sql: ${sql}`);
  }
}

describe('postgres relay store contract', () => {
  it('creates schema SQL for every persisted table', () => {
    for (const table of ['accounts', 'envelopes', 'invites', 'tombstones', 'aliases']) {
      assert.match(POSTGRES_SCHEMA_SQL, new RegExp(`CREATE TABLE IF NOT EXISTS ${table}`));
    }
  });

  it('disables SSL for local and Render internal hosts and enables TLS for external URLs', () => {
    assert.equal(pgSslConfig('postgres://u:p@localhost:5432/ark8'), false);
    assert.equal(pgSslConfig('postgres://u:p@dpg-abc123-a/ark8'), false);
    assert.equal(pgSslConfig('postgres://u:p@dpg-abc123-a.internal/ark8'), false);
    assert.deepEqual(pgSslConfig('postgres://u:p@dpg-abc123-a.oregon-postgres.render.com/ark8'), { rejectUnauthorized: false });
    assert.equal(pgSslConfig('postgres://u:p@db.example.com/ark8?sslmode=disable'), false);
    assert.deepEqual(pgSslConfig('postgres://u:p@localhost/ark8', { PGSSLMODE: 'require' }), { rejectUnauthorized: false });
  });

  it('persists accounts, aliases, and envelopes through the async store contract', async () => {
    const db = new MemoryPg();
    const store = new PostgresRelayStore(db);
    await store.ready();
    assert.equal(db.schemaReady, true);
    assert.equal(store.kind, 'postgres');

    await store.putAccount({
      pin: 'AAAA-BBBB',
      identitySignPub: 'sign',
      identityDhPub: 'dh',
      signedPreKey: { id: 1, pub: 'spk', sig: 'sig' },
      oneTimePreKeys: [{ id: 2, pub: 'otk' }],
      createdAt: Date.now(),
    });
    const account = await store.getAccount('AAAA-BBBB');
    assert.equal(account?.identitySignPub, 'sign');

    const alias = await store.putAlias('CCCC-DDDD', 'AAAA-BBBB');
    assert.equal(await store.resolvePin(alias.aliasPin), 'AAAA-BBBB');
    const bundle = await store.takeBundle('CCCC-DDDD');
    assert.equal(bundle?.pin, 'AAAA-BBBB');
    assert.equal(bundle?.oneTimePreKeys[0]?.id, 2);

    await store.putEnvelope({
      id: 'env-pg',
      to: 'AAAA-BBBB',
      from: 'EEEE-FFFF',
      blob: 'cipher',
      createdAt: Date.now(),
    });
    assert.equal((await store.getEnvelope('env-pg'))?.blob, 'cipher');
    assert.equal(await store.envelopeCount(), 1);
    await store.deleteEnvelope('env-pg');
    assert.equal(await store.envelopeCount(), 0);
  });

  it('keeps the local sqlite/file store when DATABASE_URL is unset', async () => {
    const previous = process.env.DATABASE_URL;
    delete process.env.DATABASE_URL;
    const store = await openRelayStore({ dataDir: null, ttlMs: 86_400_000 });
    assert.equal(store.kind, 'sqlite');
    await store.close();
    if (previous !== undefined) process.env.DATABASE_URL = previous;
  });
});
