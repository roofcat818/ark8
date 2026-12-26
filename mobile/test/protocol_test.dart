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
  test('4-emoji SAS is identical for both peers', () async {
    final alice = await generateIdentity();
    final bob = await generateIdentity();
    final left = await emojiSas(alice.sign.publicKey, bob.sign.publicKey);
    final right = await emojiSas(bob.sign.publicKey, alice.sign.publicKey);
    expect(left, right);
    expect(left.length, 4);
    final mitm = await generateIdentity();
    expect(await emojiSas(alice.sign.publicKey, mitm.sign.publicKey), isNot(left));
  });

  test('payload padding uses 256-byte buckets and accepts legacy plaintext', () {
    final short = padPayload(utf8Bytes('hi'));
    final longer = padPayload(utf8Bytes('hello there'));
    expect(short.length % 256, 0);
    expect(short.length, longer.length);
    expect(fromUtf8(unpadPayload(short)), 'hi');
    expect(fromUtf8(unpadPayload(utf8Bytes('{"type":"text"}'))), '{"type":"text"}');
  });

  test('bundle PIN must match identity keys', () async {
    final bob = await generateIdentity();
    final other = await generateIdentity();
    final pre = await generateLocalPreKeys(bob, oneTimeCount: 1);
    final bundle = publicBundle(bob, pre.signed, pre.oneTime.first);
    final swapped = PreKeyBundlePublic(
      pin: other.pin,
      identitySignPub: bundle.identitySignPub,
      identityDhPub: bundle.identityDhPub,
      signedPreKey: bundle.signedPreKey,
      oneTimePreKey: bundle.oneTimePreKey,
    );
    await expectLater(verifyBundle(swapped), throwsA(isA<StateError>()));
  });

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

    final unreadVault = ClientVault();
    final unreadAt = DateTime.now().millisecondsSinceEpoch - 7 * maxRetentionMs;
    unreadVault.chats['PEER-UNRD'] = ChatThread(pin: 'PEER-UNRD', createdAt: unreadAt)
      ..messages.add(ChatMessage(
        id: 'unread-live',
        chatPin: 'PEER-UNRD',
        outgoing: false,
        body: 'still unread',
        sentAt: unreadAt,
        status: 'delivered',
        expiresAt: unreadExpiresAtMs(unreadAt),
      ));
    expect(unreadVault.readMessages('PEER-UNRD').single.body, 'still unread');

    final expiredUnread = ClientVault();
    final tooOld = DateTime.now().millisecondsSinceEpoch - maxUnreadRetentionMs - 5;
    expiredUnread.chats['PEER-OLD'] = ChatThread(pin: 'PEER-OLD', createdAt: tooOld)
      ..messages.add(ChatMessage(
        id: 'unread-dead',
        chatPin: 'PEER-OLD',
        outgoing: false,
        body: 'gone',
        sentAt: tooOld,
        status: 'delivered',
        expiresAt: unreadExpiresAtMs(tooOld),
      ));
    expect(expiredUnread.readMessages('PEER-OLD'), isEmpty);

    final late = ClientVault();
    final sentAt = DateTime.now().millisecondsSinceEpoch - maxRetentionMs - 2000;
    late.chats['PEER-LATE'] = ChatThread(pin: 'PEER-LATE', createdAt: sentAt)
      ..messages.add(ChatMessage(
        id: 'late-1',
        chatPin: 'PEER-LATE',
        outgoing: false,
        body: 'late open',
        sentAt: sentAt,
        status: 'delivered',
        expiresAt: unreadExpiresAtMs(sentAt),
      ));
    expect(late.markChatRead('PEER-LATE'), true);
    expect(late.chats['PEER-LATE']!.lateOpenWipeAt, isNotNull);
    expect(formatCountdown(lateOpenTtlMs), '08:00');
    late.purge(late.chats['PEER-LATE']!.lateOpenWipeAt);
    expect(late.readMessages('PEER-LATE'), isEmpty);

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

  test('nudge is unlimited on send and receive during testing', () {
    final ledger = NudgeLedger();
    final t0 = DateTime.now().millisecondsSinceEpoch;
    expect(ledger.trySend('PEER-0001', t0), true);
    expect(ledger.trySend('PEER-0001', t0 + 1), true);
    expect(ledger.trySend('PEER-0001', t0 + 2), true);
    expect(ledger.trySend('PEER-0001', t0 + 3), true);
    expect(ledger.tryAccept('PEER-0001', t0), true);
    expect(ledger.tryAccept('PEER-0001', t0 + 1), true);
    expect(ledger.tryAccept('PEER-0001', t0 + 2), true);
  });

  test('stickers and GIFs expire with the 24h vault ceiling', () {
    expect(isStickerId('sanctuary'), true);
    expect(isStickerId('robot_wisp_wave'), true);
    expect(isStickerId('retro_heart'), true);
    expect(isStickerId('daily_gg'), true);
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
    expect(effectIds, ['nudge', 'kiss', 'water_balloon', 'hug', 'knock', 'high_five', 'shhh', 'wink']);
    expect(effectIds.length, 8);
    expect(isWinkId('kiss'), true);
    expect(isWinkId('hug'), true);
    expect(isWinkId('knock'), true);
    expect(isWinkId('high_five'), true);
    expect(isWinkId('shhh'), true);
    expect(isWinkId('wink'), true);
    expect(isWinkId('nudge'), false);
    expect(isEffectId('nudge'), true);
    expect(isWinkId('spark'), false);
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

  test('eight ARK8 characters and compact ids round-trip through Double Ratchet', () async {
    expect(characterIds.length, 8);
    expect(ark8Characters.where((c) => c.presentation == 'male').length, 4);
    expect(ark8Characters.where((c) => c.presentation == 'female').length, 4);
    expect(isCharacterId('ark8_char_1'), true);
    expect(isCharacterId('nope'), false);

    final alice = await generateIdentity();
    final bob = await generateIdentity();
    final bobPre = await generateLocalPreKeys(bob, oneTimeCount: 3);
    final bundle = publicBundle(bob, bobPre.signed, bobPre.oneTime.first);
    final started = await startSessionAlice(alice, bundle);
    final hug = InnerPayload(
      type: 'wink',
      id: 'hug-1',
      sentAt: DateTime.now().millisecondsSinceEpoch,
      body: 'hug',
      characterId: 'ark8_char_6',
    );
    final first = await encryptPayload(alice, bob.pin, started.session, hug, x3dh: started.x3dh);
    final bobSession = await startSessionBob(bob, bobPre, first);
    final got = await decryptPayload(bobSession, first);
    expect(got.body, 'hug');
    expect(got.characterId, 'ark8_char_6');

    final kiss = InnerPayload(
      type: 'wink',
      id: 'kiss-1',
      sentAt: DateTime.now().millisecondsSinceEpoch,
      body: 'kiss',
      characterId: 'ark8_char_2',
    );
    final second = await encryptPayload(alice, bob.pin, started.session, kiss);
    final gotKiss = await decryptPayload(bobSession, second);
    expect(gotKiss.body, 'kiss');
    expect(gotKiss.characterId, 'ark8_char_2');
    expect(resolveCharacterId(gotKiss.characterId, alice.pin), 'ark8_char_2');

    final profile = InnerPayload(
      type: 'profile',
      id: 'profile-1',
      sentAt: DateTime.now().millisecondsSinceEpoch,
      characterId: 'ark8_char_8',
    );
    final third = await encryptPayload(alice, bob.pin, started.session, profile);
    final gotProfile = await decryptPayload(bobSession, third);
    expect(gotProfile.type, 'profile');
    expect(gotProfile.characterId, 'ark8_char_8');

    for (var i = 0; i < winkIds.length; i++) {
      final effect = winkIds[i];
      final character = characterIds[i % characterIds.length];
      final payloadFx = InnerPayload(
        type: 'wink',
        id: 'fx-$effect',
        sentAt: DateTime.now().millisecondsSinceEpoch,
        body: effect,
        characterId: character,
      );
      final envFx = await encryptPayload(alice, bob.pin, started.session, payloadFx);
      final gotFx = await decryptPayload(bobSession, envFx);
      expect(gotFx.body, effect);
      expect(gotFx.characterId, character);
    }
    final nudge = InnerPayload(
      type: 'nudge',
      id: 'nudge-1',
      sentAt: DateTime.now().millisecondsSinceEpoch,
      body: 'NUDGE',
      characterId: 'ark8_char_4',
    );
    final envNudge = await encryptPayload(alice, bob.pin, started.session, nudge);
    final gotNudge = await decryptPayload(bobSession, envNudge);
    expect(gotNudge.type, 'nudge');
    expect(gotNudge.characterId, 'ark8_char_4');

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
        characterId: 'ark8_char_6',
        expiresAt: t0 + maxRetentionMs,
      ));
    expect(vault.readMessages('PEER-0001'), isEmpty);
  });

  test('voice note expires 8 minutes after listen and drops the audio buffer', () {
    final vault = ClientVault();
    final t0 = DateTime.now().millisecondsSinceEpoch;
    vault.chats['PEER-0001'] = ChatThread(pin: 'PEER-0001', createdAt: t0)
      ..messages.add(ChatMessage(
        id: 'vn1',
        chatPin: 'PEER-0001',
        outgoing: false,
        body: 'VOICE',
        sentAt: t0,
        kind: 'voice_note',
        mediaB64: 'AAAA',
        mediaMime: voiceMime,
        status: 'delivered',
        expiresAt: unreadExpiresAtMs(t0),
      ));
    vault.markChatRead('PEER-0001', t0 + 10);
    final listened = vault.markVoiceListened('PEER-0001', 'vn1', t0 + 20);
    expect(listened?.consumedAt, t0 + 20);
    expect(listened?.mediaB64, 'AAAA');
    expect(vault.readMessages('PEER-0001', t0 + 20 + lateOpenTtlMs - 1).single.mediaB64, 'AAAA');
    expect(vault.readMessages('PEER-0001', t0 + 20 + lateOpenTtlMs), isEmpty);
  });

  test('view-once photo and video open once, zero bytes, then expire after 8 minutes', () {
    final vault = ClientVault();
    final t0 = DateTime.now().millisecondsSinceEpoch;
    vault.chats['PEER-0001'] = ChatThread(pin: 'PEER-0001', createdAt: t0)
      ..messages.addAll([
        ChatMessage(
          id: 'ph1',
          chatPin: 'PEER-0001',
          outgoing: false,
          body: 'PHOTO',
          sentAt: t0,
          kind: 'photo',
          mediaB64: 'PHOTOBUF',
          viewOnce: true,
          status: 'delivered',
          expiresAt: unreadExpiresAtMs(t0),
        ),
        ChatMessage(
          id: 'vd1',
          chatPin: 'PEER-0001',
          outgoing: false,
          body: 'VIDEO',
          sentAt: t0,
          kind: 'video',
          mediaB64: 'VIDEOBUF',
          viewOnce: true,
          status: 'delivered',
          expiresAt: unreadExpiresAtMs(t0),
        ),
      ]);
    vault.markChatRead('PEER-0001', t0 + 5);
    expect(vault.openViewOnce('PEER-0001', 'ph1', t0 + 10)?.mediaB64, isNull);
    expect(vault.openViewOnce('PEER-0001', 'ph1', t0 + 11), isNull);
    expect(vault.openViewOnce('PEER-0001', 'vd1', t0 + 12)?.mediaB64, isNull);
    expect(vault.readMessages('PEER-0001', t0 + 10 + lateOpenTtlMs - 1).length, 2);
    expect(vault.readMessages('PEER-0001', t0 + 12 + lateOpenTtlMs), isEmpty);
  });
}
