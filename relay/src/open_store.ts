import { PostgresRelayStore } from './postgres_store.js';
import { RelayStore, type RelayStoreApi } from './store.js';

export async function openRelayStore(opts: {
  dataDir: string | null;
  ttlMs: number;
  databaseUrl?: string;
}): Promise<RelayStoreApi> {
  const url = (opts.databaseUrl ?? process.env.DATABASE_URL ?? '').trim();
  if (url) {
    const store = new PostgresRelayStore(url, opts.ttlMs);
    await store.ready();
    return store;
  }
  const store = new RelayStore(opts.dataDir, opts.ttlMs);
  await store.ready();
  return store;
}
