import http from 'node:http';
import https from 'node:https';
import fs from 'node:fs';
import { randomUUID } from 'node:crypto';
import { WebSocketServer, type WebSocket } from 'ws';
import {
  derivePin,
  b64ToBytes,
  formatPin,
  verifyBytes,
  signedPreKeyMessage,
  MAX_UNREAD_RETENTION_MS,
} from '@ark8/protocol';
import { loadConfig, resolveIceServers, type RelayConfig } from './config.js';
import { listTrendingGifs, proxyGifBytes, searchGifs } from './gifs.js';
import { log } from './log.js';
import { openRelayStore } from './open_store.js';
import { type RelayStoreApi, type StoredAccount } from './store.js';
import { verifyAuth, verifySignedRequest } from './auth.js';
import { turnCredentials } from './turn.js';
import { MemoryRateLimiter, ReplayCache } from './rate_limit.js';

interface Client {
  pin: string;
  socket: WebSocket;
}

export interface RelayHandle {
  port: number;
  store: RelayStoreApi;
  close: () => Promise<void>;
  config: RelayConfig;
}

const SECURITY_HEADERS = {
  'cache-control': 'no-store',
  'x-content-type-options': 'nosniff',
  'referrer-policy': 'no-referrer',
  'x-frame-options': 'DENY',
};

function readBody(req: http.IncomingMessage, limit: number): Promise<string> {
  return new Promise((resolve, reject) => {
    const chunks: Buffer[] = [];
    let size = 0;
    req.on('data', (c: Buffer) => {
      size += c.length;
      if (size > limit) {
        reject(new Error('body too large'));
        req.destroy();
        return;
      }
      chunks.push(c);
    });
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

function applySecurityHeaders(res: http.ServerResponse): void {
  for (const [k, v] of Object.entries(SECURITY_HEADERS)) res.setHeader(k, v);
}

function json(res: http.ServerResponse, status: number, body: unknown): void {
  const data = JSON.stringify(body);
  applySecurityHeaders(res);
  res.writeHead(status, {
    'content-type': 'application/json',
    ...SECURITY_HEADERS,
  });
  res.end(data);
}

function normalizePinSafe(pin: string): string {
  return formatPin(pin);
}

function headerValue(req: http.IncomingMessage, name: string): string {
  const raw = req.headers[name];
  return Array.isArray(raw) ? String(raw[0] ?? '') : String(raw ?? '');
}

export async function startRelay(overrides: Partial<RelayConfig> = {}): Promise<RelayHandle> {
  const config = { ...loadConfig(), ...overrides };
  if (overrides.turnUrls) {
    const ice = resolveIceServers(overrides.turnUrls);
    config.turnUrls = ice.urls;
    config.iceTransportPolicy = ice.iceTransportPolicy;
  }
  config.envelopeTtlMs = Math.min(config.envelopeTtlMs || MAX_UNREAD_RETENTION_MS, MAX_UNREAD_RETENTION_MS);
  const store = await openRelayStore({
    dataDir: config.dataDir === ':memory:' ? null : config.dataDir,
    ttlMs: config.envelopeTtlMs,
  });
  await store.seedInvites(config.inviteCodes, config.inviteSingleUse);

  const clients = new Map<string, Client>();
  const limiter = new MemoryRateLimiter();
  const replay = new ReplayCache();

  const server = config.tlsCert && config.tlsKey
    ? https.createServer({ cert: fs.readFileSync(config.tlsCert), key: fs.readFileSync(config.tlsKey) }, handler)
    : http.createServer(handler);

  function clientKey(req: http.IncomingMessage): string {
    return limiter.keyFor(req.socket.remoteAddress);
  }

  function handler(req: http.IncomingMessage, res: http.ServerResponse): void {
    applySecurityHeaders(res);
    void (async () => {
      try {
        const url = new URL(req.url ?? '/', 'http://relay.local');
        if (req.method === 'GET' && url.pathname === '/health') {
          json(res, 200, { ok: true, store: store.kind });
          return;
        }
        if (req.method === 'GET' && url.pathname === '/v1/info') {
          json(res, 200, {
            inviteRequired: config.inviteRequired,
            turn: true,
            iceTransportPolicy: config.iceTransportPolicy,
          });
          return;
        }
        if (req.method === 'GET' && url.pathname === '/v1/gifs/trending') {
          if (!limiter.allow(`gifs:${clientKey(req)}`, 40, 60_000)) {
            json(res, 429, { error: 'rate_limited' });
            return;
          }
          const result = await listTrendingGifs();
          json(res, 200, result);
          return;
        }
        if (req.method === 'GET' && url.pathname === '/v1/gifs/search') {
          if (!limiter.allow(`gifs:${clientKey(req)}`, 40, 60_000)) {
            json(res, 429, { error: 'rate_limited' });
            return;
          }
          const result = await searchGifs(url.searchParams.get('q') ?? '');
          json(res, 200, result);
          return;
        }
        if (req.method === 'GET' && url.pathname === '/v1/gifs/media') {
          if (!limiter.allow(`gifs-media:${clientKey(req)}`, 80, 60_000)) {
            json(res, 429, { error: 'rate_limited' });
            return;
          }
          try {
            const media = await proxyGifBytes(url.searchParams.get('url') ?? '');
            applySecurityHeaders(res);
            res.writeHead(200, {
              'content-type': media.contentType,
              'cache-control': 'public, max-age=300',
              'content-length': media.bytes.length,
            });
            res.end(media.bytes);
          } catch {
            json(res, 400, { error: 'gif_unavailable' });
          }
          return;
        }
        if (req.method === 'GET' && url.pathname.startsWith('/v1/bundles/')) {
          if (!limiter.allow(`bundle:${clientKey(req)}`, 30, 60_000)) {
            json(res, 429, { error: 'rate_limited' });
            return;
          }
          await store.sweepAliases();
          await store.sweepExpired(config.envelopeTtlMs);
          let pin: string;
          try {
            pin = normalizePinSafe(decodeURIComponent(url.pathname.slice('/v1/bundles/'.length)));
          } catch {
            json(res, 404, { error: 'not_found' });
            return;
          }
          const bundle = await store.takeBundle(pin);
          if (!bundle) {
            json(res, 404, { error: 'not_found' });
            return;
          }
          json(res, 200, {
            pin: bundle.pin,
            identitySignPub: bundle.identitySignPub,
            identityDhPub: bundle.identityDhPub,
            signedPreKey: bundle.signedPreKey,
            oneTimePreKey: bundle.oneTimePreKeys[0],
          });
          return;
        }
        if (req.method === 'POST' && url.pathname === '/v1/alias') {
          if (!limiter.allow(`alias:${clientKey(req)}`, 20, 60_000)) {
            json(res, 429, { error: 'rate_limited' });
            return;
          }
          const raw = await readBody(req, 16 * 1024);
          const body = JSON.parse(raw) as {
            pin: string;
            aliasPin: string;
          };
          const pin = normalizePinSafe(body.pin);
          const aliasPin = normalizePinSafe(body.aliasPin);
          const account = await store.getAccount(pin);
          const timestamp = Number(headerValue(req, 'x-ark8-timestamp'));
          const signature = headerValue(req, 'x-ark8-signature');
          if (!account || !verifySignedRequest({
            method: 'POST',
            path: '/v1/alias',
            timestamp,
            signature,
            body: raw,
            identitySignPub: account.identitySignPub,
            skewMs: config.authSkewMs,
          })) {
            json(res, 401, { error: 'auth_failed' });
            return;
          }
          if (!replay.remember(`alias:${signature}`, config.authSkewMs * 2)) {
            json(res, 401, { error: 'replay' });
            return;
          }
          try {
            const record = await store.putAlias(aliasPin, pin, 75_000);
            json(res, 200, { aliasPin: record.aliasPin, expiresAt: record.expiresAt, ttlMs: 75_000 });
          } catch {
            json(res, 409, { error: 'alias_taken' });
          }
          return;
        }
        if (req.method === 'POST' && url.pathname === '/v1/register') {
          if (!limiter.allow(`register:${clientKey(req)}`, 10, 60_000)) {
            json(res, 429, { error: 'rate_limited' });
            return;
          }
          const raw = await readBody(req, 64 * 1024);
          const body = JSON.parse(raw) as {
            inviteCode?: string;
            pin: string;
            identitySignPub: string;
            identityDhPub: string;
            signedPreKey: { id: number; pub: string; sig: string };
            oneTimePreKeys: { id: number; pub: string }[];
          };
          const signPub = b64ToBytes(body.identitySignPub);
          const dhPub = b64ToBytes(body.identityDhPub);
          const pin = derivePin(signPub, dhPub);
          if (normalizePinSafe(body.pin) !== pin) {
            json(res, 400, { error: 'pin_mismatch' });
            return;
          }
          const timestamp = Number(headerValue(req, 'x-ark8-timestamp'));
          const signature = headerValue(req, 'x-ark8-signature');
          if (!verifySignedRequest({
            method: 'POST',
            path: '/v1/register',
            timestamp,
            signature,
            body: raw,
            identitySignPub: body.identitySignPub,
            skewMs: config.authSkewMs,
          })) {
            json(res, 401, { error: 'auth_failed' });
            return;
          }
          if (!replay.remember(`register:${signature}`, config.authSkewMs * 2)) {
            json(res, 401, { error: 'replay' });
            return;
          }
          if (config.inviteRequired) {
            if (!body.inviteCode || !(await store.consumeInvite(body.inviteCode))) {
              json(res, 403, { error: 'invite_required' });
              return;
            }
          }
          const spkPub = b64ToBytes(body.signedPreKey.pub);
          const sig = b64ToBytes(body.signedPreKey.sig);
          if (!verifyBytes(signPub, signedPreKeyMessage(body.signedPreKey.id, spkPub), sig)) {
            json(res, 400, { error: 'bad_prekey_signature' });
            return;
          }
          const existing = await store.getAccount(pin);
          if (existing && existing.identitySignPub !== body.identitySignPub) {
            json(res, 409, { error: 'pin_taken' });
            return;
          }
          const account: StoredAccount = {
            pin,
            identitySignPub: body.identitySignPub,
            identityDhPub: body.identityDhPub,
            signedPreKey: body.signedPreKey,
            oneTimePreKeys: body.oneTimePreKeys ?? [],
            createdAt: existing?.createdAt ?? Date.now(),
          };
          await store.putAccount(account);
          json(res, 200, { pin, registered: true });
          return;
        }
        json(res, 404, { error: 'not_found' });
      } catch {
        json(res, 400, { error: 'bad_request' });
      }
    })();
  }

  const wss = new WebSocketServer({ server, path: '/v1/ws' });

  function send(ws: WebSocket, msg: unknown): void {
    if (ws.readyState === ws.OPEN) ws.send(JSON.stringify(msg));
  }

  async function deliverPending(pin: string, ws: WebSocket): Promise<void> {
    for (const env of await store.envelopesFor(pin)) {
      send(ws, { type: 'envelope', id: env.id, from: env.from, blob: env.blob });
    }
  }

  wss.on('connection', (ws) => {
    let authed: string | null = null;
    const nonce = randomUUID();
    let windowStart = Date.now();
    let windowCount = 0;
    const beat = setInterval(() => {
      if (ws.readyState === ws.OPEN) ws.ping();
    }, 25_000);
    beat.unref();
    send(ws, { type: 'challenge', nonce, t: Date.now() });

    ws.on('message', (data) => {
      void (async () => {
        const now = Date.now();
        if (now - windowStart > 10_000) {
          windowStart = now;
          windowCount = 0;
        }
        windowCount += 1;
        if (windowCount > 40) {
          send(ws, { type: 'error', error: 'rate_limited' });
          ws.close();
          return;
        }

        let msg: Record<string, unknown>;
        try {
          msg = JSON.parse(String(data)) as Record<string, unknown>;
        } catch {
          send(ws, { type: 'error', error: 'bad_json' });
          return;
        }
        const type = String(msg.type ?? '');

        if (type === 'auth') {
          const pin = normalizePinSafe(String(msg.pin ?? ''));
          const account = await store.getAccount(pin);
          const timestamp = Number(msg.timestamp);
          const presentedNonce = String(msg.nonce ?? '');
          if (!account) {
            send(ws, { type: 'error', error: 'unknown_account' });
            return;
          }
          if (presentedNonce !== nonce) {
            send(ws, { type: 'error', error: 'auth_failed' });
            return;
          }
          const ok = verifyAuth({
            pin,
            timestamp,
            nonce: presentedNonce,
            signature: String(msg.signature ?? ''),
            identitySignPub: account.identitySignPub,
            skewMs: config.authSkewMs,
          });
          if (!ok) {
            send(ws, { type: 'error', error: 'auth_failed' });
            return;
          }
          if (!replay.remember(`ws:${pin}:${presentedNonce}:${timestamp}`, config.authSkewMs * 2)) {
            send(ws, { type: 'error', error: 'replay' });
            return;
          }
          const prev = clients.get(pin);
          if (prev && prev.socket !== ws) prev.socket.close();
          authed = pin;
          clients.set(pin, { pin, socket: ws });
          const turn = turnCredentials(config.turnSecret, pin, config.turnTtlSec);
          send(ws, {
            type: 'auth_ok',
            pin,
            turn: { urls: config.turnUrls, username: turn.username, credential: turn.credential, ttl: turn.ttl },
            iceTransportPolicy: config.iceTransportPolicy,
          });
          await deliverPending(pin, ws);
          return;
        }

        if (!authed) {
          send(ws, { type: 'error', error: 'unauthenticated' });
          return;
        }

        if (type === 'fetch_bundle') {
          let pin: string;
          try {
            pin = normalizePinSafe(String(msg.pin ?? ''));
          } catch {
            send(ws, { type: 'error', error: 'not_found' });
            return;
          }
          await store.sweepAliases();
          const bundle = await store.takeBundle(pin);
          if (!bundle) {
            send(ws, { type: 'error', error: 'not_found' });
            return;
          }
          send(ws, {
            type: 'bundle',
            pin: bundle.pin,
            identitySignPub: bundle.identitySignPub,
            identityDhPub: bundle.identityDhPub,
            signedPreKey: bundle.signedPreKey,
            oneTimePreKey: bundle.oneTimePreKeys[0],
          });
          return;
        }

        if (type === 'replenish') {
          const keys = (msg.oneTimePreKeys as { id: number; pub: string }[]) ?? [];
          await store.replenishOneTime(authed, keys);
          send(ws, { type: 'replenish_ok', count: keys.length });
          return;
        }

        if (type === 'send') {
          const id = String(msg.id ?? randomUUID());
          let requested: string;
          try {
            requested = normalizePinSafe(String(msg.to ?? ''));
          } catch {
            send(ws, { type: 'error', error: 'unknown_recipient' });
            return;
          }
          const blob = String(msg.blob ?? '');
          if (!blob || blob.length > config.maxEnvelopeBytes) {
            send(ws, { type: 'error', error: 'bad_envelope' });
            return;
          }
          await store.sweepAliases();
          const to = await store.resolvePin(requested);
          if (!to || !(await store.getAccount(to))) {
            send(ws, { type: 'error', error: 'unknown_recipient' });
            return;
          }
          await store.sweepExpired(config.envelopeTtlMs);
          await store.putEnvelope({ id, to, from: authed, blob, createdAt: Date.now() });
          const dest = clients.get(to);
          if (dest && dest.socket.readyState === dest.socket.OPEN) {
            send(dest.socket, { type: 'envelope', id, from: authed, blob });
          } else if (dest) {
            clients.delete(to);
          }
          send(ws, { type: 'sent', id });
          return;
        }

        if (type === 'ack') {
          const id = String(msg.id ?? '');
          const env = await store.getEnvelope(id);
          if (!env || env.to !== authed) {
            send(ws, { type: 'error', error: 'unknown_envelope' });
            return;
          }
          await store.deleteEnvelope(id);
          const sender = clients.get(env.from);
          if (sender) send(sender.socket, { type: 'delivered', id });
          send(ws, { type: 'ack_ok', id });
          return;
        }

        if (type === 'chat_delete') {
          let requestedPeer: string;
          try {
            requestedPeer = normalizePinSafe(String(msg.peer ?? ''));
          } catch {
            send(ws, { type: 'error', error: 'unknown_recipient' });
            return;
          }
          await store.sweepAliases();
          const peer = await store.resolvePin(requestedPeer);
          if (!peer || !(await store.getAccount(peer))) {
            send(ws, { type: 'error', error: 'unknown_recipient' });
            return;
          }
          const result = await store.recordChatDelete(authed, peer);
          send(ws, { type: 'chat_delete_ok', mutual: result.mutual, hash: result.hash });
          const dest = clients.get(peer);
          if (dest) {
            send(dest.socket, { type: 'chat_delete', from: authed, mutual: result.mutual, hash: result.hash });
          }
          if (result.mutual) {
            const self = clients.get(authed);
            if (self) send(self.socket, { type: 'pair_wiped', peer, hash: result.hash });
            if (dest) send(dest.socket, { type: 'pair_wiped', peer: authed, hash: result.hash });
          }
          return;
        }

        if (type === 'turn') {
          const turn = turnCredentials(config.turnSecret, authed, config.turnTtlSec);
          send(ws, {
            type: 'turn',
            urls: config.turnUrls,
            username: turn.username,
            credential: turn.credential,
            ttl: turn.ttl,
            iceTransportPolicy: config.iceTransportPolicy,
          });
          return;
        }

        send(ws, { type: 'error', error: 'unknown_type' });
      })();
    });

    ws.on('close', () => {
      clearInterval(beat);
      if (authed && clients.get(authed)?.socket === ws) clients.delete(authed);
    });
  });

  await store.sweepExpired(config.envelopeTtlMs);
  await store.sweepAliases();
  const sweep = setInterval(() => {
    void store.sweepExpired(config.envelopeTtlMs);
    void store.sweepAliases();
    limiter.sweep();
    replay.sweep();
  }, 5_000);
  sweep.unref();

  await new Promise<void>((resolve) => {
    server.listen(config.port, config.host, () => resolve());
  });
  const addr = server.address();
  const port = typeof addr === 'object' && addr ? addr.port : config.port;
  log('listen', { port, tls: Boolean(config.tlsCert) });

  return {
    port,
    store,
    config,
    close: async () => {
      clearInterval(sweep);
      for (const c of clients.values()) c.socket.close();
      wss.close();
      await new Promise<void>((resolve, reject) => server.close((err) => (err ? reject(err) : resolve())));
      await store.close();
    },
  };
}
