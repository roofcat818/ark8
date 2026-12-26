import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ark8/crypto/crypto.dart';
import 'package:ark8/models.dart';

InnerPayload payload(String id, String body) => InnerPayload(
      type: 'text',
      id: id,
      sentAt: DateTime.now().millisecondsSinceEpoch,
      body: body,
    );

void main() {
  test('PIN and QR identity round-trip', () async {
    final id = await generateIdentity();
    expect(RegExp(r'^[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}$').hasMatch(id.pin), true);
    final qr = decodeQrPayload(identityQr(id));
    expect(qr.pin, id.pin);
  });

  test('X3DH + Double Ratchet round-trip, out-of-order, tamper reject', () async {
    final alice = await generateIdentity();
    final bob = await generateIdentity();
    final bobPre = await generateLocalPreKeys(bob, oneTimeCount: 4);
    final bundle = publicBundle(bob, bobPre.signed, bobPre.oneTime.first);
    final started = await startSessionAlice(alice, bundle);
    final first = await encryptPayload(alice, bob.pin, started.session, payload('m1', 'hello'), x3dh: started.x3dh);
    final bobSession = await startSessionBob(bob, bobPre, first);
    expect((await decryptPayload(bobSession, first)).body, 'hello');

    final m2 = await encryptPayload(alice, bob.pin, started.session, payload('m2', 'second'));
    final m3 = await encryptPayload(alice, bob.pin, started.session, payload('m3', 'third'));
    expect((await decryptPayload(bobSession, m3)).body, 'third');
    expect((await decryptPayload(bobSession, m2)).body, 'second');

    final tampered = SessionEnvelope.fromJson(m2.toJson());
    final raw = b64ToBytes(tampered.ratchet.ciphertext);
    raw[raw.length - 1] ^= 0xff;
    final bad = SessionEnvelope(
      kind: tampered.kind,
      fromPin: tampered.fromPin,
      toPin: tampered.toPin,
      ratchet: EncryptedRatchetMessage(header: tampered.ratchet.header, ciphertext: bytesToB64(raw)),
    );
    expect(() => decryptPayload(bobSession, bad), throwsA(anything));
  });

  test('vault purges records older than 24h and mutual delete wipes session', () async {
    final vault = ClientVault();
    final t0 = DateTime.now().millisecondsSinceEpoch - maxRetentionMs - 1000;
    vault.chats['AAAA-BBBB'] = ChatThread(pin: 'AAAA-BBBB', createdAt: t0)
      ..messages.add(ChatMessage(
        id: 'old',
        chatPin: 'AAAA-BBBB',
        outgoing: true,
        body: 'stale',
        sentAt: t0,
        expiresAt: t0 + maxRetentionMs,
      ));
    expect(vault.readMessages('AAAA-BBBB'), isEmpty);

    vault.chats['PEER-0001'] = ChatThread(pin: 'PEER-0001');
    vault.chats['PEER-0001']!.messages.add(ChatMessage(
      id: 'live',
      chatPin: 'PEER-0001',
      outgoing: true,
      body: 'now',
      sentAt: DateTime.now().millisecondsSinceEpoch,
    ));
    final single = vault.localDelete('PEER-0001');
    expect(single.fullWipe, false);
    expect(vault.chats.containsKey('PEER-0001'), false);
    final mutual = vault.remoteDelete('PEER-0001');
    expect(mutual.fullWipe, true);
    expect(vault.sessions.containsKey('PEER-0001'), false);
  });

  test('offline outbox flushes when connectivity returns', () async {
    final outbox = OfflineOutbox([]);
    outbox.enqueue(OutboxItem(id: '1', toPin: 'AAAA-BBBB', blob: 'c1', createdAt: 1));
    var online = false;
    final first = await outbox.flush((item) async {
      if (!online) throw StateError('offline');
    });
    expect(first.failed, 1);
    online = true;
    final delivered = <String>[];
    final second = await outbox.flush((item) async {
      delivered.add(item.blob);
    });
    expect(second.sent, 1);
    expect(delivered, ['c1']);
  });

  test('clamp disappear timer to 24h', () {
    expect(clampDisappearSeconds(null), 86400);
    expect(clampDisappearSeconds(999999), 86400);
    expect(clampDisappearSeconds(30), 30);
  });

  test('nudge is limited to 2 per chat per 24h', () {
    final ledger = NudgeLedger();
    final t0 = DateTime.now().millisecondsSinceEpoch;
    expect(ledger.label('PEER-0001', t0), '2/2');
    expect(ledger.trySend('PEER-0001', t0), true);
    expect(ledger.trySend('PEER-0001', t0 + 1), true);
    expect(ledger.label('PEER-0001', t0 + 2), '0/2');
    expect(ledger.trySend('PEER-0001', t0 + 3), false);
    expect(ledger.trySend('PEER-0001', t0 + maxRetentionMs), true);
  });

  test('stickers and GIFs expire with the 24h vault ceiling', () {
    expect(isStickerId('sanctuary'), true);
    expect(isStickerId('copied-msn'), false);
    expect(isGifBytes(Uint8List.fromList([0x47, 0x49, 0x46, 0x38, 0x39, 0x61])), true);
    final vault = ClientVault();
    final t0 = DateTime.now().millisecondsSinceEpoch - maxRetentionMs - 5;
    vault.chats['PEER-0001'] = ChatThread(pin: 'PEER-0001', createdAt: t0)
      ..messages.add(ChatMessage(
        id: 'gif-old',
        chatPin: 'PEER-0001',
        outgoing: false,
        body: 'GIF',
        sentAt: t0,
        kind: 'gif',
        mediaB64: 'R0lGODlh',
        mediaMime: gifMime,
        expiresAt: t0 + maxRetentionMs,
      ));
    expect(vault.readMessages('PEER-0001'), isEmpty);
  });

  test('winks expire with the 24h vault ceiling', () {
    expect(isWinkId('kiss'), true);
    expect(isWinkId('hug'), true);
    expect(isWinkId('nope'), false);
    final vault = ClientVault();
    final t0 = DateTime.now().millisecondsSinceEpoch - maxRetentionMs - 5;
    vault.chats['PEER-0001'] = ChatThread(pin: 'PEER-0001', createdAt: t0)
      ..messages.add(ChatMessage(
        id: 'wink-old',
        chatPin: 'PEER-0001',
        outgoing: false,
        body: 'kiss',
        sentAt: t0,
        kind: 'wink',
        expiresAt: t0 + maxRetentionMs,
      ));
    expect(vault.readMessages('PEER-0001'), isEmpty);
  });

  test('hug and avatar wink payloads round-trip through Double Ratchet', () async {
    final alice = await generateIdentity();
    final bob = await generateIdentity();
    final bobPre = await generateLocalPreKeys(bob, oneTimeCount: 3);
    final bundle = publicBundle(bob, bobPre.signed, bobPre.oneTime.first);
    final started = await startSessionAlice(alice, bundle);
    final png = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x01]);
    final avatar = WinkAvatar(
      kind: 'image',
      glyph: defaultMonogram(alice.pin),
      mime: 'image/png',
      imageB64: bytesToB64(png),
    );
    assertWinkAvatar(avatar);
    final hug = InnerPayload(
      type: 'wink',
      id: 'hug-1',
      sentAt: DateTime.now().millisecondsSinceEpoch,
      body: 'hug',
      avatarKind: 'icon',
      avatarGlyph: 'sanctuary',
    );
    final first = await encryptPayload(alice, bob.pin, started.session, hug, x3dh: started.x3dh);
    final bobSession = await startSessionBob(bob, bobPre, first);
    final got = await decryptPayload(bobSession, first);
    expect(got.body, 'hug');
    expect(got.avatarKind, 'icon');
    expect(got.avatarGlyph, 'sanctuary');

    final kiss = InnerPayload(
      type: 'wink',
      id: 'kiss-1',
      sentAt: DateTime.now().millisecondsSinceEpoch,
      body: 'kiss',
      avatarKind: avatar.kind,
      avatarGlyph: avatar.glyph,
      mediaMime: avatar.mime,
      mediaB64: avatar.imageB64,
    );
    final second = await encryptPayload(alice, bob.pin, started.session, kiss);
    final gotKiss = await decryptPayload(bobSession, second);
    expect(gotKiss.body, 'kiss');
    expect(gotKiss.avatarKind, 'image');
    expect(gotKiss.mediaB64, avatar.imageB64);
    expect(
      winkAvatarFromPayload(
        avatarKind: gotKiss.avatarKind,
        avatarGlyph: gotKiss.avatarGlyph,
        mediaMime: gotKiss.mediaMime,
        mediaB64: gotKiss.mediaB64,
        fallbackPin: alice.pin,
      ).kind,
      'image',
    );

    final vault = ClientVault();
    final t0 = DateTime.now().millisecondsSinceEpoch - maxRetentionMs - 5;
    vault.chats['PEER-0001'] = ChatThread(pin: 'PEER-0001', createdAt: t0)
      ..messages.add(ChatMessage(
        id: 'hug-old',
        chatPin: 'PEER-0001',
        outgoing: false,
        body: 'hug',
        sentAt: t0,
        kind: 'wink',
        avatarKind: 'icon',
        avatarGlyph: 'ark',
        expiresAt: t0 + maxRetentionMs,
      ));
    expect(vault.readMessages('PEER-0001'), isEmpty);
  });
}
