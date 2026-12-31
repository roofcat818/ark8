import { DurableObject } from "cloudflare:workers";
import type { Env } from "./env";

const PAGE_MAX = 50;
const PIN_MAX = 3;
/** Sealed history blob, base64. Plaintext never enters this object. */
const CIPHER_MAX = 96_000;
const MESSAGE_CAP = 8_000;
const CLIENT_RE = /^[A-Za-z0-9._:-]{1,80}$/;
const KIND_RE = /^[a-z]{1,24}$/;

export interface ChatMessageRow extends Record<string, SqlStorageValue> {
  id: string;
  clientId: string;
  seq: number;
  senderIdentity: string;
  kind: string;
  cipher: string;
  replyTo: string | null;
  targetId: string | null;
  attachmentId: string | null;
  createdAt: number;
  editedAt: number | null;
  deleted: number;
}

export class ChatLogV1 extends DurableObject<Env> {
  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    this.ctx.blockConcurrencyWhile(async () => {
      this.migrate();
    });
  }

  private migrate(): void {
    this.ctx.storage.sql.exec(`
      CREATE TABLE IF NOT EXISTS messages (
        id TEXT PRIMARY KEY,
        client_id TEXT NOT NULL,
        seq INTEGER NOT NULL,
        sender_identity TEXT NOT NULL,
        kind TEXT NOT NULL,
        cipher TEXT NOT NULL,
        reply_to TEXT,
        target_id TEXT,
        attachment_id TEXT,
        created_at INTEGER NOT NULL,
        edited_at INTEGER,
        deleted INTEGER NOT NULL DEFAULT 0
      )
    `);
    this.ctx.storage.sql.exec(
      `CREATE UNIQUE INDEX IF NOT EXISTS idx_messages_client ON messages (sender_identity, client_id)`,
    );
    this.ctx.storage.sql.exec(`CREATE INDEX IF NOT EXISTS idx_messages_seq ON messages (seq)`);
    this.ctx.storage.sql.exec(`CREATE INDEX IF NOT EXISTS idx_messages_sender ON messages (sender_identity)`);
    this.ctx.storage.sql.exec(`
      CREATE TABLE IF NOT EXISTS pins (
        message_id TEXT PRIMARY KEY,
        pinned_by TEXT NOT NULL,
        pinned_at INTEGER NOT NULL
      )
    `);
    this.ctx.storage.sql.exec(`CREATE TABLE IF NOT EXISTS meta (k TEXT PRIMARY KEY, v INTEGER NOT NULL)`);
  }

  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);
    const body = await readJson(request);
    switch (url.pathname) {
      case "/send":
        return this.send(body);
      case "/history":
        return this.history(body);
      case "/catchup":
        return this.catchup(body);
      case "/edit":
        return this.edit(body);
      case "/delete":
        return this.remove(body);
      case "/pin":
        return this.pin(body, true);
      case "/unpin":
        return this.pin(body, false);
      case "/purge-sender":
        return this.purgeSender(body);
      case "/stats":
        return this.stats();
      default:
        return json(404, { ok: false, c: "not_found" });
    }
  }

  private nextSeq(): number {
    const row = this.ctx.storage.sql.exec<{ v: number }>("SELECT v FROM meta WHERE k = 'seq'").toArray()[0];
    const seq = (row?.v ?? 0) + 1;
    this.ctx.storage.sql.exec("INSERT OR REPLACE INTO meta (k, v) VALUES ('seq', ?)", seq);
    return seq;
  }

  private send(body: Record<string, unknown>): Response {
    const clientId = text(body.clientId, 80);
    const senderIdentity = hex64(body.senderIdentity);
    const kind = kindOf(body.kind);
    const cipher = cipherOf(body.cipher);
    const replyTo = optionalId(body.replyTo);
    const targetId = optionalId(body.targetId);
    const attachmentId = optionalId(body.attachmentId);
    if (!clientId || !CLIENT_RE.test(clientId) || !senderIdentity || !kind || cipher === null) {
      return json(400, { ok: false, c: "bad_message" });
    }
    const existing = this.ctx.storage.sql
      .exec<ChatMessageRow>(selectSQL("sender_identity = ? AND client_id = ?"), senderIdentity, clientId)
      .toArray()[0];
    if (existing) return json(200, { ok: true, duplicate: true, message: publicMessage(existing) });

    this.enforceCap();
    const id = crypto.randomUUID();
    const seq = this.nextSeq();
    const createdAt = Date.now();
    this.ctx.storage.sql.exec(
      `INSERT INTO messages (id, client_id, seq, sender_identity, kind, cipher, reply_to, target_id, attachment_id, created_at, edited_at, deleted)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, 0)`,
      id,
      clientId,
      seq,
      senderIdentity,
      kind,
      cipher,
      replyTo,
      targetId,
      attachmentId,
      createdAt,
    );
    const stored = this.row(id);
    return json(200, { ok: true, duplicate: false, message: stored ? publicMessage(stored) : null });
  }

  private history(body: Record<string, unknown>): Response {
    const limit = clampLimit(body.limit);
    const before = typeof body.beforeSeq === "number" && Number.isFinite(body.beforeSeq) ? Math.floor(body.beforeSeq) : 0;
    const rows =
      before > 0
        ? this.ctx.storage.sql
            .exec<ChatMessageRow>(`${selectSQL("seq < ?")} ORDER BY seq DESC LIMIT ?`, before, limit)
            .toArray()
        : this.ctx.storage.sql.exec<ChatMessageRow>(`${selectSQL("1 = 1")} ORDER BY seq DESC LIMIT ?`, limit).toArray();
    const oldest = rows.length ? rows[rows.length - 1]!.seq : 0;
    const older =
      oldest > 0
        ? (this.ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM messages WHERE seq < ?", oldest).toArray()[0]?.n ?? 0)
        : 0;
    return json(200, {
      ok: true,
      messages: rows.map(publicMessage),
      pins: this.pinIds(),
      hasMore: older > 0,
    });
  }

  private catchup(body: Record<string, unknown>): Response {
    const limit = clampLimit(body.limit);
    const after = typeof body.afterSeq === "number" && Number.isFinite(body.afterSeq) ? Math.max(0, Math.floor(body.afterSeq)) : 0;
    const rows = this.ctx.storage.sql
      .exec<ChatMessageRow>(`${selectSQL("seq > ?")} ORDER BY seq ASC LIMIT ?`, after, limit)
      .toArray();
    const newest = rows.length ? rows[rows.length - 1]!.seq : after;
    const more =
      (this.ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM messages WHERE seq > ?", newest).toArray()[0]?.n ?? 0) > 0;
    return json(200, { ok: true, messages: rows.map(publicMessage), pins: this.pinIds(), hasMore: more });
  }

  private edit(body: Record<string, unknown>): Response {
    const id = text(body.id, 80);
    const senderIdentity = hex64(body.senderIdentity);
    const cipher = cipherOf(body.cipher);
    if (!id || !senderIdentity || cipher === null || cipher.length === 0) return json(400, { ok: false, c: "bad_edit" });
    const row = this.row(id);
    if (!row || row.deleted) return json(404, { ok: false, c: "not_found" });
    if (row.senderIdentity !== senderIdentity) return json(403, { ok: false, c: "forbidden" });
    const editedAt = Date.now();
    this.ctx.storage.sql.exec("UPDATE messages SET cipher = ?, edited_at = ?, kind = ? WHERE id = ?", cipher, editedAt, "edit", id);
    const next = this.row(id);
    return json(200, { ok: true, id, editedAt, message: next ? publicMessage(next) : null });
  }

  private remove(body: Record<string, unknown>): Response {
    const id = text(body.id, 80);
    const senderIdentity = hex64(body.senderIdentity);
    const moderator = body.moderator === true;
    if (!id || !senderIdentity) return json(400, { ok: false, c: "bad_delete" });
    const row = this.row(id);
    if (!row || row.deleted) return json(404, { ok: false, c: "not_found" });
    if (row.senderIdentity !== senderIdentity && !moderator) return json(403, { ok: false, c: "forbidden" });
    this.erase(row);
    return json(200, { ok: true, id, attachmentId: row.attachmentId });
  }

  private pin(body: Record<string, unknown>, pinned: boolean): Response {
    const id = text(body.id, 80);
    const identity = hex64(body.senderIdentity);
    if (!id || !identity) return json(400, { ok: false, c: "bad_pin" });
    if (!pinned) {
      this.ctx.storage.sql.exec("DELETE FROM pins WHERE message_id = ?", id);
      return json(200, { ok: true, pins: this.pinIds() });
    }
    const row = this.row(id);
    if (!row || row.deleted) return json(404, { ok: false, c: "not_found" });
    const pins = this.pinIds();
    if (!pins.includes(id) && pins.length >= PIN_MAX) return json(409, { ok: false, c: "pin_limit" });
    this.ctx.storage.sql.exec(
      "INSERT OR REPLACE INTO pins (message_id, pinned_by, pinned_at) VALUES (?, ?, ?)",
      id,
      identity,
      Date.now(),
    );
    return json(200, { ok: true, pins: this.pinIds() });
  }

  private purgeSender(body: Record<string, unknown>): Response {
    const senderIdentity = hex64(body.senderIdentity);
    if (!senderIdentity) return json(400, { ok: false, c: "bad_purge" });
    const rows = this.ctx.storage.sql
      .exec<ChatMessageRow>(`${selectSQL("sender_identity = ? AND deleted = 0")} LIMIT 40`, senderIdentity)
      .toArray();
    const attachments: string[] = [];
    for (const row of rows) {
      if (row.attachmentId) attachments.push(row.attachmentId);
      this.erase(row);
    }
    const remaining =
      this.ctx.storage.sql
        .exec<{ n: number }>("SELECT COUNT(*) AS n FROM messages WHERE sender_identity = ? AND deleted = 0", senderIdentity)
        .toArray()[0]?.n ?? 0;
    return json(200, { ok: true, deleted: rows.length, remaining, attachments });
  }

  private stats(): Response {
    const n = this.ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM messages WHERE deleted = 0").toArray()[0]?.n ?? 0;
    return json(200, { ok: true, live: n });
  }

  private enforceCap(): void {
    const live =
      this.ctx.storage.sql.exec<{ n: number }>("SELECT COUNT(*) AS n FROM messages WHERE deleted = 0").toArray()[0]?.n ?? 0;
    if (live < MESSAGE_CAP) return;
    const overflow = live - MESSAGE_CAP + 1;
    const old = this.ctx.storage.sql
      .exec<ChatMessageRow>(`${selectSQL("deleted = 0")} ORDER BY seq ASC LIMIT ?`, overflow)
      .toArray();
    for (const row of old) this.erase(row);
  }

  private erase(row: ChatMessageRow): void {
    this.ctx.storage.sql.exec(
      "UPDATE messages SET cipher = '', attachment_id = NULL, deleted = 1, edited_at = ? WHERE id = ?",
      Date.now(),
      row.id,
    );
    this.ctx.storage.sql.exec("DELETE FROM pins WHERE message_id = ?", row.id);
  }

  private row(id: string): ChatMessageRow | null {
    return this.ctx.storage.sql.exec<ChatMessageRow>(selectSQL("id = ?"), id).toArray()[0] ?? null;
  }

  private pinIds(): string[] {
    return this.ctx.storage.sql.exec<{ message_id: string }>("SELECT message_id FROM pins ORDER BY pinned_at ASC").toArray().map((row) => row.message_id);
  }
}

function selectSQL(where: string): string {
  return `SELECT id, client_id AS clientId, seq, sender_identity AS senderIdentity, kind, cipher,
                 reply_to AS replyTo, target_id AS targetId, attachment_id AS attachmentId,
                 created_at AS createdAt, edited_at AS editedAt, deleted
          FROM messages WHERE ${where}`;
}

function publicMessage(row: ChatMessageRow) {
  return {
    id: row.id,
    clientId: row.clientId,
    seq: row.seq,
    senderIdentity: row.senderIdentity,
    kind: row.kind,
    cipher: row.deleted ? "" : row.cipher,
    replyTo: row.replyTo,
    targetId: row.targetId,
    attachmentId: row.deleted ? null : row.attachmentId,
    createdAt: row.createdAt,
    editedAt: row.editedAt,
    deleted: row.deleted === 1,
  };
}

function clampLimit(raw: unknown): number {
  const n = typeof raw === "number" && Number.isFinite(raw) ? Math.floor(raw) : PAGE_MAX;
  return Math.max(1, Math.min(PAGE_MAX, n));
}

function text(raw: unknown, max: number): string {
  if (typeof raw !== "string") return "";
  const value = raw.trim();
  return value.length > 0 && value.length <= max ? value : "";
}

function hex64(raw: unknown): string {
  return typeof raw === "string" && /^[0-9a-f]{64}$/.test(raw) ? raw : "";
}

function kindOf(raw: unknown): string {
  if (typeof raw !== "string") return "";
  const value = raw.trim().toLowerCase();
  return KIND_RE.test(value) ? value : "";
}

function cipherOf(raw: unknown): string | null {
  if (typeof raw !== "string") return null;
  const value = raw.trim();
  if (!value || value.length > CIPHER_MAX) return null;
  if (!/^[A-Za-z0-9+/=]+$/.test(value)) return null;
  return value;
}

function optionalId(raw: unknown): string | null {
  if (typeof raw !== "string" || !raw) return null;
  return raw.length <= 80 ? raw : null;
}

async function readJson(request: Request): Promise<Record<string, unknown>> {
  try {
    const value = (await request.json()) as unknown;
    if (value && typeof value === "object" && !Array.isArray(value)) return value as Record<string, unknown>;
  } catch {
    /* ignore */
  }
  return {};
}

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json", "cache-control": "no-store" },
  });
}
