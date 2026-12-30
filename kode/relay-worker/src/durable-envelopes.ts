import { MAX_ENVELOPE_TTL_MS } from "./constants";
import type { StoredEnvelope } from "./store";

export interface EnvelopeDisk {
  get(key: string): Promise<DurableEnvelopeRecord | undefined>;
  put(key: string, value: DurableEnvelopeRecord): Promise<void>;
  delete(key: string): Promise<void>;
  list(prefix: string): Promise<Map<string, DurableEnvelopeRecord>>;
}

export interface DurableEnvelopeRecord {
  mailbox: string;
  id: string;
  blob: Uint8Array;
  storedAt: number;
  expiresAt: number;
  soft?: boolean;
}

const PREFIX = "env:";

export function envelopeKey(mailbox: string, id: string): string {
  return `${PREFIX}${mailbox}:${id}`;
}

/** Ciphertext-only Durable Object persistence. No plaintext, 24h TTL. */
export class DurableEnvelopeStore {
  constructor(private readonly disk: EnvelopeDisk) {}

  async save(env: StoredEnvelope): Promise<void> {
    await this.disk.put(envelopeKey(env.mailbox, env.id), {
      mailbox: env.mailbox,
      id: env.id,
      blob: env.blob.slice(),
      storedAt: env.storedAt,
      expiresAt: env.expiresAt,
      soft: env.soft === true,
    });
  }

  async remove(mailbox: string, id: string): Promise<void> {
    await this.disk.delete(envelopeKey(mailbox, id));
  }

  async removeExcept(keepMailbox: string): Promise<number> {
    const rows = await this.disk.list(PREFIX);
    let removed = 0;
    for (const [key, row] of rows) {
      if (row?.mailbox === keepMailbox) continue;
      await this.disk.delete(key);
      removed += 1;
    }
    return removed;
  }

  async load(now = Date.now()): Promise<StoredEnvelope[]> {
    const rows = await this.disk.list(PREFIX);
    const kept: StoredEnvelope[] = [];
    for (const [key, row] of rows) {
      if (!row || row.expiresAt <= now || now - row.storedAt > MAX_ENVELOPE_TTL_MS) {
        await this.disk.delete(key);
        continue;
      }
      const blob = row.blob instanceof Uint8Array ? row.blob : null;
      if (!blob) {
        await this.disk.delete(key);
        continue;
      }
      kept.push({
        id: row.id,
        mailbox: row.mailbox,
        blob: blob.slice(),
        storedAt: row.storedAt,
        expiresAt: row.expiresAt,
        soft: row.soft === true,
      });
    }
    return kept;
  }
}

export function storageDisk(storage: DurableObjectStorage): EnvelopeDisk {
  return {
    get: (key) => storage.get<DurableEnvelopeRecord>(key),
    put: (key, value) => storage.put(key, value),
    delete: async (key) => {
      await storage.delete(key);
    },
    list: async (prefix) => {
      const listed = await storage.list<DurableEnvelopeRecord>({ prefix });
      return listed;
    },
  };
}
