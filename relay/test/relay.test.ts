import { describe, it, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { WebSocket } from 'ws';
import {
  generateIdentity,
  generateLocalPreKeys,
  bytesToB64,
  signBytes,
  authChallengeMessage,
  bodyHashHex,
  signedRequestMessage,
  startSessionAlice,
  startSessionBob,
  encryptPayload,
  decryptPayload,
  OfflineOutbox,
  MemoryOutboxStore,
  type PreKeyBundlePublic,
  type InnerPayload,
} from '@ark8/protocol';
import { startRelay, type RelayHandle } from '../src/server.js';
import { loadConfig } from '../src/config.js';

function onceMessage(ws: WebSocket): Promise<Record<string, unknown>> {
  return new Promise((resolve, reject) => {
    const onMsg = (data: WebSocket.RawData) => {
      cleanup();
      resolve(JSON.parse(String(data)) as Record<string, unknown>);
    };
    const onErr = (err: Error) => {
      cleanup();
      reject(err);
    };
    const cleanup = () => {
      ws.off('message', onMsg);
      ws.off('error', onErr);
    };
    ws.on('message', onMsg);
    ws.on('error', onErr);
  });
}

class Inbox {
  private q: Record<string, unknown>[] = [];
  private waiters: Array<(m: Record<string, unknown>) => void> = [];
  constructor(ws: WebSocket) {
    ws.on('message', (data) => {
      const msg = JSON.parse(String(data)) as Record<string, unknown>;
      const w = this.waiters.shift();
      if (w) w(msg);
      else this.q.push(msg);
    });
  }
  next(): Promise<Record<string, unknown>> {
    const existing = this.q.shift();
    if (existing) return Promise.resolve(existing);
    return new Promise((resolve) => this.waiters.push(resolve));
  }
  async expect(type: string): Promise<Record<string, unknown>> {
    const msg = await this.next();
    assert.equal(msg.type, type, JSON.stringify(msg));
    return msg;
  }
}

async function register(
  port: number,
  invite: string | undefined,
  identity = generateIdentity(),
  pre = generateLocalPreKeys(identity, 5),
) {
  const payload = JSON.stringify({
    inviteCode: invite,
    pin: identity.pin,
    identitySignPub: bytesToB64(identity.sign.publicKey),
    identityDhPub: bytesToB64(identity.dh.publicKey),
    signedPreKey: {
      id: pre.signed.id,
      pub: bytesToB64(pre.signed.publicKey),
      sig: bytesToB64(pre.signed.signature),
    },
    oneTimePreKeys: pre.oneTime.map((k) => ({ id: k.id, pub: bytesToB64(k.publicKey) })),
  });
  const timestamp = Date.now();
  const signature = bytesToB64(signBytes(identity, signedRequestMessage('POST', '/v1/register', timestamp, bodyHashHex(payload))));
  const res = await fetch(`http://127.0.0.1:${port}/v1/register`, {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      'x-ark8-timestamp': String(timestamp),
      'x-ark8-signature': signature,
    },
    body: payload,
  });
  return { res, identity, pre, body: await res.json() as Record<string, unknown>, payload, timestamp, signature };
}

async function connectAuthed(port: number, identity: ReturnType<typeof generateIdentity>) {
  const ws = new WebSocket(`ws://127.0.0.1:${port}/v1/ws`);
  const inbox = new Inbox(ws);
  await new Promise<void>((resolve, reject) => {
    ws.once('open', () => resolve());
    ws.once('error', reject);
  });
  const challenge = await inbox.expect('challenge');
  const timestamp = Date.now();
  const nonce = String(challenge.nonce);
  const signature = bytesToB64(signBytes(identity, authChallengeMessage(identity.pin, timestamp, nonce)));
  ws.send(JSON.stringify({ type: 'auth', pin: identity.pin, timestamp, nonce, signature }));
  const ok = await inbox.expect('auth_ok');
  return { ws, inbox, ok };
}

describe('gif channel proxy', () => {
  it('returns live trending GIF urls or an empty live list, and always rejects blocked hosts', async () => {
    const relay = await startRelay({
      host: '127.0.0.1',
      port: 0,
      dataDir: ':memory:',
      inviteRequired: false,
      inviteCodes: [],
    });
    try {
      const trending = await fetch(`http://127.0.0.1:${relay.port}/v1/gifs/trending`);
      assert.equal(trending.status, 200);
      const body = (await trending.json()) as { items: { url: string }[]; source: string };
      assert.equal(Array.isArray(body.items), true);
      if (body.items.length > 0) {
        const media = await fetch(`http://127.0.0.1:${relay.port}/v1/gifs/media?url=${encodeURIComponent(body.items[0]!.url)}`);
        assert.equal(media.status, 200);
        const bytes = new Uint8Array(await media.arrayBuffer());
        const sig = String.fromCharCode(bytes[0]!, bytes[1]!, bytes[2]!, bytes[3]!, bytes[4]!, bytes[5]!);
        assert.equal(sig === 'GIF87a' || sig === 'GIF89a', true);
        assert.equal(bytes.length > 6, true);
      }
      const blocked = await fetch(`http://127.0.0.1:${relay.port}/v1/gifs/media?url=${encodeURIComponent('https://example.com/x.gif')}`);
      assert.equal(blocked.status, 400);
    } finally {
      await relay.close();
    }
  });
});

describe('relay config and health', () => {
  it('reads Render PORT and defaults invite gating off', () => {
    const render = loadConfig({ PORT: '10000' });
    assert.equal(render.port, 10000);
    assert.equal(render.inviteRequired, false);
    assert.equal(render.maxEnvelopeBytes, 8 * 1024 * 1024);
    assert.equal(render.iceTransportPolicy, 'all');
    assert.deepEqual(render.turnUrls, [
      'stun:stun.l.google.com:19302',
      'stun:stun1.l.google.com:19302',
      'stun:stun.cloudflare.com:3478',
    ]);

    const explicit = loadConfig({ RELAY_PORT: '8443', PORT: '10000', INVITE_REQUIRED: 'true' });
    assert.equal(explicit.port, 8443);
    assert.equal(explicit.inviteRequired, true);
  });

  it('returns 200 JSON from GET /health', async () => {
    const relay = await startRelay({
      host: '127.0.0.1',
      port: 0,
      dataDir: ':memory:',
      inviteRequired: false,
      inviteCodes: [],
    });
    const res = await fetch(`http://127.0.0.1:${relay.port}/health`);
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), { ok: true, store: 'sqlite' });
    assert.equal(res.headers.get('cache-control'), 'no-store');
    assert.equal(res.headers.get('x-content-type-options'), 'nosniff');
    assert.equal(res.headers.get('referrer-policy'), 'no-referrer');
    assert.equal(res.headers.get('x-frame-options'), 'DENY');
    await relay.close();
  });
});

describe('relay invite gate', () => {
  let relay: RelayHandle;
  before(async () => {
    relay = await startRelay({
      host: '127.0.0.1',
      port: 0,
      dataDir: ':memory:',
      inviteRequired: true,
      inviteCodes: ['ARK8-OK', 'ONCE-ONLY'],
      inviteSingleUse: false,
      turnSecret: 'test-turn',
      turnUrls: ['turn:127.0.0.1:3478'],
    });
  });
  after(async () => {
    await relay.close();
  });

  it('rejects registration without a valid invite code', async () => {
    const denied = await register(relay.port, undefined);
    assert.equal(denied.res.status, 403);
    const bad = await register(relay.port, 'NOPE');
    assert.equal(bad.res.status, 403);
  });

  it('accepts registration with a valid invite code', async () => {
    const ok = await register(relay.port, 'ARK8-OK');
    assert.equal(ok.res.status, 200);
    assert.equal(ok.body.registered, true);
  });
});

describe('relay delivery and deletion', () => {
  let relay: RelayHandle;
  before(async () => {
    relay = await startRelay({
      host: '127.0.0.1',
      port: 0,
      dataDir: ':memory:',
      inviteRequired: true,
      inviteCodes: ['ARK8-OK'],
      inviteSingleUse: false,
      turnSecret: 'test-turn',
      turnUrls: ['turn:127.0.0.1:3478'],
    });
  });
  after(async () => {
    await relay.close();
  });

  it('stores only ciphertext, delivers, and deletes on ACK', async () => {
    const aliceReg = await register(relay.port, 'ARK8-OK');
    const bobReg = await register(relay.port, 'ARK8-OK');
    assert.equal(aliceReg.res.status, 200);
    assert.equal(bobReg.res.status, 200);

    const alice = await connectAuthed(relay.port, aliceReg.identity);
    const bob = await connectAuthed(relay.port, bobReg.identity);
    assert.equal(alice.ok.iceTransportPolicy, 'all');
    assert.equal((alice.ok.turn as { urls: string[] }).urls.some((u) => u.includes('127.0.0.1')), false);

    alice.ws.send(JSON.stringify({ type: 'fetch_bundle', pin: bobReg.identity.pin }));
    const bundleMsg = await alice.inbox.expect('bundle');
    const bundle: PreKeyBundlePublic = {
      pin: String(bundleMsg.pin),
      identitySignPub: String(bundleMsg.identitySignPub),
      identityDhPub: String(bundleMsg.identityDhPub),
      signedPreKey: bundleMsg.signedPreKey as PreKeyBundlePublic['signedPreKey'],
      oneTimePreKey: bundleMsg.oneTimePreKey as PreKeyBundlePublic['oneTimePreKey'],
    };

    const started = startSessionAlice(aliceReg.identity, bundle);
    const payload: InnerPayload = { type: 'text', id: 'm1', sentAt: Date.now(), body: 'secret hello' };
    const envelope = encryptPayload(aliceReg.identity, bobReg.identity.pin, started.session, payload, started.x3dh);
    const blob = Buffer.from(JSON.stringify(envelope), 'utf8').toString('base64url');
    assert.equal(blob.includes('secret hello'), false);

    alice.ws.send(JSON.stringify({ type: 'send', id: 'env-1', to: bobReg.identity.pin, blob }));
    await alice.inbox.expect('sent');
    assert.equal(await relay.store.envelopeCount(), 1);
    const stored = await relay.store.getEnvelope('env-1');
    assert.ok(stored);
    assert.equal(stored!.blob.includes('secret hello'), false);

    const incoming = await bob.inbox.expect('envelope');
    assert.equal(incoming.id, 'env-1');
    const decoded = JSON.parse(Buffer.from(String(incoming.blob), 'base64url').toString('utf8'));
    const bobSession = startSessionBob(bobReg.identity, bobReg.pre, decoded);
    const got = decryptPayload(bobSession, decoded);
    assert.equal(got.body, 'secret hello');

    bob.ws.send(JSON.stringify({ type: 'ack', id: 'env-1' }));
    await bob.inbox.expect('ack_ok');
    await alice.inbox.expect('delivered');
    assert.equal(await relay.store.envelopeCount(), 0);
    assert.equal(await relay.store.getEnvelope('env-1'), undefined);

    alice.ws.close();
    bob.ws.close();
  });

  it('holds envelopes for offline recipients and flushes an outbox on reconnect', async () => {
    const aliceReg = await register(relay.port, 'ARK8-OK');
    const bobReg = await register(relay.port, 'ARK8-OK');
    const alice = await connectAuthed(relay.port, aliceReg.identity);

    const outbox = new OfflineOutbox(new MemoryOutboxStore());
    outbox.enqueue({
      id: 'off-1',
      toPin: bobReg.identity.pin,
      blob: Buffer.from('offline-cipher').toString('base64url'),
      createdAt: Date.now(),
    });

    await outbox.flush(async (item) => {
      alice.ws.send(JSON.stringify({ type: 'send', id: item.id, to: item.toPin, blob: item.blob }));
      await alice.inbox.expect('sent');
    });
    assert.equal(outbox.pending().length, 0);
    assert.equal((await relay.store.envelopeCount()) >= 1, true);

    const bob = await connectAuthed(relay.port, bobReg.identity);
    const incoming = await bob.inbox.expect('envelope');
    assert.equal(incoming.id, 'off-1');
    bob.ws.send(JSON.stringify({ type: 'ack', id: 'off-1' }));
    await bob.inbox.expect('ack_ok');
    assert.equal(await relay.store.getEnvelope('off-1'), undefined);

    alice.ws.close();
    bob.ws.close();
  });
});

describe('relay without invite gate', () => {
  it('allows registration when inviteRequired is false', async () => {
    const relay = await startRelay({
      host: '127.0.0.1',
      port: 0,
      dataDir: ':memory:',
      inviteRequired: false,
      inviteCodes: [],
    });
    const ok = await register(relay.port, undefined);
    assert.equal(ok.res.status, 200);
    await relay.close();
  });
});

describe('relay 8-day unread envelope retention', () => {
  it('clamps configured TTL to 8 days and purges expired envelopes so they cannot be read', async () => {
    const relay = await startRelay({
      host: '127.0.0.1',
      port: 0,
      dataDir: ':memory:',
      inviteRequired: false,
      inviteCodes: [],
      envelopeTtlMs: 14 * 24 * 60 * 60 * 1000,
    });
    assert.equal(relay.config.envelopeTtlMs, 8 * 86_400_000);

    const aliceReg = await register(relay.port, undefined);
    const bobReg = await register(relay.port, undefined);
    const keptId = 'kept-env';
    await relay.store.putEnvelope({
      id: keptId,
      to: bobReg.identity.pin,
      from: aliceReg.identity.pin,
      blob: 'cipher',
      createdAt: Date.now() - 7 * 86_400_000,
    });
    assert.equal((await relay.store.getEnvelope(keptId))?.id, keptId);

    const staleId = 'stale-env';
    await relay.store.putEnvelope({
      id: staleId,
      to: bobReg.identity.pin,
      from: aliceReg.identity.pin,
      blob: 'cipher',
      createdAt: Date.now() - 8 * 86_400_000 - 5_000,
    });
    assert.equal(await relay.store.getEnvelope(staleId), undefined);
    await relay.close();
  });
});

describe('relay mutual chat deletion', () => {
  it('records a single-side tombstone and fully purges pair envelopes on mutual delete', async () => {
    const relay = await startRelay({
      host: '127.0.0.1',
      port: 0,
      dataDir: ':memory:',
      inviteRequired: true,
      inviteCodes: ['ARK8-OK'],
    });
    const aliceReg = await register(relay.port, 'ARK8-OK');
    const bobReg = await register(relay.port, 'ARK8-OK');
    const alice = await connectAuthed(relay.port, aliceReg.identity);
    const bob = await connectAuthed(relay.port, bobReg.identity);

    alice.ws.send(JSON.stringify({
      type: 'send',
      id: 'pair-env',
      to: bobReg.identity.pin,
      blob: Buffer.from('cipher-pair').toString('base64url'),
    }));
    await alice.inbox.expect('sent');
    await bob.inbox.expect('envelope');
    assert.equal((await relay.store.getEnvelope('pair-env'))?.id, 'pair-env');

    alice.ws.send(JSON.stringify({ type: 'chat_delete', peer: bobReg.identity.pin }));
    const aliceAck = await alice.inbox.expect('chat_delete_ok');
    assert.equal(aliceAck.mutual, false);
    const bobNotice = await bob.inbox.expect('chat_delete');
    assert.equal(bobNotice.mutual, false);
    assert.ok(await relay.store.getTombstone(aliceReg.identity.pin, bobReg.identity.pin));
    assert.equal((await relay.store.getEnvelope('pair-env'))?.id, 'pair-env');

    bob.ws.send(JSON.stringify({ type: 'chat_delete', peer: aliceReg.identity.pin }));
    const bobAck = await bob.inbox.expect('chat_delete_ok');
    assert.equal(bobAck.mutual, true);
    await alice.inbox.expect('chat_delete');
    await alice.inbox.expect('pair_wiped');
    await bob.inbox.expect('pair_wiped');
    assert.equal(await relay.store.getEnvelope('pair-env'), undefined);
    assert.equal((await relay.store.envelopesBetween(aliceReg.identity.pin, bobReg.identity.pin)).length, 0);
    assert.equal(await relay.store.getTombstone(aliceReg.identity.pin, bobReg.identity.pin), undefined);

    alice.ws.close();
    bob.ws.close();
    await relay.close();
  });
});

describe('relay rotating contact aliases', () => {
  it('maps a 60s alias PIN to the permanent identity bundle and rejects expired aliases', async () => {
    const relay = await startRelay({
      host: '127.0.0.1',
      port: 0,
      dataDir: ':memory:',
      inviteRequired: false,
      inviteCodes: [],
    });
    const registered = await register(relay.port, undefined);
    const aliasPin = '7K4M-9X2P';
    const aliasBody = JSON.stringify({ pin: registered.identity.pin, aliasPin });
    const timestamp = Date.now();
    const signature = bytesToB64(signBytes(registered.identity, signedRequestMessage('POST', '/v1/alias', timestamp, bodyHashHex(aliasBody))));
    const created = await fetch(`http://127.0.0.1:${relay.port}/v1/alias`, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        'x-ark8-timestamp': String(timestamp),
        'x-ark8-signature': signature,
      },
      body: aliasBody,
    });
    assert.equal(created.status, 200);

    const live = await fetch(`http://127.0.0.1:${relay.port}/v1/bundles/${aliasPin}`);
    assert.equal(live.status, 200);
    const bundle = await live.json() as { pin: string };
    assert.equal(bundle.pin, registered.identity.pin);

    await relay.store.putAlias(aliasPin, registered.identity.pin, 1, Date.now() - 10);
    const expired = await fetch(`http://127.0.0.1:${relay.port}/v1/bundles/${aliasPin}`);
    const missing = await fetch(`http://127.0.0.1:${relay.port}/v1/bundles/0000-0000`);
    assert.equal(expired.status, 404);
    assert.equal(missing.status, 404);
    assert.deepEqual(await expired.json(), { error: 'not_found' });
    assert.deepEqual(await missing.json(), { error: 'not_found' });

    const permanent = await fetch(`http://127.0.0.1:${relay.port}/v1/bundles/${registered.identity.pin}`);
    assert.equal(permanent.status, 200);
    await relay.close();
  });
});

describe('relay security invariants', () => {
  it('rejects unsigned registration, bad signatures, and replayed signed requests', async () => {
    const relay = await startRelay({
      host: '127.0.0.1',
      port: 0,
      dataDir: ':memory:',
      inviteRequired: false,
      inviteCodes: [],
    });
    const identity = generateIdentity();
    const pre = generateLocalPreKeys(identity, 2);
    const unsigned = await fetch(`http://127.0.0.1:${relay.port}/v1/register`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        pin: identity.pin,
        identitySignPub: bytesToB64(identity.sign.publicKey),
        identityDhPub: bytesToB64(identity.dh.publicKey),
        signedPreKey: {
          id: pre.signed.id,
          pub: bytesToB64(pre.signed.publicKey),
          sig: bytesToB64(pre.signed.signature),
        },
        oneTimePreKeys: pre.oneTime.map((k) => ({ id: k.id, pub: bytesToB64(k.publicKey) })),
      }),
    });
    assert.equal(unsigned.status, 401);

    const ok = await register(relay.port, undefined, identity, pre);
    assert.equal(ok.res.status, 200);

    const replayed = await fetch(`http://127.0.0.1:${relay.port}/v1/register`, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        'x-ark8-timestamp': String(ok.timestamp),
        'x-ark8-signature': ok.signature,
      },
      body: ok.payload,
    });
    assert.equal(replayed.status, 401);
    assert.equal((await replayed.json() as { error: string }).error, 'replay');

    const other = generateIdentity();
    const badSig = await fetch(`http://127.0.0.1:${relay.port}/v1/alias`, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        'x-ark8-timestamp': String(Date.now()),
        'x-ark8-signature': bytesToB64(signBytes(other, signedRequestMessage('POST', '/v1/alias', Date.now(), bodyHashHex('{}')))),
      },
      body: JSON.stringify({ pin: identity.pin, aliasPin: '7K4M-9X2P' }),
    });
    assert.equal(badSig.status, 401);
    await relay.close();
  });

  it('emits only lifecycle logs and never writes PINs or addresses', async () => {
    const chunks: string[] = [];
    const original = process.stdout.write.bind(process.stdout);
    process.stdout.write = ((chunk: string | Uint8Array, ...args: unknown[]) => {
      chunks.push(String(chunk));
      return original(chunk as never, ...(args as []));
    }) as typeof process.stdout.write;
    try {
      const relay = await startRelay({
        host: '127.0.0.1',
        port: 0,
        dataDir: ':memory:',
        inviteRequired: false,
        inviteCodes: [],
      });
      const registered = await register(relay.port, undefined);
      await fetch(`http://127.0.0.1:${relay.port}/v1/bundles/${registered.identity.pin}`);
      await relay.close();
      const text = chunks.filter((line) => line.trim().startsWith('{')).join('');
      assert.equal(text.includes(registered.identity.pin), false);
      assert.equal(/"event":"(register|auth|envelope_queued|envelope_deleted|chat_delete)"/.test(text), false);
      assert.match(text, /"event":"listen"/);
      assert.equal(/127\.0\.0\.1|x-forwarded-for/i.test(text), false);
    } finally {
      process.stdout.write = original;
    }
  });
});

void onceMessage;
