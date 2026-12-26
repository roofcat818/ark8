import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import {
  generateIdentity,
  generateLocalPreKeys,
  publicBundle,
  startSessionAlice,
  startSessionBob,
  encryptPayload,
  decryptPayload,
  derivePin,
  formatPin,
  encodeQrPayload,
  decodeQrPayload,
  safetyNumber,
  emojiSas,
  padPayload,
  unpadPayload,
  verifyBundle,
  bytesToB64,
  deserializeIdentity,
  serializeIdentity,
  identityQr,
  cloneRatchet,
  ratchetEncrypt,
  ratchetDecrypt,
  initAlice,
  initBob,
  x3dhInitiate,
  OfflineOutbox,
  MemoryOutboxStore,
  MemoryNearbyHub,
  sealNearby,
  openNearby,
  clampDisappearSeconds,
  clampRetentionMs,
  clampUnreadRetentionMs,
  MAX_UNREAD_RETENTION_MS,
  LATE_OPEN_TTL_MS,
  formatCountdown,
  ClientVault,
  NudgeLedger,
  isWinkId,
  winkLabel,
  isEffectId,
  EFFECT_IDS,
  WINK_IDS,
  isStickerId,
  stickerLabel,
  isGifBytes,
  assertGifPayload,
  MAX_GIF_BYTES,
  CHARACTER_IDS,
  ARK8_CHARACTERS,
  isCharacterId,
  defaultCharacterId,
  resolveCharacterId,
  type InnerPayload,
} from '../src/index.js';

function payload(id: string, body: string): InnerPayload {
  return { type: 'text', id, sentAt: Date.now(), body };
}

describe('PIN identity', () => {
  it('derives a stable 8-character BBM-style PIN from identity keys', () => {
    const id = generateIdentity();
    assert.match(id.pin, /^[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}$/);
    assert.equal(derivePin(id.sign.publicKey, id.dh.publicKey), id.pin);
    const again = deserializeIdentity(serializeIdentity(id));
    assert.equal(again.pin, id.pin);
  });

  it('round-trips QR identity payloads', () => {
    const id = generateIdentity();
    const decoded = decodeQrPayload(identityQr(id));
    assert.equal(decoded.pin, id.pin);
    assert.equal(decoded.signPub, bytesToB64(id.sign.publicKey));
    const manual = encodeQrPayload(id.pin, bytesToB64(id.sign.publicKey), bytesToB64(id.dh.publicKey));
    assert.equal(decodeQrPayload(manual).dhPub, bytesToB64(id.dh.publicKey));
    assert.equal(formatPin(id.pin.replace('-', '')), id.pin);
  });
});

describe('X3DH + Double Ratchet', () => {
  it('agrees on a shared secret and exchanges a first message', () => {
    const alice = generateIdentity();
    const bob = generateIdentity();
    const bobPre = generateLocalPreKeys(bob, 5);
    const bundle = publicBundle(bob, bobPre.signed, bobPre.oneTime[0]);

    const started = startSessionAlice(alice, bundle);
    const env = encryptPayload(alice, bob.pin, started.session, payload('m1', 'hello bob'), started.x3dh);

    const bobSession = startSessionBob(bob, bobPre, env);
    const got = decryptPayload(bobSession, env);
    assert.equal(got.body, 'hello bob');

    const reply = encryptPayload(bob, alice.pin, bobSession, payload('m2', 'hello alice'));
    const aliceGot = decryptPayload(started.session, reply);
    assert.equal(aliceGot.body, 'hello alice');
  });

  it('rejects a tampered signed pre-key bundle', () => {
    const alice = generateIdentity();
    const bob = generateIdentity();
    const bobPre = generateLocalPreKeys(bob, 2);
    const bundle = publicBundle(bob, bobPre.signed, bobPre.oneTime[0]);
    bundle.signedPreKey.sig = bytesToB64(new Uint8Array(64));
    assert.throws(() => startSessionAlice(alice, bundle), /signature/);
  });

  it('provides forward secrecy: old message keys disappear after use', () => {
    const alice = generateIdentity();
    const bob = generateIdentity();
    const bobPre = generateLocalPreKeys(bob, 2);
    const bundle = publicBundle(bob, bobPre.signed, bobPre.oneTime[0]);
    const init = x3dhInitiate(alice, bundle);
    const aliceR = initAlice(init.sharedSecret, bobPre.signed.publicKey);
    const bobR = initBob(init.sharedSecret, bobPre.signed.secretKey, bobPre.signed.publicKey);
    const ad = init.associatedData;

    const m1 = ratchetEncrypt(aliceR, new TextEncoder().encode('one'), ad);
    const afterSend = cloneRatchet(aliceR);
    const pt = ratchetDecrypt(bobR, m1, ad);
    assert.equal(new TextDecoder().decode(pt), 'one');

    const m2 = ratchetEncrypt(aliceR, new TextEncoder().encode('two'), ad);
    ratchetDecrypt(bobR, m2, ad);

    // Used message keys are gone: replaying m1 against the advanced receiver fails.
    assert.throws(() => ratchetDecrypt(bobR, m1, ad));
    // Compromising the sender state after the chain advanced cannot reconstruct m1.
    assert.throws(() => ratchetDecrypt(afterSend, m1, ad));
    void m2;
  });

  it('decrypts out-of-order messages', () => {
    const alice = generateIdentity();
    const bob = generateIdentity();
    const bobPre = generateLocalPreKeys(bob, 2);
    const bundle = publicBundle(bob, bobPre.signed, bobPre.oneTime[0]);

    const started = startSessionAlice(alice, bundle);
    const e1 = encryptPayload(alice, bob.pin, started.session, payload('a', 'first'), started.x3dh);
    const bobSession = startSessionBob(bob, bobPre, e1);
    assert.equal(decryptPayload(bobSession, e1).body, 'first');

    const e2 = encryptPayload(alice, bob.pin, started.session, payload('b', 'second'));
    const e3 = encryptPayload(alice, bob.pin, started.session, payload('c', 'third'));
    const e4 = encryptPayload(alice, bob.pin, started.session, payload('d', 'fourth'));

    assert.equal(decryptPayload(bobSession, e4).body, 'fourth');
    assert.equal(decryptPayload(bobSession, e2).body, 'second');
    assert.equal(decryptPayload(bobSession, e3).body, 'third');
  });

  it('rejects tampered ciphertext', () => {
    const alice = generateIdentity();
    const bob = generateIdentity();
    const bobPre = generateLocalPreKeys(bob, 2);
    const bundle = publicBundle(bob, bobPre.signed, bobPre.oneTime[0]);
    const started = startSessionAlice(alice, bundle);
    const env = encryptPayload(alice, bob.pin, started.session, payload('m1', 'secret'), started.x3dh);
    const bobSession = startSessionBob(bob, bobPre, env);
    const tampered = structuredClone(env);
    const raw = Buffer.from(tampered.ratchet.ciphertext, 'base64url');
    raw[raw.length - 1] ^= 0xff;
    tampered.ratchet.ciphertext = raw.toString('base64url');
    assert.throws(() => decryptPayload(bobSession, tampered));
  });

  it('survives a DH ratchet step in both directions', () => {
    const alice = generateIdentity();
    const bob = generateIdentity();
    const bobPre = generateLocalPreKeys(bob, 2);
    const bundle = publicBundle(bob, bobPre.signed, bobPre.oneTime[0]);
    const started = startSessionAlice(alice, bundle);
    const first = encryptPayload(alice, bob.pin, started.session, payload('1', 'ping'), started.x3dh);
    const bobSession = startSessionBob(bob, bobPre, first);
    decryptPayload(bobSession, first);

    for (let i = 0; i < 6; i++) {
      const fromBob = encryptPayload(bob, alice.pin, bobSession, payload(`b${i}`, `bob-${i}`));
      assert.equal(decryptPayload(started.session, fromBob).body, `bob-${i}`);
      const fromAlice = encryptPayload(alice, bob.pin, started.session, payload(`a${i}`, `alice-${i}`));
      assert.equal(decryptPayload(bobSession, fromAlice).body, `alice-${i}`);
    }
  });
});

describe('safety numbers', () => {
  it('is identical for both parties and changes if a key changes', () => {
    const a = generateIdentity();
    const b = generateIdentity();
    const n1 = safetyNumber(a.sign.publicKey, a.pin, b.sign.publicKey, b.pin);
    const n2 = safetyNumber(b.sign.publicKey, b.pin, a.sign.publicKey, a.pin);
    assert.equal(n1, n2);
    assert.match(n1, /^(\d{5} ){11}\d{5}$/);
    const c = generateIdentity();
    const n3 = safetyNumber(a.sign.publicKey, a.pin, c.sign.publicKey, c.pin);
    assert.notEqual(n1, n3);
  });

  it('derives the same 4-emoji SAS on both sides', () => {
    const a = generateIdentity();
    const b = generateIdentity();
    const left = emojiSas(a.sign.publicKey, b.sign.publicKey);
    const right = emojiSas(b.sign.publicKey, a.sign.publicKey);
    assert.deepEqual(left, right);
    assert.equal(left.length, 4);
    const mitm = generateIdentity();
    assert.notDeepEqual(left, emojiSas(a.sign.publicKey, mitm.sign.publicKey));
  });
});

describe('payload padding and bundle binding', () => {
  it('pads to 256-byte buckets and still accepts legacy unpadded payloads', () => {
    const short = padPayload(new TextEncoder().encode('hi'));
    const longer = padPayload(new TextEncoder().encode('hello there'));
    assert.equal(short.length % 256, 0);
    assert.equal(short.length, longer.length);
    assert.equal(new TextDecoder().decode(unpadPayload(short)), 'hi');
    assert.equal(new TextDecoder().decode(unpadPayload(new TextEncoder().encode('{"type":"text"}'))), '{"type":"text"}');
  });

  it('rejects a bundle whose PIN does not match the identity keys', () => {
    const bob = generateIdentity();
    const other = generateIdentity();
    const bobPre = generateLocalPreKeys(bob, 1);
    const bundle = publicBundle(bob, bobPre.signed, bobPre.oneTime[0]);
    bundle.pin = other.pin;
    assert.throws(() => verifyBundle(bundle), /PIN/);
  });
});

describe('offline outbox', () => {
  it('queues while offline and flushes when connectivity returns', async () => {
    const store = new MemoryOutboxStore();
    const outbox = new OfflineOutbox(store);
    outbox.enqueue({ id: '1', toPin: 'AAAA-BBBB', blob: 'cipher-1', createdAt: Date.now() });
    outbox.enqueue({ id: '2', toPin: 'AAAA-BBBB', blob: 'cipher-2', createdAt: Date.now() });
    assert.equal(outbox.pending().length, 2);

    let online = false;
    const delivered: string[] = [];
    const first = await outbox.flush(async (item) => {
      if (!online) throw new Error('offline');
      delivered.push(item.blob);
    });
    assert.equal(first.failed, 2);
    assert.equal(outbox.pending().length, 2);

    online = true;
    const second = await outbox.flush(async (item) => {
      delivered.push(item.blob);
    });
    assert.equal(second.sent, 2);
    assert.equal(outbox.pending().length, 0);
    assert.deepEqual(delivered, ['cipher-1', 'cipher-2']);
  });
});

describe('nearby encrypted envelopes', () => {
  it('exchanges sealed envelopes over the nearby transport', async () => {
    const hub = new MemoryNearbyHub();
    const alice = hub.attach('ALIC-EPIN');
    const bob = hub.attach('BOBB-EPIN');
    await alice.start();
    await bob.start();
    const secret = new Uint8Array(32).fill(7);
    const received: string[] = [];
    bob.onFrame((_peer, frame) => {
      const opened = openNearby(secret, frame);
      received.push(opened.blob);
    });
    const frame = sealNearby(secret, {
      v: 1,
      fromPin: 'ALIC-EPIN',
      toPin: 'BOBB-EPIN',
      blob: 'e2ee-envelope',
    });
    await alice.send('BOBB-EPIN', frame);
    assert.deepEqual(received, ['e2ee-envelope']);
    assert.throws(() => openNearby(new Uint8Array(32).fill(8), frame));
  });
});

describe('ARK8 retention rules', () => {
  it('clamps disappearing timers to 24h and never allows forever', () => {
    assert.equal(clampDisappearSeconds(null), 86400);
    assert.equal(clampDisappearSeconds(0), 86400);
    assert.equal(clampDisappearSeconds(30), 30);
    assert.equal(clampDisappearSeconds(999999), 86400);
    assert.equal(clampRetentionMs(14 * 24 * 60 * 60 * 1000), 86400000);
    assert.equal(clampUnreadRetentionMs(14 * 24 * 60 * 60 * 1000), MAX_UNREAD_RETENTION_MS);
    assert.equal(formatCountdown(LATE_OPEN_TTL_MS), '08:00');
  });

  it('keeps unread messages for up to 8 days and purges them after that', () => {
    const vault = new ClientVault();
    const t0 = 1_700_000_000_000;
    vault.addMessage('AAAA-BBBB', 'u1', 'unread', t0, true);
    assert.equal(vault.readMessage('u1', t0 + 7 * 86_400_000)?.body, 'unread');
    vault.purge(t0 + MAX_UNREAD_RETENTION_MS);
    assert.equal(vault.readMessage('u1', t0 + MAX_UNREAD_RETENTION_MS), undefined);
  });

  it('purges messages opened within 24h after the 24h ceiling', () => {
    const vault = new ClientVault();
    const t0 = 1_700_000_000_000;
    vault.addMessage('AAAA-BBBB', 'm1', 'fresh', t0, true);
    vault.addCallLog('AAAA-BBBB', 'c1', t0);
    vault.putSession('AAAA-BBBB', { rk: 'secret' }, t0);
    vault.markChatRead('AAAA-BBBB', t0 + 60_000);
    assert.equal(vault.readMessage('m1', t0 + 1000)?.body, 'fresh');

    const later = t0 + 86_400_000;
    vault.purge(later);
    assert.equal(vault.readMessage('m1', later), undefined);
    assert.equal(vault.readMessages('AAAA-BBBB', later).length, 0);
    assert.equal(vault.readCallLogs(later).length, 0);
    assert.equal(vault.sessions.has('AAAA-BBBB'), true);
  });

  it('starts an 8-minute wipe when a message is opened after 24h', () => {
    const vault = new ClientVault();
    const t0 = 1_700_000_000_000;
    vault.addMessage('AAAA-BBBB', 'late', 'old unread', t0, true);
    vault.addMessage('AAAA-BBBB', 'newer', 'also here', t0 + 1000, true);
    const opened = t0 + 86_400_000 + 5_000;
    const result = vault.markChatRead('AAAA-BBBB', opened);
    assert.equal(result.lateOpen, true);
    assert.equal(result.wipeAt, opened + LATE_OPEN_TTL_MS);
    assert.equal(vault.readMessages('AAAA-BBBB', opened + LATE_OPEN_TTL_MS - 1).length, 2);
    vault.purge(opened + LATE_OPEN_TTL_MS);
    assert.equal(vault.readMessages('AAAA-BBBB', opened + LATE_OPEN_TTL_MS).length, 0);
  });

  it('honors a shorter disappearing timer under the 24h ceiling', () => {
    const vault = new ClientVault();
    const t0 = 1_700_000_000_000;
    vault.setDisappear('AAAA-BBBB', 30);
    vault.addMessage('AAAA-BBBB', 'm1', 'vanish', t0);
    assert.equal(vault.readMessage('m1', t0 + 29_000)?.body, 'vanish');
    assert.equal(vault.readMessage('m1', t0 + 30_000), undefined);
  });
});

describe('nudge rate limit and encrypted winks', () => {
  it('allows 2 nudges per chat per 24h and reports remaining as n/2', () => {
    const ledger = new NudgeLedger();
    const t0 = 1_700_000_000_000;
    assert.equal(ledger.label('PEER-PIN1', t0), '2/2');
    assert.equal(ledger.trySend('PEER-PIN1', t0), true);
    assert.equal(ledger.label('PEER-PIN1', t0 + 1), '1/2');
    assert.equal(ledger.trySend('PEER-PIN1', t0 + 2), true);
    assert.equal(ledger.label('PEER-PIN1', t0 + 3), '0/2');
    assert.equal(ledger.trySend('PEER-PIN1', t0 + 4), false);
    assert.equal(ledger.trySend('OTHERPIN', t0 + 4), true);
    assert.equal(ledger.trySend('PEER-PIN1', t0 + 86_400_000 + 3), true);
    assert.equal(ledger.label('PEER-PIN1', t0 + 86_400_000 + 3), '1/2');
  });

  it('rejects a third inbound nudge inside the same 24h window', () => {
    const ledger = new NudgeLedger();
    const t0 = 1_700_000_000_000;
    assert.equal(ledger.tryAccept('PEER-PIN1', t0), true);
    assert.equal(ledger.tryAccept('PEER-PIN1', t0 + 10), true);
    assert.equal(ledger.tryAccept('PEER-PIN1', t0 + 20), false);
  });

  it('accepts only original ARK8 stickers and GIF magic bytes, then expires them after 24h', () => {
    assert.equal(isStickerId('ark'), true);
    assert.equal(isStickerId('msn-heart'), false);
    assert.equal(stickerLabel('eight'), 'Eight');
    const gif = Uint8Array.from([0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0x00]);
    assert.equal(isGifBytes(gif), true);
    assert.equal(isGifBytes(Uint8Array.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a])), false);
    const oversized = new Uint8Array(MAX_GIF_BYTES + 1);
    oversized.set([0x47, 0x49, 0x46, 0x38, 0x39, 0x61]);
    assert.throws(() => assertGifPayload(oversized));
    const vault = new ClientVault();
    const t0 = 1_700_000_000_000;
    vault.addSticker('PEER-PIN1', 's1', 'ark', t0);
    vault.addGif('PEER-PIN1', 'g1', t0);
    assert.equal(vault.readMessage('s1', t0 + 1000)?.body, 'Ark');
    assert.equal(vault.readMessage('g1', t0 + 1000)?.body, 'GIF');
    vault.purge(t0 + 86_400_000);
    assert.equal(vault.readMessage('s1', t0 + 86_400_000), undefined);
    assert.equal(vault.readMessage('g1', t0 + 86_400_000), undefined);
    vault.addGif('PEER-PIN1', 'g2', t0 + 86_400_000);
    vault.putSession('PEER-PIN1', { rk: 'wipe-media' }, t0 + 86_400_000);
    vault.localDelete('PEER-PIN1');
    vault.remoteDelete('PEER-PIN1');
    assert.equal(vault.readMessages('PEER-PIN1', t0 + 86_400_000).length, 0);
    assert.equal(vault.sessions.has('PEER-PIN1'), false);
  });

  it('accepts only the curated wink catalog and expires wink records after 24h', () => {
    assert.deepEqual([...EFFECT_IDS], ['nudge', 'kiss', 'water_balloon', 'hug', 'knock', 'high_five', 'shhh', 'wink']);
    assert.equal(EFFECT_IDS.length, 8);
    assert.equal(WINK_IDS.length, 7);
    assert.equal(isEffectId('nudge'), true);
    assert.equal(isWinkId('nudge'), false);
    for (const id of WINK_IDS) {
      assert.equal(isWinkId(id), true);
      assert.equal(isEffectId(id), true);
    }
    assert.equal(isWinkId('spark'), false);
    assert.equal(isWinkId('rainbow'), false);
    assert.equal(winkLabel('kiss'), 'Kiss');
    assert.equal(winkLabel('hug'), 'Hug');
    assert.equal(winkLabel('knock'), 'Knock');
    const vault = new ClientVault();
    const t0 = 1_700_000_000_000;
    vault.addWink('PEER-PIN1', 'w1', 'knock', t0);
    vault.addWink('PEER-PIN1', 'w2', 'hug', t0);
    vault.addWink('PEER-PIN1', 'w3', 'wink', t0);
    assert.equal(vault.readMessage('w1', t0 + 1000)?.body, 'Knock');
    assert.equal(vault.readMessage('w2', t0 + 1000)?.body, 'Hug');
    assert.equal(vault.readMessage('w3', t0 + 1000)?.body, 'Wink');
    vault.purge(t0 + 86_400_000);
    assert.equal(vault.readMessage('w1', t0 + 86_400_000), undefined);
    assert.equal(vault.readMessage('w2', t0 + 86_400_000), undefined);
    assert.equal(vault.readMessage('w3', t0 + 86_400_000), undefined);
  });

  it('serializes compact ARK8 character ids inside Double Ratchet wink and profile payloads', () => {
    assert.equal(CHARACTER_IDS.length, 8);
    assert.equal(ARK8_CHARACTERS.filter((c) => c.presentation === 'male').length, 4);
    assert.equal(ARK8_CHARACTERS.filter((c) => c.presentation === 'female').length, 4);
    assert.equal(isCharacterId('ark8_char_1'), true);
    assert.equal(isCharacterId('ark8_char_8'), true);
    assert.equal(isCharacterId('msn-heart'), false);
    const alice = generateIdentity();
    const bob = generateIdentity();
    const bobPre = generateLocalPreKeys(bob, 3);
    const bundle = publicBundle(bob, bobPre.signed, bobPre.oneTime[0]);
    const started = startSessionAlice(alice, bundle);
    const hug: InnerPayload = {
      type: 'wink',
      id: 'hug-1',
      sentAt: Date.now(),
      body: 'hug',
      characterId: 'ark8_char_6',
    };
    const env = encryptPayload(alice, bob.pin, started.session, hug, started.x3dh);
    const bobSession = startSessionBob(bob, bobPre, env);
    const got = decryptPayload(bobSession, env);
    assert.equal(got.body, 'hug');
    assert.equal(got.characterId, 'ark8_char_6');
    const kiss: InnerPayload = {
      type: 'wink',
      id: 'kiss-1',
      sentAt: Date.now(),
      body: 'kiss',
      characterId: 'ark8_char_2',
    };
    const env2 = encryptPayload(alice, bob.pin, started.session, kiss);
    const got2 = decryptPayload(bobSession, env2);
    assert.equal(got2.body, 'kiss');
    assert.equal(got2.characterId, 'ark8_char_2');
    const profile: InnerPayload = {
      type: 'profile',
      id: 'profile-1',
      sentAt: Date.now(),
      characterId: 'ark8_char_8',
    };
    const env3 = encryptPayload(alice, bob.pin, started.session, profile);
    const got3 = decryptPayload(bobSession, env3);
    assert.equal(got3.type, 'profile');
    assert.equal(got3.characterId, 'ark8_char_8');
    assert.equal(resolveCharacterId(got3.characterId, alice.pin), 'ark8_char_8');
    assert.equal(isCharacterId(defaultCharacterId(alice.pin)), true);

    const effects = ['kiss', 'water_balloon', 'hug', 'knock', 'high_five', 'shhh', 'wink'] as const;
    for (const [index, effect] of effects.entries()) {
      const characterId = CHARACTER_IDS[index % CHARACTER_IDS.length];
      const payload: InnerPayload = {
        type: 'wink',
        id: `fx-${effect}`,
        sentAt: Date.now(),
        body: effect,
        characterId,
      };
      const envFx = encryptPayload(alice, bob.pin, started.session, payload);
      const gotFx = decryptPayload(bobSession, envFx);
      assert.equal(gotFx.body, effect);
      assert.equal(gotFx.characterId, characterId);
    }
    const nudge: InnerPayload = {
      type: 'nudge',
      id: 'nudge-1',
      sentAt: Date.now(),
      body: 'NUDGE',
      characterId: 'ark8_char_4',
    };
    const envNudge = encryptPayload(alice, bob.pin, started.session, nudge);
    const gotNudge = decryptPayload(bobSession, envNudge);
    assert.equal(gotNudge.type, 'nudge');
    assert.equal(gotNudge.characterId, 'ark8_char_4');
  });
});

describe('chat deletion', () => {
  it('single-side delete wipes local messages but keeps session until mutual wipe', () => {
    const vault = new ClientVault();
    vault.addMessage('PEER-PIN1', 'm1', 'hello');
    vault.putSession('PEER-PIN1', { rk: 'keep-until-mutual' });
    const result = vault.localDelete('PEER-PIN1');
    assert.equal(result.sendDeleteRequest, true);
    assert.equal(result.fullWipe, false);
    assert.equal(vault.readMessages('PEER-PIN1').length, 0);
    assert.equal(vault.chats.has('PEER-PIN1'), false);
    assert.equal(vault.sessions.has('PEER-PIN1'), true);
  });

  it('expires a voice note 8 minutes after the recipient listens and wipes the audio buffer', () => {
    const vault = new ClientVault();
    const t0 = 1_700_000_000_000;
    vault.addMedia('PEER-PIN1', 'vn1', 'voice_note', 'AAAA', t0, true);
    vault.markChatRead('PEER-PIN1', t0 + 1000);
    const listened = vault.markVoiceListened('vn1', t0 + 2000);
    assert.equal(listened?.consumedAt, t0 + 2000);
    assert.equal(listened?.mediaB64, 'AAAA');
    assert.equal(vault.readMessage('vn1', t0 + 2000 + 8 * 60 * 1000 - 1)?.mediaB64, 'AAAA');
    assert.equal(vault.readMessage('vn1', t0 + 2000 + 8 * 60 * 1000), undefined);
  });

  it('opens view-once photo and video once, zeros bytes immediately, then expires after 8 minutes', () => {
    const vault = new ClientVault();
    const t0 = 1_700_000_000_000;
    vault.addMedia('PEER-PIN1', 'ph1', 'photo', 'PHOTOBUF', t0, true);
    vault.addMedia('PEER-PIN1', 'vd1', 'video', 'VIDEOBUF', t0, true);
    vault.markChatRead('PEER-PIN1', t0 + 500);
    const photo = vault.openViewOnce('ph1', t0 + 1000);
    assert.equal(photo.opened, true);
    assert.equal(photo.message?.mediaB64, undefined);
    assert.equal(vault.openViewOnce('ph1', t0 + 1500).opened, false);
    const video = vault.openViewOnce('vd1', t0 + 1200);
    assert.equal(video.opened, true);
    assert.equal(video.message?.mediaB64, undefined);
    assert.equal(vault.readMessage('ph1', t0 + 1000 + 8 * 60 * 1000 - 1)?.id, 'ph1');
    assert.equal(vault.readMessage('ph1', t0 + 1000 + 8 * 60 * 1000), undefined);
    assert.equal(vault.readMessage('vd1', t0 + 1200 + 8 * 60 * 1000), undefined);
    vault.addMedia('PEER-PIN1', 'ph2', 'photo', 'KEEP', t0 + 2000, true);
    vault.putSession('PEER-PIN1', { rk: 'wipe-once' }, t0 + 2000);
    vault.localDelete('PEER-PIN1');
    vault.remoteDelete('PEER-PIN1');
    assert.equal(vault.readMessages('PEER-PIN1', t0 + 2000).length, 0);
  });

  it('mutual delete permanently wipes messages, metadata, and session keys', () => {
    const vault = new ClientVault();
    vault.addMessage('PEER-PIN1', 'm1', 'hello');
    vault.putSession('PEER-PIN1', { rk: 'wipe-me' });
    vault.localDelete('PEER-PIN1');
    const remote = vault.remoteDelete('PEER-PIN1');
    assert.equal(remote.fullWipe, true);
    assert.equal(vault.sessions.has('PEER-PIN1'), false);
    assert.equal(vault.messages.length, 0);
    assert.equal(vault.chats.size, 0);
    assert.equal(vault.deletes.has('PEER-PIN1'), false);
  });
});
