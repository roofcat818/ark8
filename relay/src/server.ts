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
  aliasRegisterMessage,
  MAX_UNREAD_RETENTION_MS,
} from '@ark8/protocol';
import { ed25519 } from '@noble/curves/ed25519.js';
import { loadConfig, type RelayConfig } from './config.js';
import { log } from './log.js';
import { RelayStore, type StoredAccount } from './store.js';
import { verifyAuth } from './auth.js';
import { turnCredentials } from './turn.js';

interface Client {
  pin: string;
  socket: WebSocket;
}

export interface RelayHandle {
  port: number;
  store: RelayStore;
  close: () => Promise<void>;
  config: RelayConfig;
}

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

function json(res: http.ServerResponse, status: number, body: unknown): void {
  const data = JSON.stringify(body);
  res.writeHead(status, {
    'content-type': 'application/json',
    'cache-control': 'no-store',
    'x-content-type-options': 'nosniff',
  });
  res.end(data);
}

function normalizePinSafe(pin: string): string {
  return formatPin(pin);
}

export async function startRelay(overrides: Partial<RelayConfig> = {}): Promise<RelayHandle> {
  const config = { ...loadConfig(), ...overrides };
  config.envelopeTtlMs = Math.min(config.envelopeTtlMs || MAX_UNREAD_RETENTION_MS, MAX_UNREAD_RETENTION_MS);
  const store = new RelayStore(config.dataDir === ':memory:' ? null : config.dataDir, config.envelopeTtlMs);
  store.seedInvites(config.inviteCodes, config.inviteSingleUse);

  const clients = new Map<string, Client>();

  const server = config.tlsCert && config.tlsKey
    ? https.createServer({ cert: fs.readFileSync(config.tlsCert), key: fs.readFileSync(config.tlsKey) }, handler)
    : http.createServer(handler);

  function handler(req: http.IncomingMessage, res: http.ServerResponse): void {
    void (async () => {
      try {
        const url = new URL(req.url ?? '/', 'http://relay.local');
        if (req.method === 'GET' && url.pathname === '/health') {
          json(res, 200, { ok: true });
          return;
        }
        if (req.method === 'GET' && url.pathname === '/v1/info') {
          json(res, 200, {
            inviteRequired: config.inviteRequired,
            turn: true,
            iceTransportPolicy: 'relay',
          });
          return;
        }
        if (req.method === 'GET' && url.pathname.startsWith('/v1/bundles/')) {
          const pin = normalizePinSafe(decodeURIComponent(url.pathname.slice('/v1/bundles/'.length)));
          const bundle = store.takeBundle(pin);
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
          const body = JSON.parse(await readBody(req, 16 * 1024)) as {
            pin: string;
            aliasPin: string;
            timestamp: number;
            signature: string;
          };
          const pin = normalizePinSafe(body.pin);
          const aliasPin = normalizePinSafe(body.aliasPin);
          const account = store.getAccount(pin);
          if (!account) {
            json(res, 404, { error: 'unknown_pin' });
            return;
          }
          if (Math.abs(Date.now() - Number(body.timestamp)) > config.authSkewMs) {
            json(res, 401, { error: 'stale_alias' });
            return;
          }
          const ok = ed25519.verify(
            b64ToBytes(body.signature),
            aliasRegisterMessage(pin, aliasPin, Number(body.timestamp)),
            b64ToBytes(account.identitySignPub),
          );
          if (!ok) {
            json(res, 401, { error: 'bad_alias_signature' });
            return;
          }
          try {
            const record = store.putAlias(aliasPin, pin, 75_000);
            json(res, 200, { aliasPin: record.aliasPin, expiresAt: record.expiresAt, ttlMs: 75_000 });
          } catch {
            json(res, 409, { error: 'alias_taken' });
          }
          return;
        }
        if (req.method === 'POST' && url.pathname === '/v1/register') {
          const body = JSON.parse(await readBody(req, 64 * 1024)) as {
            inviteCode?: string;
            pin: string;
            identitySignPub: string;
            identityDhPub: string;
            signedPreKey: { id: number; pub: string; sig: string };
            oneTimePreKeys: { id: number; pub: string }[];
          };
          if (config.inviteRequired) {
            if (!body.inviteCode || !store.consumeInvite(body.inviteCode)) {
              json(res, 403, { error: 'invite_required' });
              return;
            }
          }
          const signPub = b64ToBytes(body.identitySignPub);
          const dhPub = b64ToBytes(body.identityDhPub);
          const pin = derivePin(signPub, dhPub);
          if (normalizePinSafe(body.pin) !== pin) {
            json(res, 400, { error: 'pin_mismatch' });
            return;
          }
          const spkPub = b64ToBytes(body.signedPreKey.pub);
          const sig = b64ToBytes(body.signedPreKey.sig);
          if (!verifyBytes(signPub, signedPreKeyMessage(body.signedPreKey.id, spkPub), sig)) {
            json(res, 400, { error: 'bad_prekey_signature' });
            return;
          }
          const existing = store.getAccount(pin);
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
          store.putAccount(account);
          log('register', { ok: true });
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

  function deliverPending(pin: string, ws: WebSocket): void {
    for (const env of store.envelopesFor(pin)) {
      send(ws, { type: 'envelope', id: env.id, from: env.from, blob: env.blob });
    }
  }

  wss.on('connection', (ws) => {
    let authed: string | null = null;
    const nonce = randomUUID();
    send(ws, { type: 'challenge', nonce, t: Date.now() });

    ws.on('message', (data) => {
      void (async () => {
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
          const account = store.getAccount(pin);
          if (!account) {
            send(ws, { type: 'error', error: 'unknown_pin' });
            return;
          }
          const ok = verifyAuth({
            pin,
            timestamp: Number(msg.timestamp),
            nonce: String(msg.nonce ?? nonce),
            signature: String(msg.signature ?? ''),
            identitySignPub: account.identitySignPub,
            skewMs: config.authSkewMs,
          });
          if (!ok) {
            send(ws, { type: 'error', error: 'auth_failed' });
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
            iceTransportPolicy: 'relay',
          });
          deliverPending(pin, ws);
          log('auth', { ok: true });
          return;
        }

        if (!authed) {
          send(ws, { type: 'error', error: 'unauthenticated' });
          return;
        }

        if (type === 'fetch_bundle') {
          const pin = normalizePinSafe(String(msg.pin ?? ''));
          store.sweepAliases();
          const bundle = store.takeBundle(pin);
          if (!bundle) {
            send(ws, { type: 'error', error: 'not_found', pin });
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
          store.replenishOneTime(authed, keys);
          send(ws, { type: 'replenish_ok', count: keys.length });
          return;
        }

        if (type === 'send') {
          const id = String(msg.id ?? randomUUID());
          const to = normalizePinSafe(String(msg.to ?? ''));
          const blob = String(msg.blob ?? '');
          if (!blob || blob.length > config.maxEnvelopeBytes) {
            send(ws, { type: 'error', error: 'bad_envelope' });
            return;
          }
          if (!store.getAccount(to)) {
            send(ws, { type: 'error', error: 'unknown_recipient' });
            return;
          }
          store.sweepExpired(config.envelopeTtlMs);
          store.putEnvelope({ id, to, from: authed, blob, createdAt: Date.now() });
          const dest = clients.get(to);
          if (dest) {
            send(dest.socket, { type: 'envelope', id, from: authed, blob });
          }
          send(ws, { type: 'sent', id });
          log('envelope_queued', { online: Boolean(dest) });
          return;
        }

        if (type === 'ack') {
          const id = String(msg.id ?? '');
          const env = store.getEnvelope(id);
          if (!env || env.to !== authed) {
            send(ws, { type: 'error', error: 'unknown_envelope' });
            return;
          }
          store.deleteEnvelope(id);
          const sender = clients.get(env.from);
          if (sender) send(sender.socket, { type: 'delivered', id });
          send(ws, { type: 'ack_ok', id });
          log('envelope_deleted', { ok: true });
          return;
        }

        if (type === 'chat_delete') {
          const peer = normalizePinSafe(String(msg.peer ?? ''));
          if (!store.getAccount(peer)) {
            send(ws, { type: 'error', error: 'unknown_recipient' });
            return;
          }
          const result = store.recordChatDelete(authed, peer);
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
          log('chat_delete', { mutual: result.mutual });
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
            iceTransportPolicy: 'relay',
          });
          return;
        }

        send(ws, { type: 'error', error: 'unknown_type' });
      })();
    });

    ws.on('close', () => {
      if (authed && clients.get(authed)?.socket === ws) clients.delete(authed);
    });
  });

  store.sweepExpired(config.envelopeTtlMs);
  store.sweepAliases();
  const sweep = setInterval(() => {
    store.sweepExpired(config.envelopeTtlMs);
    store.sweepAliases();
  }, 30_000);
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
    },
  };
}
