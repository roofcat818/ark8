import { DurableObject } from "cloudflare:workers";
import type { Env } from "./env";
import { isPushKind, normalizePushPrefs, shouldDeliverPush, type PushPrefs } from "./apns";

const USERNAME_RE = /^[a-z0-9_.]{3,20}$/;
const RESERVED = new Set([
  "admin",
  "administrator",
  "kode",
  "support",
  "system",
  "root",
  "null",
  "undefined",
  "me",
  "official",
  "moderator",
  "help",
  "api",
  "www",
  "login",
  "register",
  "account",
  "health",
  "a",
  "l",
  "v1",
]);

const LOCK_AFTER = 5;
const LOCK_MS = 15 * 60 * 1000;
const WINDOW_MS = 15 * 60 * 1000;
const INVITE_PUSH_DEDUP_MS = 7 * 24 * 60 * 60 * 1000;
const DEFAULT_PUSH_DEDUP_MS = 24 * 60 * 60 * 1000;
const PUSH_DEDUP_PRUNE_MS = 60 * 60 * 1000;
const PUSH_DEDUP_MEM_CAP = 2000;
const WIPE_MARKER = "meta:wipe-except-cael-v1";

interface AccountRecord {
  username: string;
  identity: string;
  salt: string;
  authHash: string;
  blob: string;
  agreementPub: string;
  signingPub: string;
  displayName: string;
  inbox: string;
  updatedAt: number;
  discoverable?: boolean;
  invitedBy?: string;
}

interface Counter {
  fails: number;
  windowStart: number;
  lockedUntil: number;
}

export function normalizeUsername(raw: string): string | null {
  const username = raw.trim().toLowerCase();
  if (!USERNAME_RE.test(username) || RESERVED.has(username)) return null;
  return username;
}

export class AccountDirectory extends DurableObject<Env> {
  private pushDedupReady = false;
  private readonly pushDedupMem = new Map<string, number>();
  private lastPushDedupPruneAt = 0;
  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);
    const body = await readJson(request);
    if (request.method === "POST" && url.pathname === "/register") return this.register(body);
    if (request.method === "POST" && url.pathname === "/login") return this.login(body, request);
    if (request.method === "POST" && url.pathname === "/lookup") return this.lookup(body);
    if (request.method === "POST" && url.pathname === "/password") return this.changePassword(body, request);
    if (request.method === "POST" && url.pathname === "/delete") return this.deleteAccount(body, request);
    if (request.method === "POST" && url.pathname === "/privacy") return this.privacy(body, request);
    if (request.method === "POST" && url.pathname === "/exists") return this.exists(request);
    if (request.method === "POST" && url.pathname === "/available") return this.available(body);
    if (request.method === "POST" && url.pathname === "/preview") return this.preview(body);
    if (request.method === "POST" && url.pathname === "/voip/put") return this.putVoip(body, request);
    if (request.method === "POST" && url.pathname === "/voip/get") return this.getVoip(body);
    if (request.method === "POST" && url.pathname === "/apns/put") return this.putApns(body, request);
    if (request.method === "POST" && url.pathname === "/apns/delete") return this.deleteApns(body);
    if (request.method === "POST" && url.pathname === "/apns/targets") return this.getApnsTargets(body);
    if (request.method === "POST" && url.pathname === "/resolve-members") return this.resolveMembers(body);
    if (request.method === "POST" && url.pathname === "/wipe-plan") return this.wipePlan();
    if (request.method === "POST" && url.pathname === "/wipe-finish") return this.wipeFinish(body);
    if (request.method === "POST" && url.pathname === "/wipe-done") return this.wipeDone();
    return json(404, { ok: false, c: "not_found" });
  }

  private async register(body: Record<string, unknown>): Promise<Response> {
    const username = typeof body.username === "string" ? normalizeUsername(body.username) : null;
    const auth = typeof body.auth === "string" ? body.auth : "";
    const blob = typeof body.blob === "string" ? body.blob : "";
    const identity = typeof body.identity === "string" ? body.identity.toLowerCase() : "";
    const agreementPub = typeof body.agreementPub === "string" ? body.agreementPub : "";
    const signingPub = typeof body.signingPub === "string" ? body.signingPub : "";
    const displayName = typeof body.displayName === "string" ? body.displayName.slice(0, 40) : "";
    const inbox = typeof body.inbox === "string" ? body.inbox.toLowerCase() : "";
    if (!username || auth.length < 32 || blob.length < 32 || !/^[0-9a-f]{64}$/.test(identity) || !agreementPub || !signingPub) {
      return json(400, { ok: false, c: "bad_account" });
    }
    const existing = await this.ctx.storage.get<AccountRecord>(`user:${username}`);
    if (existing) return json(409, { ok: false, c: "username_taken" });
    const heldUntil = await this.ctx.storage.get<number>(`held:${username}`);
    if (heldUntil && heldUntil > Date.now()) return json(409, { ok: false, c: "username_taken" });
    if (heldUntil) await this.ctx.storage.delete(`held:${username}`);
    const taken = await this.ctx.storage.get<string>(`id:${identity}`);
    if (taken) return json(409, { ok: false, c: "account_unavailable" });
    const salt = bytesToHex(crypto.getRandomValues(new Uint8Array(16)));
    const rawInviter = typeof body.invitedBy === "string" ? body.invitedBy.trim().replace(/^@+/, "") : "";
    const inviterUsername = rawInviter ? normalizeUsername(rawInviter) : null;
    let inviterIdentity: string | undefined;
    if (inviterUsername && inviterUsername !== username) {
      const inviterRecord = await this.ctx.storage.get<AccountRecord>(`user:${inviterUsername}`);
      if (inviterRecord && inviterRecord.identity !== identity) {
        inviterIdentity = inviterRecord.identity;
      }
    }
    const record: AccountRecord = {
      username,
      identity,
      salt,
      authHash: await hashAuth(salt, auth),
      blob,
      agreementPub,
      signingPub,
      displayName,
      inbox,
      updatedAt: Date.now(),
      ...(inviterIdentity ? { invitedBy: inviterIdentity } : {}),
    };
    await this.ctx.storage.put(`user:${username}`, record);
    await this.ctx.storage.put(`id:${identity}`, username);
    return json(200, inviterIdentity ? { ok: true, username, inviterIdentity } : { ok: true, username });
  }

  private async login(body: Record<string, unknown>, request: Request): Promise<Response> {
    const username = typeof body.username === "string" ? normalizeUsername(body.username) : null;
    const auth = typeof body.auth === "string" ? body.auth : "";
    const ip = request.headers.get("cf-connecting-ip") ?? "local";
    if (!username || auth.length < 32) return json(401, { ok: false, c: "auth_failed" });
    if (await this.locked(`user:${username}`) || await this.locked(`ip:${ip}`)) {
      return json(429, { ok: false, c: "locked" });
    }
    const record = await this.ctx.storage.get<AccountRecord>(`user:${username}`);
    const salt = record?.salt ?? "00".repeat(16);
    const expected = record?.authHash ?? "00".repeat(32);
    const actual = await hashAuth(salt, auth);
    if (!record || !timingSafeEqual(actual, expected)) {
      await this.noteFail(`user:${username}`);
      await this.noteFail(`ip:${ip}`);
      return json(401, { ok: false, c: "auth_failed" });
    }
    await this.ctx.storage.delete(`fail:user:${username}`);
    await this.ctx.storage.delete(`fail:ip:${ip}`);
    return json(200, {
      ok: true,
      username: record.username,
      blob: record.blob,
      identity: record.identity,
      agreementPub: record.agreementPub,
      signingPub: record.signingPub,
      displayName: record.displayName,
      inbox: record.inbox,
    });
  }

  private async lookup(body: Record<string, unknown>): Promise<Response> {
    const username = typeof body.username === "string" ? normalizeUsername(body.username) : null;
    if (!username) return json(404, { ok: false, c: "not_found" });
    const record = await this.ctx.storage.get<AccountRecord>(`user:${username}`);
    if (!record || record.discoverable === false) return json(404, { ok: false, c: "not_found" });
    return json(200, {
      ok: true,
      username: record.username,
      identity: record.identity,
      agreementPub: record.agreementPub,
      signingPub: record.signingPub,
      displayName: record.displayName,
      inbox: record.inbox,
    });
  }

  private async preview(body: Record<string, unknown>): Promise<Response> {
    const username = typeof body.username === "string" ? normalizeUsername(body.username) : null;
    if (!username) return json(404, { ok: false, c: "not_found" });
    const record = await this.ctx.storage.get<AccountRecord>(`user:${username}`);
    if (!record) return json(404, { ok: false, c: "not_found" });
    const hidden = record.discoverable === false;
    return json(200, {
      ok: true,
      displayName: record.displayName || "KODE",
      username: hidden ? "" : record.username,
      hidden,
    });
  }

  private async available(body: Record<string, unknown>): Promise<Response> {
    const username = typeof body.username === "string" ? normalizeUsername(body.username) : null;
    if (!username) return json(400, { ok: false, c: "bad_username", available: false });
    const existing = await this.ctx.storage.get<AccountRecord>(`user:${username}`);
    const heldUntil = await this.ctx.storage.get<number>(`held:${username}`);
    const taken = !!existing || (!!heldUntil && heldUntil > Date.now());
    return json(200, { ok: true, available: !taken });
  }

  private async exists(request: Request): Promise<Response> {
    const identity = (request.headers.get("x-kode-identity") ?? "").toLowerCase();
    if (!/^[0-9a-f]{64}$/.test(identity)) return json(400, { ok: false, c: "bad_identity" });
    const username = await this.ctx.storage.get<string>(`id:${identity}`);
    return json(200, { ok: true, exists: !!username });
  }

  private async privacy(body: Record<string, unknown>, request: Request): Promise<Response> {
    const identity = (request.headers.get("x-kode-identity") ?? "").toLowerCase();
    const username = await this.ctx.storage.get<string>(`id:${identity}`);
    if (!username) return json(404, { ok: false, c: "not_found" });
    const record = await this.ctx.storage.get<AccountRecord>(`user:${username}`);
    if (!record || record.identity !== identity) return json(404, { ok: false, c: "not_found" });
    record.discoverable = body.discoverable !== false;
    record.updatedAt = Date.now();
    await this.ctx.storage.put(`user:${username}`, record);
    return json(200, { ok: true, discoverable: record.discoverable });
  }

  private async changePassword(body: Record<string, unknown>, request: Request): Promise<Response> {
    const identity = (request.headers.get("x-kode-identity") ?? "").toLowerCase();
    const auth = typeof body.auth === "string" ? body.auth : "";
    const blob = typeof body.blob === "string" ? body.blob : "";
    const username = await this.ctx.storage.get<string>(`id:${identity}`);
    if (!username || auth.length < 32 || blob.length < 32) return json(401, { ok: false, c: "auth_failed" });
    const record = await this.ctx.storage.get<AccountRecord>(`user:${username}`);
    if (!record || record.identity !== identity) return json(401, { ok: false, c: "auth_failed" });
    const salt = bytesToHex(crypto.getRandomValues(new Uint8Array(16)));
    record.salt = salt;
    record.authHash = await hashAuth(salt, auth);
    record.blob = blob;
    record.updatedAt = Date.now();
    await this.ctx.storage.put(`user:${username}`, record);
    return json(200, { ok: true });
  }

  private async deleteAccount(body: Record<string, unknown>, request: Request): Promise<Response> {
    const identity = (request.headers.get("x-kode-identity") ?? "").toLowerCase();
    const username = await this.ctx.storage.get<string>(`id:${identity}`);
    if (!username) return json(404, { ok: false, c: "not_found" });
    const record = await this.ctx.storage.get<AccountRecord>(`user:${username}`);
    if (!record || record.identity !== identity) return json(404, { ok: false, c: "not_found" });
    await this.ctx.storage.delete(`user:${username}`);
    await this.ctx.storage.delete(`id:${identity}`);
    await this.ctx.storage.put(`held:${username}`, Date.now() + 30 * 24 * 3600 * 1000);
    await this.ctx.storage.delete(`fail:user:${username}`);
    await this.ctx.storage.delete(`voip:${identity}`);
    await this.ctx.storage.delete(`apns:${identity}`);
    await this.ctx.storage.delete(`pushprefs:${identity}`);
    const mailbox = typeof body.mailbox === "string" ? body.mailbox : record.inbox;
    return json(200, { ok: true, mailbox, username });
  }

  private async putVoip(body: Record<string, unknown>, request: Request): Promise<Response> {
    const identity = (request.headers.get("x-kode-identity") ?? "").toLowerCase();
    const token = typeof body.token === "string" ? body.token.toLowerCase() : "";
    if (!/^[0-9a-f]{64}$/.test(identity) || !/^[0-9a-f]{64,200}$/.test(token)) {
      return json(400, { ok: false, c: "bad_voip" });
    }
    await this.ctx.storage.put(`voip:${identity}`, token);
    return json(200, { ok: true });
  }

  private async resolveMembers(body: Record<string, unknown>): Promise<Response> {
    const raw = Array.isArray(body.identities) ? body.identities : [];
    const seen = new Set<string>();
    const profiles: Array<{ identity: string; username: string; displayName: string }> = [];
    for (const item of raw) {
      if (typeof item !== "string") continue;
      const id = item.toLowerCase();
      if (!/^[0-9a-f]{64}$/.test(id) || seen.has(id)) continue;
      seen.add(id);
      if (seen.size > 100) break;
      const username = await this.ctx.storage.get<string>(`id:${id}`);
      if (!username) continue;
      const record = await this.ctx.storage.get<AccountRecord>(`user:${username}`);
      if (!record || record.discoverable === false) continue;
      profiles.push({
        identity: record.identity,
        username: record.username,
        displayName: record.displayName || record.username,
      });
    }
    return json(200, { ok: true, profiles });
  }

    private async getVoip(body: Record<string, unknown>): Promise<Response> {
    const identity = typeof body.identity === "string" ? body.identity.toLowerCase() : "";
    if (!/^[0-9a-f]{64}$/.test(identity)) return json(400, { ok: false, c: "bad_voip" });
    const token = (await this.ctx.storage.get<string>(`voip:${identity}`)) ?? "";
    return json(200, { ok: true, token });
  }

  private async putApns(body: Record<string, unknown>, request: Request): Promise<Response> {
    const identity = (request.headers.get("x-kode-identity") ?? "").toLowerCase();
    if (!/^[0-9a-f]{64}$/.test(identity)) {
      return json(400, { ok: false, c: "bad_push" });
    }
    const hasToken = typeof body.token === "string";
    const hasPrefs = body.prefs !== undefined;
    if (!hasToken && !hasPrefs) {
      return json(400, { ok: false, c: "bad_push" });
    }
    if (hasToken) {
      const token = (body.token as string).trim().toLowerCase();
      if (token === "") {
        await this.ctx.storage.delete(`apns:${identity}`);
      } else if (/^[0-9a-f]{64,200}$/.test(token)) {
        await this.ctx.storage.put(`apns:${identity}`, token);
      } else {
        return json(400, { ok: false, c: "bad_push" });
      }
    }
    if (hasPrefs) {
      const prefs = normalizePushPrefs(body.prefs);
      if (!prefs) return json(400, { ok: false, c: "bad_push" });
      await this.ctx.storage.put(`pushprefs:${identity}`, prefs);
    }
    return json(200, { ok: true });
  }

  private async deleteApns(body: Record<string, unknown>): Promise<Response> {
    const identity = typeof body.identity === "string" ? body.identity.toLowerCase() : "";
    if (!/^[0-9a-f]{64}$/.test(identity)) return json(400, { ok: false, c: "bad_push" });
    await this.ctx.storage.delete(`apns:${identity}`);
    return json(200, { ok: true });
  }

  private ensurePushDedupTable(): void {
    if (this.pushDedupReady) return;
    this.ctx.storage.sql.exec(
      "CREATE TABLE IF NOT EXISTS push_dedup (k TEXT PRIMARY KEY, exp INTEGER NOT NULL)",
    );
    this.ctx.storage.sql.exec(
      "CREATE INDEX IF NOT EXISTS idx_push_dedup_exp ON push_dedup (exp)",
    );
    this.pushDedupReady = true;
  }

  private claimPushDedup(key: string, ttlMs: number, nowMs: number): boolean {
    const memExp = this.pushDedupMem.get(key);
    if (memExp !== undefined && memExp > nowMs) return false;

    this.ensurePushDedupTable();
    const existing = this.ctx.storage.sql
      .exec<{ exp: number }>("SELECT exp FROM push_dedup WHERE k = ?", key)
      .toArray()[0];
    if (existing && existing.exp > nowMs) {
      this.rememberPushDedupMem(key, existing.exp, nowMs);
      return false;
    }

    const exp = nowMs + ttlMs;
    this.ctx.storage.sql.exec("INSERT OR REPLACE INTO push_dedup (k, exp) VALUES (?, ?)", key, exp);
    this.rememberPushDedupMem(key, exp, nowMs);

    if (nowMs - this.lastPushDedupPruneAt >= PUSH_DEDUP_PRUNE_MS) {
      this.lastPushDedupPruneAt = nowMs;
      this.ctx.storage.sql.exec("DELETE FROM push_dedup WHERE exp <= ?", nowMs);
    }
    return true;
  }

  private rememberPushDedupMem(key: string, exp: number, nowMs: number): void {
    if (this.pushDedupMem.size >= PUSH_DEDUP_MEM_CAP) {
      for (const [k, v] of this.pushDedupMem) {
        if (v <= nowMs) this.pushDedupMem.delete(k);
      }
      if (this.pushDedupMem.size >= PUSH_DEDUP_MEM_CAP) {
        const drop = Math.floor(PUSH_DEDUP_MEM_CAP / 4);
        let removed = 0;
        for (const k of this.pushDedupMem.keys()) {
          this.pushDedupMem.delete(k);
          if (++removed >= drop) break;
        }
      }
    }
    this.pushDedupMem.set(key, exp);
  }

  private async getApnsTargets(body: Record<string, unknown>): Promise<Response> {
    const raw = Array.isArray(body.identities) ? body.identities : [];
    const sender = typeof body.sender === "string" && /^[0-9a-f]{64}$/.test(body.sender.toLowerCase())
      ? body.sender.toLowerCase()
      : "";
    const kind = typeof body.kind === "string" && isPushKind(body.kind) ? body.kind : null;
    const eventId = typeof body.eventId === "string" ? body.eventId.trim().slice(0, 128) : "";
    const threadId = typeof body.threadId === "string" ? body.threadId.trim().slice(0, 128) : undefined;
    const nowMs = Date.now();
    const ttlMs = kind === "invite" ? INVITE_PUSH_DEDUP_MS : DEFAULT_PUSH_DEDUP_MS;

    const seen = new Set<string>();
    const targets: Array<{ identity: string; token: string; prefs: PushPrefs | null; deduped?: boolean }> = [];
    for (const item of raw) {
      if (typeof item !== "string") continue;
      const id = item.toLowerCase();
      if (!/^[0-9a-f]{64}$/.test(id) || seen.has(id)) continue;
      seen.add(id);
      if (seen.size > 64) break;
      const [token, prefs] = await Promise.all([
        this.ctx.storage.get<string>(`apns:${id}`),
        this.ctx.storage.get<PushPrefs>(`pushprefs:${id}`),
      ]);
      const resolvedToken = token ?? "";
      const resolvedPrefs = prefs ?? null;
      let deduped = false;
      if (
        resolvedToken &&
        sender &&
        kind &&
        eventId &&
        shouldDeliverPush(resolvedPrefs, { sender, kind, threadId, nowMs })
      ) {
        const dedupKey = `${sender}:${id}:${kind}:${eventId}`;
        if (!this.claimPushDedup(dedupKey, ttlMs, nowMs)) {
          deduped = true;
        }
      }
      targets.push({ identity: id, token: resolvedToken, prefs: resolvedPrefs, ...(deduped ? { deduped: true } : {}) });
    }
    return json(200, { ok: true, targets });
  }

  private async wipeDone(): Promise<Response> {
    const marker = await this.ctx.storage.get<string>(WIPE_MARKER);
    return json(200, { ok: true, done: marker === "done" });
  }

  private async wipePlan(): Promise<Response> {
    const marker = await this.ctx.storage.get<string>(WIPE_MARKER);
    if (marker) return json(200, { ok: true, done: true });
    const keep = await this.ctx.storage.get<AccountRecord>("user:cael");
    if (!keep) return json(200, { ok: true, done: false, abort: true });
    const users = await this.ctx.storage.list<AccountRecord>({ prefix: "user:" });
    const drop: Array<{ username: string; identity: string; inbox: string }> = [];
    for (const [key, record] of users) {
      if (key === "user:cael" || record.username === "cael") continue;
      drop.push({ username: record.username, identity: record.identity, inbox: record.inbox });
    }
    return json(200, {
      ok: true,
      done: false,
      abort: false,
      keep: { identity: keep.identity, inbox: keep.inbox },
      drop,
    });
  }

  private async wipeFinish(body: Record<string, unknown>): Promise<Response> {
    const marker = await this.ctx.storage.get<string>(WIPE_MARKER);
    if (marker) return json(200, { ok: true, done: true, deletedAccounts: 0 });
    const keep = await this.ctx.storage.get<AccountRecord>("user:cael");
    if (!keep || body.identity !== keep.identity) return json(409, { ok: false, c: "wipe_aborted" });
    const users = await this.ctx.storage.list<AccountRecord>({ prefix: "user:" });
    let deletedAccounts = 0;
    for (const [key, record] of users) {
      if (record.username === "cael" && record.identity === keep.identity) continue;
      await this.ctx.storage.delete(key);
      await this.ctx.storage.delete(`id:${record.identity}`);
      await this.ctx.storage.delete(`voip:${record.identity}`);
      await this.ctx.storage.delete(`apns:${record.identity}`);
      await this.ctx.storage.delete(`pushprefs:${record.identity}`);
      await this.ctx.storage.delete(`fail:user:${record.username}`);
      deletedAccounts += 1;
    }
    const held = await this.ctx.storage.list({ prefix: "held:" });
    for (const key of held.keys()) await this.ctx.storage.delete(key);
    const fails = await this.ctx.storage.list({ prefix: "fail:" });
    for (const key of fails.keys()) await this.ctx.storage.delete(key);
    const ids = await this.ctx.storage.list<string>({ prefix: "id:" });
    for (const [key, username] of ids) {
      if (username === "cael") continue;
      await this.ctx.storage.delete(key);
    }
    this.ensurePushDedupTable();
    this.ctx.storage.sql.exec("DELETE FROM push_dedup");
    this.pushDedupMem.clear();
    await this.ctx.storage.put(WIPE_MARKER, "done");
    return json(200, { ok: true, done: true, deletedAccounts });
  }

  private async locked(key: string): Promise<boolean> {
    const counter = await this.ctx.storage.get<Counter>(`fail:${key}`);
    return !!counter && counter.lockedUntil > Date.now();
  }

  private async noteFail(key: string): Promise<void> {
    const now = Date.now();
    const current = (await this.ctx.storage.get<Counter>(`fail:${key}`)) ?? { fails: 0, windowStart: now, lockedUntil: 0 };
    if (now - current.windowStart > WINDOW_MS) {
      current.fails = 0;
      current.windowStart = now;
    }
    current.fails += 1;
    if (current.fails >= LOCK_AFTER) current.lockedUntil = now + LOCK_MS;
    await this.ctx.storage.put(`fail:${key}`, current);
  }
}

async function hashAuth(salt: string, auth: string): Promise<string> {
  const data = new TextEncoder().encode(`${salt}:${auth}`);
  const digest = await crypto.subtle.digest("SHA-256", data);
  return bytesToHex(new Uint8Array(digest));
}

function timingSafeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

function bytesToHex(bytes: Uint8Array): string {
  return [...bytes].map((b) => b.toString(16).padStart(2, "0")).join("");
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
