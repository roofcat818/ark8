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
  type Identity,
  type PreKeyBundlePublic,
  type InnerPayload,
  type SessionState,
} from '@ark8/protocol';
import { startRelay, type RelayHandle } from '../src/server.js';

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
    const deadline = Date.now() + 5_000;
    while (Date.now() < deadline) {
      const msg = await this.next();
      if (msg.type === type) return msg;
    }
    throw new Error(`timeout waiting for ${type}`);
  }
}

async function register(port: number, identity = generateIdentity(), pre = generateLocalPreKeys(identity, 8)) {
  const payload = JSON.stringify({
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
  assert.equal(res.status, 200);
  return { identity, pre };
}

async function connectAuthed(port: number, identity: Identity) {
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
  await inbox.expect('auth_ok');
  return { ws, inbox };
}

async function registerAlias(port: number, identity: Identity, aliasPin: string) {
  const body = JSON.stringify({ pin: identity.pin, aliasPin });
  const timestamp = Date.now();
  const signature = bytesToB64(signBytes(identity, signedRequestMessage('POST', '/v1/alias', timestamp, bodyHashHex(body))));
  const res = await fetch(`http://127.0.0.1:${port}/v1/alias`, {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      'x-ark8-timestamp': String(timestamp),
      'x-ark8-signature': signature,
    },
    body,
  });
  assert.equal(res.status, 200);
  return await res.json() as { aliasPin: string; expiresAt: number; ttlMs: number };
}

async function fetchBundle(port: number, pin: string): Promise<PreKeyBundlePublic> {
  const res = await fetch(`http://127.0.0.1:${port}/v1/bundles/${pin}`);
  assert.equal(res.status, 200, `bundle lookup failed for ${pin}`);
  const body = await res.json() as Record<string, unknown>;
  return {
    pin: String(body.pin),
    identitySignPub: String(body.identitySignPub),
    identityDhPub: String(body.identityDhPub),
    signedPreKey: body.signedPreKey as PreKeyBundlePublic['signedPreKey'],
    oneTimePreKey: body.oneTimePreKey as PreKeyBundlePublic['oneTimePreKey'],
  };
}

function encodeBlob(envelope: unknown): string {
  return Buffer.from(JSON.stringify(envelope), 'utf8').toString('base64url');
}

function decodeBlob(blob: string) {
  return JSON.parse(Buffer.from(blob, 'base64url').toString('utf8'));
}

async function sendPayload(
  ws: WebSocket,
  inbox: Inbox,
  from: Identity,
  toPin: string,
  session: SessionState,
  payload: InnerPayload,
  x3dh?: ReturnType<typeof startSessionAlice>['x3dh'],
) {
  const envelope = encryptPayload(from, toPin, session, payload, x3dh);
  const blob = encodeBlob(envelope);
  if (payload.body) {
    const decoded = Buffer.from(blob, 'base64url').toString('utf8');
    assert.equal(decoded.includes(`"body":"${payload.body}"`), false);
  }
  ws.send(JSON.stringify({ type: 'send', id: payload.id, to: toPin, blob }));
  await inbox.expect('sent');
}

describe('two-client pairing and bidirectional E2EE delivery', () => {
  let relay: RelayHandle;
  before(async () => {
    relay = await startRelay({
      host: '127.0.0.1',
      port: 0,
      dataDir: ':memory:',
      inviteRequired: false,
      inviteCodes: [],
      turnSecret: 'test-turn',
      turnUrls: ['turn:127.0.0.1:3478'],
    });
  });
  after(async () => {
    await relay.close();
  });

  it('requests, accepts, and delivers both directions after alias rotation', async () => {
    const aliceReg = await register(relay.port);
    const bobReg = await register(relay.port);
    const alice = await connectAuthed(relay.port, aliceReg.identity);
    const bob = await connectAuthed(relay.port, bobReg.identity);

    const firstAlias = '7K4M-9X2P';
    const created = await registerAlias(relay.port, bobReg.identity, firstAlias);
    assert.equal(created.aliasPin, firstAlias);
    assert.ok(created.expiresAt > Date.now());

    const lookedUp = await fetchBundle(relay.port, firstAlias);
    assert.equal(lookedUp.pin, bobReg.identity.pin);
    assert.equal(lookedUp.identitySignPub, bytesToB64(bobReg.identity.sign.publicKey));

    const aliceToBob = startSessionAlice(aliceReg.identity, lookedUp);
    const request: InnerPayload = {
      type: 'contact_request',
      id: 'req-a',
      sentAt: Date.now(),
      body: 'Alice',
      characterId: 'ark8_char_2',
      status: 'available',
      pin: aliceReg.identity.pin,
      identitySignPub: bytesToB64(aliceReg.identity.sign.publicKey),
      identityDhPub: bytesToB64(aliceReg.identity.dh.publicKey),
    };
    await sendPayload(alice.ws, alice.inbox, aliceReg.identity, lookedUp.pin, aliceToBob.session, request, aliceToBob.x3dh);

    const requestEnv = await bob.inbox.expect('envelope');
    assert.equal(requestEnv.from, aliceReg.identity.pin);
    const requestDecoded = decodeBlob(String(requestEnv.blob));
    const bobSession = startSessionBob(bobReg.identity, bobReg.pre, requestDecoded);
    const requestGot = decryptPayload(bobSession, requestDecoded);
    assert.equal(requestGot.type, 'contact_request');
    assert.equal(requestGot.body, 'Alice');
    assert.equal(requestGot.pin, aliceReg.identity.pin);
    assert.equal(requestGot.identitySignPub, bytesToB64(aliceReg.identity.sign.publicKey));
    bob.ws.send(JSON.stringify({ type: 'ack', id: 'req-a' }));
    await bob.inbox.expect('ack_ok');

    const accept: InnerPayload = {
      type: 'contact_accept',
      id: 'acc-b',
      sentAt: Date.now(),
      body: 'Bob',
      characterId: 'ark8_char_3',
      pin: bobReg.identity.pin,
      identitySignPub: bytesToB64(bobReg.identity.sign.publicKey),
      identityDhPub: bytesToB64(bobReg.identity.dh.publicKey),
    };
    await sendPayload(bob.ws, bob.inbox, bobReg.identity, aliceReg.identity.pin, bobSession, accept);
    const acceptEnv = await alice.inbox.expect('envelope');
    const acceptGot = decryptPayload(aliceToBob.session, decodeBlob(String(acceptEnv.blob)));
    assert.equal(acceptGot.type, 'contact_accept');
    assert.equal(acceptGot.body, 'Bob');
    alice.ws.send(JSON.stringify({ type: 'ack', id: 'acc-b' }));
    await alice.inbox.expect('ack_ok');

    const reply: InnerPayload = { type: 'text', id: 'reply-b', sentAt: Date.now(), body: 'hello alice' };
    await sendPayload(bob.ws, bob.inbox, bobReg.identity, aliceReg.identity.pin, bobSession, reply);

    const replyEnv = await alice.inbox.expect('envelope');
    const replyGot = decryptPayload(aliceToBob.session, decodeBlob(String(replyEnv.blob)));
    assert.equal(replyGot.body, 'hello alice');
    alice.ws.send(JSON.stringify({ type: 'ack', id: 'reply-b' }));
    await alice.inbox.expect('ack_ok');

    const follow: InnerPayload = { type: 'text', id: 'follow-a', sentAt: Date.now(), body: 'still here' };
    await sendPayload(alice.ws, alice.inbox, aliceReg.identity, bobReg.identity.pin, aliceToBob.session, follow);
    const followEnv = await bob.inbox.expect('envelope');
    const followGot = decryptPayload(bobSession, decodeBlob(String(followEnv.blob)));
    assert.equal(followGot.body, 'still here');
    bob.ws.send(JSON.stringify({ type: 'ack', id: 'follow-a' }));
    await bob.inbox.expect('ack_ok');

    const secondAlias = '9X2P-7K4M';
    await registerAlias(relay.port, bobReg.identity, secondAlias);
    const rotated = await fetchBundle(relay.port, secondAlias);
    assert.equal(rotated.pin, bobReg.identity.pin);
    const expiredFirst = await fetch(`http://127.0.0.1:${relay.port}/v1/bundles/${firstAlias}`);
    assert.equal(expiredFirst.status, 404);

    const afterRotate: InnerPayload = { type: 'text', id: 'after-rotate', sentAt: Date.now(), body: 'after pin rotate' };
    alice.ws.send(JSON.stringify({
      type: 'send',
      id: afterRotate.id,
      to: bobReg.identity.pin,
      blob: encodeBlob(encryptPayload(aliceReg.identity, bobReg.identity.pin, aliceToBob.session, afterRotate)),
    }));
    await alice.inbox.expect('sent');
    const afterEnv = await bob.inbox.expect('envelope');
    const afterGot = decryptPayload(bobSession, decodeBlob(String(afterEnv.blob)));
    assert.equal(afterGot.body, 'after pin rotate');

    const viaAlias: InnerPayload = { type: 'text', id: 'via-alias', sentAt: Date.now(), body: 'alias route' };
    alice.ws.send(JSON.stringify({
      type: 'send',
      id: viaAlias.id,
      to: secondAlias,
      blob: encodeBlob(encryptPayload(aliceReg.identity, bobReg.identity.pin, aliceToBob.session, viaAlias)),
    }));
    await alice.inbox.expect('sent');
    const aliasEnv = await bob.inbox.expect('envelope');
    const aliasGot = decryptPayload(bobSession, decodeBlob(String(aliasEnv.blob)));
    assert.equal(aliasGot.body, 'alias route');

    alice.ws.close();
    bob.ws.close();
  });

  it('delivers a contact request to a rotating alias while the peer is offline and reconnecting', async () => {
    const aliceReg = await register(relay.port);
    const bobReg = await register(relay.port);
    const aliasPin = '3K7M-2P9X';
    await registerAlias(relay.port, bobReg.identity, aliasPin);

    const lookedUp = await fetchBundle(relay.port, aliasPin);
    assert.equal(lookedUp.pin, bobReg.identity.pin);

    const alice = await connectAuthed(relay.port, aliceReg.identity);
    const session = startSessionAlice(aliceReg.identity, lookedUp);
    const request: InnerPayload = {
      type: 'contact_request',
      id: 'offline-req',
      sentAt: Date.now(),
      body: 'Alice',
      pin: aliceReg.identity.pin,
      identitySignPub: bytesToB64(aliceReg.identity.sign.publicKey),
      identityDhPub: bytesToB64(aliceReg.identity.dh.publicKey),
    };
    await sendPayload(alice.ws, alice.inbox, aliceReg.identity, aliasPin, session.session, request, session.x3dh);
    assert.equal((await relay.store.getEnvelope('offline-req'))?.to, bobReg.identity.pin);

    const bob = await connectAuthed(relay.port, bobReg.identity);
    const incoming = await bob.inbox.expect('envelope');
    assert.equal(incoming.id, 'offline-req');
    const decoded = decodeBlob(String(incoming.blob));
    const bobSession = startSessionBob(bobReg.identity, bobReg.pre, decoded);
    const got = decryptPayload(bobSession, decoded);
    assert.equal(got.type, 'contact_request');
    assert.equal(got.body, 'Alice');
    bob.ws.send(JSON.stringify({ type: 'ack', id: 'offline-req' }));
    await bob.inbox.expect('ack_ok');

    const accept: InnerPayload = { type: 'contact_accept', id: 'offline-acc', sentAt: Date.now(), body: 'Bob' };
    await sendPayload(bob.ws, bob.inbox, bobReg.identity, aliceReg.identity.pin, bobSession, accept);
    const acceptEnv = await alice.inbox.expect('envelope');
    const acceptGot = decryptPayload(session.session, decodeBlob(String(acceptEnv.blob)));
    assert.equal(acceptGot.type, 'contact_accept');

    const wink: InnerPayload = { type: 'wink', id: 'wink-a', sentAt: Date.now(), body: 'kiss', characterId: 'ark8_char_2' };
    await sendPayload(alice.ws, alice.inbox, aliceReg.identity, bobReg.identity.pin, session.session, wink);
    const winkEnv = await bob.inbox.expect('envelope');
    assert.equal(decryptPayload(bobSession, decodeBlob(String(winkEnv.blob))).body, 'kiss');

    const winkBack: InnerPayload = { type: 'wink', id: 'wink-b', sentAt: Date.now(), body: 'hug', characterId: 'ark8_char_3' };
    await sendPayload(bob.ws, bob.inbox, bobReg.identity, aliceReg.identity.pin, bobSession, winkBack);
    const winkBackEnv = await alice.inbox.expect('envelope');
    assert.equal(decryptPayload(session.session, decodeBlob(String(winkBackEnv.blob))).body, 'hug');

    const voice: InnerPayload = { type: 'voice_note', id: 'voice-a', sentAt: Date.now(), body: 'VOICE', mediaMime: 'audio/mp4', mediaB64: 'AAAA', durationMs: 1800 };
    await sendPayload(alice.ws, alice.inbox, aliceReg.identity, bobReg.identity.pin, session.session, voice);
    const voiceEnv = await bob.inbox.expect('envelope');
    assert.equal(decryptPayload(bobSession, decodeBlob(String(voiceEnv.blob))).durationMs, 1800);

    const photo: InnerPayload = { type: 'photo', id: 'photo-b', sentAt: Date.now(), body: 'PHOTO', mediaMime: 'image/jpeg', mediaB64: 'AAAA', viewOnce: true };
    await sendPayload(bob.ws, bob.inbox, bobReg.identity, aliceReg.identity.pin, bobSession, photo);
    const photoEnv = await alice.inbox.expect('envelope');
    assert.equal(decryptPayload(session.session, decodeBlob(String(photoEnv.blob))).type, 'photo');

    const offer: InnerPayload = { type: 'call_signal', id: 'call-offer', sentAt: Date.now(), call: { kind: 'offer', video: false } };
    await sendPayload(alice.ws, alice.inbox, aliceReg.identity, bobReg.identity.pin, session.session, offer);
    assert.equal(decryptPayload(bobSession, decodeBlob(String((await bob.inbox.expect('envelope')).blob))).call?.kind, 'offer');
    for (const kind of ['answer', 'ice', 'call_reject', 'call_cancel', 'call_end']) {
      const signal: InnerPayload = { type: 'call_signal', id: `call-${kind}`, sentAt: Date.now(), call: { kind } };
      await sendPayload(bob.ws, bob.inbox, bobReg.identity, aliceReg.identity.pin, bobSession, signal);
      const env = await alice.inbox.expect('envelope');
      assert.equal(decryptPayload(session.session, decodeBlob(String(env.blob))).call?.kind, kind);
    }

    assert.equal(relay.config.iceTransportPolicy, 'all');
    assert.equal(relay.config.turnUrls.some((u) => u.includes('127.0.0.1')), false);
    alice.ws.close();
    bob.ws.close();
  });
});
