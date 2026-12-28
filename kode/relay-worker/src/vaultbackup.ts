import type { Env } from "./env";

export const MAX_VAULT_BACKUP_BYTES = 4 * 1024 * 1024;
const MIN_VAULT_BACKUP_BYTES = 48;
const IDENTITY_RE = /^[0-9a-f]{64}$/;

export type VaultBackupMode = "pw" | "id";

export function vaultBackupKey(identity: string): string {
  return `vault/${identity}`;
}

export function decodeBackupBlob(b64: string): Uint8Array | null {
  if (!b64 || b64.length > Math.ceil((MAX_VAULT_BACKUP_BYTES * 4) / 3) + 16) return null;
  try {
    const raw = atob(b64);
    if (raw.length < MIN_VAULT_BACKUP_BYTES || raw.length > MAX_VAULT_BACKUP_BYTES) return null;
    const bytes = new Uint8Array(raw.length);
    for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
    return bytes;
  } catch {
    return null;
  }
}

export function encodeBackupBlob(bytes: Uint8Array): string {
  const chunk = 8192;
  const parts: string[] = [];
  for (let i = 0; i < bytes.length; i += chunk) {
    const slice = bytes.subarray(i, Math.min(i + chunk, bytes.length));
    parts.push(String.fromCharCode(...slice));
  }
  return btoa(parts.join(""));
}

export function normalizeBackupMode(raw: unknown): VaultBackupMode {
  return raw === "id" ? "id" : "pw";
}

export async function putVaultBackup(
  env: Env,
  identity: string,
  blobB64: string,
  options: { expectedRev?: number; force?: boolean; mode?: unknown } = {},
): Promise<
  | { ok: true; rev: number; updatedAt: number; mode: VaultBackupMode }
  | { ok: false; status: number; c: string; rev?: number; updatedAt?: number }
> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "backup_unavailable" };
  const id = identity.toLowerCase();
  if (!IDENTITY_RE.test(id)) return { ok: false, status: 400, c: "bad_backup" };
  const bytes = decodeBackupBlob(blobB64);
  if (!bytes) return { ok: false, status: 400, c: "bad_backup" };

  const key = vaultBackupKey(id);
  const existing = await env.FEED_BUCKET.head(key);
  const currentRev = Number(existing?.customMetadata?.rev ?? "0") || 0;
  const currentUpdatedAt = Number(existing?.customMetadata?.updatedAt ?? "0") || 0;

  if (
    typeof options.expectedRev === "number" &&
    Number.isFinite(options.expectedRev) &&
    options.expectedRev < currentRev &&
    !options.force
  ) {
    return {
      ok: false,
      status: 409,
      c: "backup_conflict",
      rev: currentRev,
      updatedAt: currentUpdatedAt,
    };
  }

  const nextRev = currentRev + 1;
  const updatedAt = Date.now();
  const mode = normalizeBackupMode(options.mode);
  await env.FEED_BUCKET.put(key, bytes, {
    customMetadata: {
      author: id,
      kind: "vault_backup",
      rev: String(nextRev),
      updatedAt: String(updatedAt),
      mode,
    },
  });
  return { ok: true, rev: nextRev, updatedAt, mode };
}

export async function getVaultBackup(
  env: Env,
  identity: string,
): Promise<
  | { ok: true; exists: false; rev: number }
  | { ok: true; exists: true; blob: string; rev: number; updatedAt: number; mode: VaultBackupMode }
  | { ok: false; status: number; c: string }
> {
  if (!env.FEED_BUCKET) return { ok: false, status: 503, c: "backup_unavailable" };
  const id = identity.toLowerCase();
  if (!IDENTITY_RE.test(id)) return { ok: false, status: 400, c: "bad_backup" };

  const object = await env.FEED_BUCKET.get(vaultBackupKey(id));
  if (!object) return { ok: true, exists: false, rev: 0 };

  const bytes = new Uint8Array(await object.arrayBuffer());
  const rev = Number(object.customMetadata?.rev ?? "1") || 1;
  const updatedAt = Number(object.customMetadata?.updatedAt ?? "0") || 0;
  const mode = normalizeBackupMode(object.customMetadata?.mode);
  return {
    ok: true,
    exists: true,
    blob: encodeBackupBlob(bytes),
    rev,
    updatedAt,
    mode,
  };
}

export async function deleteVaultBackup(env: Env, identity: string): Promise<void> {
  if (!env.FEED_BUCKET) return;
  const id = identity.toLowerCase();
  if (!IDENTITY_RE.test(id)) return;
  await env.FEED_BUCKET.delete(vaultBackupKey(id));
}
