import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:uuid/uuid.dart';
import 'package:vibration/vibration.dart';
import 'crypto/crypto.dart';
import 'l10n/ark8_l10n.dart';
import 'l10n/locale_resolve.dart';
import 'models.dart';
import 'services/call_service.dart';
import 'services/haptics.dart';
import 'services/nearby_native.dart';
import 'services/privacy.dart';
import 'services/relay_client.dart';
import 'services/secure_store.dart';

class AppState extends ChangeNotifier {
  AppState({
    SecureStore? store,
    PrivacyBridge? privacy,
  })  : store = store ?? SecureStore(),
        privacy = privacy ?? PrivacyBridge();

  final SecureStore store;
  final PrivacyBridge privacy;
  final vault = ClientVault();
  final outbox = OfflineOutbox([]);
  final calls = CallService();
  final _uuid = const Uuid();

  Identity? identity;
  LocalPreKeys? preKeys;
  RelayClient? relay;
  String relayUrl = 'http://127.0.0.1:8443';
  String? inviteCode;
  bool ready = false;
  bool locked = false;
  bool biometricEnabled = false;
  String? lockPin;
  String? error;
  String? incomingCallFrom;
  bool incomingVideo = false;
  Map<String, dynamic>? incomingOffer;
  String? activeChatPin;
  String? lastNudgePin;
  String lastNudgeCharacter = 'ark8_char_1';
  int nudgeNonce = 0;
  final haptics = HapticsBridge();
  String? lastWinkId;
  String? lastWinkChat;
  int winkNonce = 0;
  String lastWinkCharacter = 'ark8_char_1';
  String languageOverride = 'system';
  String resolvedLanguage = 'en';
  String characterId = 'ark8_char_1';
  String pendingCharacterId = 'ark8_char_1';
  final pendingCharacters = <String, String>{};

  Ark8L10n get l10n => Ark8L10n(resolvedLanguage);
  bool get isRtl => isRtlLanguage(resolvedLanguage);
  Timer? _purgeTimer;
  StreamSubscription? _relaySub;
  StreamSubscription? _privacySub;
  NativeNearbyTransport? nearby;

  List<ChatThread> get threads {
    vault.purge();
    final list = vault.chats.values.toList()
      ..sort((a, b) => (b.last?.sentAt ?? 0).compareTo(a.last?.sentAt ?? 0));
    return list;
  }

  Future<void> boot() async {
    await privacy.enableSecureFlag();
    _privacySub = privacy.events.listen(_onPrivacyEvent);
    identity = await store.readIdentity();
    preKeys = await store.readPreKeys();
    final settings = await store.readSettings();
    relayUrl = settings['relayUrl'] as String? ?? relayUrl;
    inviteCode = settings['inviteCode'] as String?;
    biometricEnabled = settings['biometric'] as bool? ?? false;
    languageOverride = settings['language'] as String? ?? 'system';
    _loadAvatar(settings);
    refreshSystemLocale();
    lockPin = await store.readLockPin();
    locked = lockPin != null || biometricEnabled;
    if (identity != null) {
      if (settings['characterId'] == null) {
        characterId = defaultCharacterId(identity!.pin);
      }
      await _loadVault();
      vault.purge();
      outbox.purgeExpired();
      await _persist();
      await connectRelay();
    }
    _purgeTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      vault.purge();
      outbox.purgeExpired();
      await _persist();
      notifyListeners();
    });
    ready = true;
    notifyListeners();
  }

  Future<void> _loadVault() async {
    final raw = await store.readVault();
    vault.contacts
      ..clear()
      ..addEntries(((raw['contacts'] as List?) ?? []).map((e) {
        final c = Contact.fromJson(e as Map<String, dynamic>);
        return MapEntry(c.pin, c);
      }));
    vault.chats
      ..clear()
      ..addEntries(((raw['chats'] as List?) ?? []).map((e) {
        final c = ChatThread.fromJson(e as Map<String, dynamic>);
        return MapEntry(c.pin, c);
      }));
    vault.sessions
      ..clear()
      ..addEntries(((raw['sessions'] as Map?) ?? {}).entries.map((e) {
        return MapEntry(e.key as String, SessionState.fromJson(Map<String, dynamic>.from(e.value as Map)));
      }));
    vault.deletes
      ..clear()
      ..addEntries(((raw['deletes'] as Map?) ?? {}).entries.map((e) {
        return MapEntry(e.key as String, ChatDeleteState.fromJson(Map<String, dynamic>.from(e.value as Map)));
      }));
    vault.callLogs
      ..clear()
      ..addAll(((raw['callLogs'] as List?) ?? []).map((e) => CallLog.fromJson(e as Map<String, dynamic>)));
    vault.sessionCreatedAt
      ..clear()
      ..addAll(Map<String, int>.from((raw['sessionCreatedAt'] as Map?) ?? {}));
    final nudgesRaw = raw['nudges'];
    vault.nudges.loadJson(nudgesRaw is Map ? Map<String, dynamic>.from(nudgesRaw) : null);
    final pending = (raw['outbox'] as List?) ?? [];
    outbox.items.toList();
    for (final item in pending) {
      outbox.enqueue(OutboxItem.fromJson(item as Map<String, dynamic>));
    }
  }

  Future<void> _persist() async {
    await store.writeVault({
      'contacts': vault.contacts.values.map((c) => c.toJson()).toList(),
      'chats': vault.chats.values.map((c) => c.toJson()).toList(),
      'sessions': vault.sessions.map((k, v) => MapEntry(k, v.toJson())),
      'deletes': vault.deletes.map((k, v) => MapEntry(k, v.toJson())),
      'callLogs': vault.callLogs.map((c) => c.toJson()).toList(),
      'sessionCreatedAt': vault.sessionCreatedAt,
      'nudges': vault.nudges.toJson(),
      'outbox': outbox.toJson(),
    });
  }

  Future<void> completeOnboarding({
    required String relayUrl,
    String? inviteCode,
    String? characterId,
  }) async {
    this.relayUrl = relayUrl;
    this.inviteCode = inviteCode;
    identity = await generateIdentity();
    preKeys = await generateLocalPreKeys(identity!);
    await store.writeIdentity(identity!);
    await store.writePreKeys(preKeys!);
    this.characterId = resolveCharacterId(characterId ?? pendingCharacterId, identity!.pin);
    await store.writeSettings({
      'relayUrl': relayUrl,
      'inviteCode': inviteCode,
      'biometric': biometricEnabled,
      'language': languageOverride,
      'characterId': this.characterId,
    });
    relay = RelayClient(baseUrl: relayUrl);
    await relay!.register(identity: identity!, preKeys: preKeys!, inviteCode: inviteCode);
    await connectRelay();
    notifyListeners();
  }

  Future<void> connectRelay() async {
    if (identity == null) return;
    relay ??= RelayClient(baseUrl: relayUrl);
    try {
      await relay!.connect(identity!);
      error = null;
      await _relaySub?.cancel();
      _relaySub = relay!.messages.listen(_onRelay);
      await flushOutbox();
    } catch (e) {
      error = e.toString();
    }
    notifyListeners();
  }

  Future<void> flushOutbox() async {
    if (relay?.connected != true) return;
    await outbox.flush((item) async {
      relay!.sendEnvelope(id: item.id, to: item.toPin, blob: item.blob);
    });
    await _persist();
  }

  Future<void> addContactFromPin(String pin) async {
    final bundle = await relay!.fetchBundle(formatPin(pin));
    await _storeContact(bundle);
  }

  Future<void> addContactFromQr(String raw) async {
    final qr = decodeQrPayload(raw);
    vault.contacts[qr.pin] = Contact(
      pin: qr.pin,
      signPub: qr.signPub,
      dhPub: qr.dhPub,
      characterId: pendingCharacters.remove(qr.pin),
    );
    try {
      final bundle = await relay!.fetchBundle(qr.pin);
      await _storeContact(bundle);
    } catch (_) {
      await _persist();
      notifyListeners();
      await _sendProfile(qr.pin);
    }
  }

  Future<void> _storeContact(PreKeyBundlePublic bundle) async {
    vault.contacts[bundle.pin] = Contact(
      pin: bundle.pin,
      signPub: bundle.identitySignPub,
      dhPub: bundle.identityDhPub,
      characterId: pendingCharacters.remove(bundle.pin) ?? vault.contacts[bundle.pin]?.characterId,
    );
    vault.chats.putIfAbsent(bundle.pin, () => ChatThread(pin: bundle.pin));
    await _persist();
    notifyListeners();
    await _sendProfile(bundle.pin);
  }

  Future<SessionState> _ensureSession(String peerPin) async {
    final existing = vault.sessions[peerPin];
    if (existing != null) return existing;
    final bundle = await relay!.fetchBundle(peerPin);
    final started = await startSessionAlice(identity!, bundle);
    vault.sessions[peerPin] = started.session;
    vault.sessionCreatedAt[peerPin] = DateTime.now().millisecondsSinceEpoch;
    vault.sessions[peerPin]!.established = true;
    // stash x3dh header on first send via a side map
    _pendingX3dh[peerPin] = started.x3dh;
    return started.session;
  }

  final Map<String, X3dhHeader> _pendingX3dh = {};

  void reportError(String message) {
    error = message;
    notifyListeners();
  }

  Future<void> sendText(String peerPin, String body) async {
    await _sendPayload(
      peerPin,
      InnerPayload(type: 'text', id: _uuid.v4(), sentAt: DateTime.now().millisecondsSinceEpoch, body: body),
      preview: body,
    );
  }

  Future<void> sendPing(String peerPin) async {
    await _sendPayload(
      peerPin,
      InnerPayload(type: 'ping', id: _uuid.v4(), sentAt: DateTime.now().millisecondsSinceEpoch, body: 'PING!'),
      preview: 'PING!',
      kind: 'ping',
    );
    if (await Vibration.hasVibrator()) {
      Vibration.vibrate(duration: 80);
    }
  }

  Future<bool> sendNudge(String peerPin) async {
    vault.purge();
    if (!vault.nudges.trySend(peerPin)) {
      error = l10n.fill('nudgeLimit', {'quota': vault.nudges.label(peerPin)});
      notifyListeners();
      return false;
    }
    error = null;
    await _sendPayload(
      peerPin,
      InnerPayload(
        type: 'nudge',
        id: _uuid.v4(),
        sentAt: DateTime.now().millisecondsSinceEpoch,
        body: 'NUDGE',
        characterId: characterId,
      ),
      preview: 'NUDGE',
      kind: 'nudge',
      characterId: characterId,
    );
    lastNudgePin = peerPin;
    lastNudgeCharacter = characterId;
    nudgeNonce++;
    await haptics.nudge();
    notifyListeners();
    return true;
  }

  Future<void> sendWink(String peerPin, String winkId) async {
    if (!isWinkId(winkId)) return;
    final snapshot = characterId;
    await _sendPayload(
      peerPin,
      InnerPayload(
        type: 'wink',
        id: _uuid.v4(),
        sentAt: DateTime.now().millisecondsSinceEpoch,
        body: winkId,
        characterId: snapshot,
      ),
      preview: winkLabel(winkId),
      kind: 'wink',
      messageBody: winkId,
      characterId: snapshot,
    );
    lastWinkChat = peerPin;
    lastWinkId = winkId;
    lastWinkCharacter = snapshot;
    winkNonce++;
    notifyListeners();
  }

  Future<void> sendSticker(String peerPin, String stickerId) async {
    if (!isStickerId(stickerId)) return;
    await _sendPayload(
      peerPin,
      InnerPayload(type: 'sticker', id: _uuid.v4(), sentAt: DateTime.now().millisecondsSinceEpoch, body: stickerId),
      preview: stickerLabel(stickerId),
      kind: 'sticker',
      messageBody: stickerId,
    );
  }

  Future<void> sendGif(String peerPin, Uint8List bytes) async {
    assertGifPayload(bytes);
    final b64 = bytesToB64(bytes);
    await _sendPayload(
      peerPin,
      InnerPayload(
        type: 'gif',
        id: _uuid.v4(),
        sentAt: DateTime.now().millisecondsSinceEpoch,
        body: 'GIF',
        mediaMime: gifMime,
        mediaB64: b64,
      ),
      preview: 'GIF',
      kind: 'gif',
      mediaB64: b64,
      mediaMime: gifMime,
    );
  }

  Future<void> sendVoiceNote(String peerPin, Uint8List bytes, {int? durationMs}) async {
    assertVoicePayload(bytes);
    await _sendMedia(peerPin, 'voice_note', voiceMime, bytes, 'VOICE', durationMs: durationMs);
  }

  Future<void> sendPhoto(String peerPin, Uint8List bytes) async {
    assertPhotoPayload(bytes);
    await _sendMedia(peerPin, 'photo', photoMime, bytes, 'PHOTO');
  }

  Future<void> sendVideo(String peerPin, Uint8List bytes) async {
    assertVideoPayload(bytes);
    await _sendMedia(peerPin, 'video', videoMime, bytes, 'VIDEO');
  }

  Future<void> _sendMedia(
    String peerPin,
    String kind,
    String mime,
    Uint8List bytes,
    String preview, {
    int? durationMs,
  }) async {
    final b64 = bytesToB64(bytes);
    await _sendPayload(
      peerPin,
      InnerPayload(
        type: kind,
        id: _uuid.v4(),
        sentAt: DateTime.now().millisecondsSinceEpoch,
        body: preview,
        mediaMime: mime,
        mediaB64: b64,
        viewOnce: kind == 'photo' || kind == 'video',
      ),
      preview: preview,
      kind: kind,
      mediaB64: b64,
      mediaMime: mime,
      durationMs: durationMs,
    );
  }

  Future<void> listenVoiceNote(String pin, String id) async {
    vault.markVoiceListened(pin, id);
    await _persist();
    notifyListeners();
  }

  /// Copies view-once bytes for the protected viewer, then zeros the vault buffer.
  Uint8List? consumeViewOnce(String pin, String id) {
    ChatMessage? match;
    for (final m in vault.chats[pin]?.messages ?? const <ChatMessage>[]) {
      if (m.id == id) match = m;
    }
    if (match == null || match.mediaB64 == null || match.viewOnceSpent) return null;
    final bytes = b64ToBytes(match.mediaB64!);
    final opened = vault.openViewOnce(pin, id);
    if (opened == null) {
      zeroBytes(bytes);
      return null;
    }
    _persist();
    notifyListeners();
    return bytes;
  }

  Future<void> setDisappear(String peerPin, int seconds) async {
    final chat = vault.chats.putIfAbsent(peerPin, () => ChatThread(pin: peerPin));
    chat.disappearSeconds = clampDisappearSeconds(seconds);
    await _sendPayload(
      peerPin,
      InnerPayload(
        type: 'disappear',
        id: _uuid.v4(),
        sentAt: DateTime.now().millisecondsSinceEpoch,
        disappearSeconds: chat.disappearSeconds,
      ),
      preview: l10n.fill('disappearTimer', {'timer': _label(chat.disappearSeconds)}),
      kind: 'system',
    );
  }

  String _label(int seconds) {
    if (seconds < 60) return '${seconds}s';
    if (seconds < 3600) return '${seconds ~/ 60}m';
    return '${seconds ~/ 3600}h';
  }

  Future<void> _sendPayload(
    String peerPin,
    InnerPayload payload, {
    required String preview,
    String kind = 'text',
    String? messageBody,
    String? mediaB64,
    String? mediaMime,
    String? characterId,
    int? durationMs,
  }) async {
    vault.purge();
    outbox.purgeExpired();
    final silent = payload.type == 'receipt' ||
        payload.type == 'call_signal' ||
        payload.type == 'chat_delete_request' ||
        payload.type == 'profile';
    final chat = vault.chats.putIfAbsent(peerPin, () => ChatThread(pin: peerPin));
    final msg = ChatMessage(
      id: payload.id,
      chatPin: peerPin,
      outgoing: true,
      body: messageBody ?? preview,
      sentAt: payload.sentAt,
      kind: kind,
      mediaB64: mediaB64,
      mediaMime: mediaMime,
      characterId: characterId,
      viewOnce: kind == 'photo' || kind == 'video',
      durationMs: durationMs,
      expiresAt: expiresAtMs(payload.sentAt, chat.disappearSeconds),
    );
    if (!silent && preview.isNotEmpty) {
      chat.messages.add(msg);
      notifyListeners();
    }

    try {
      final session = await _ensureSession(peerPin);
      final x3dh = _pendingX3dh.remove(peerPin);
      final envelope = await encryptPayload(identity!, peerPin, session, payload, x3dh: x3dh);
      final blob = envelope.encodeBlob();
      final envId = payload.id;
      if (relay?.connected == true) {
        relay!.sendEnvelope(id: envId, to: peerPin, blob: blob);
        msg.status = 'sent';
      } else {
        outbox.enqueue(OutboxItem(id: envId, toPin: peerPin, blob: blob, createdAt: payload.sentAt));
        await _sendNearby(peerPin, blob);
      }
    } catch (e) {
      msg.status = 'sending';
      error = e.toString();
    }
    await _persist();
    notifyListeners();
  }

  Future<void> _sendNearby(String peerPin, String blob) async {
    nearby ??= NativeNearbyTransport(defaultTargetPlatform == TargetPlatform.iOS ? 'multipeer' : 'ble');
    try {
      await nearby!.start();
      await nearby!.advertise(identity!.pin);
      final peers = await nearby!.discover();
      final contact = vault.contacts[peerPin];
      if (contact == null) return;
      // Nearby wrap uses identity DH shared secret as a transport key; payload remains E2EE.
      final shared = await x25519Shared(identity!.dh.secretKey, b64ToBytes(contact.dhPub));
      final frame = await sealNearby(
        shared,
        NearbyEnvelope(fromPin: identity!.pin, toPin: peerPin, blob: blob),
      );
      for (final peer in peers) {
        await nearby!.send(peer['id'] ?? peerPin, frame);
      }
    } catch (_) {}
  }

  Future<void> _onRelay(Map<String, dynamic> msg) async {
    final type = msg['type'];
    if (type == 'envelope') {
      await _onEnvelope(msg['id'] as String, msg['from'] as String, msg['blob'] as String);
    } else if (type == 'delivered') {
      _markStatus(msg['id'] as String, 'delivered');
    } else if (type == 'chat_delete') {
      await _onRemoteDelete(msg['from'] as String, mutual: msg['mutual'] == true);
    } else if (type == 'pair_wiped') {
      vault.fullWipe(msg['peer'] as String);
      await _persist();
    }
    notifyListeners();
  }

  Future<void> _onEnvelope(String id, String from, String blob) async {
    vault.purge();
    final envelope = SessionEnvelope.decodeBlob(blob);
    SessionState session;
    if (envelope.kind == 'prekey' || vault.sessions[from] == null) {
      session = await startSessionBob(identity!, preKeys!, envelope);
      vault.sessions[from] = session;
      vault.sessionCreatedAt[from] = DateTime.now().millisecondsSinceEpoch;
    } else {
      session = vault.sessions[from]!;
    }
    final payload = await decryptPayload(session, envelope);
    relay?.ack(id);
    await _applyPayload(from, payload);
    await _persist();
  }

  Future<void> _applyPayload(String from, InnerPayload payload) async {
    vault.contacts.putIfAbsent(
      from,
      () => Contact(pin: from, signPub: '', dhPub: ''),
    );
    if (payload.type == 'chat_delete_request') {
      await _onRemoteDelete(from, mutual: false);
      return;
    }
    if (payload.type == 'receipt') {
      _markStatus(payload.targetId ?? '', payload.receipt == 'read' ? 'read' : 'delivered');
      return;
    }
    if (payload.type == 'disappear') {
      final chat = vault.chats.putIfAbsent(from, () => ChatThread(pin: from));
      chat.disappearSeconds = clampDisappearSeconds(payload.disappearSeconds);
      chat.messages.add(ChatMessage(
        id: payload.id,
        chatPin: from,
        outgoing: false,
        body: l10n.t('disappearUpdated'),
        sentAt: payload.sentAt,
        kind: 'system',
        status: 'read',
        expiresAt: expiresAtMs(payload.sentAt, chat.disappearSeconds),
      ));
      return;
    }
    if (payload.type == 'call_signal') {
      await _onCallSignal(from, payload.call ?? {});
      return;
    }
    if (payload.type == 'nudge') {
      if (!vault.nudges.tryAccept(from)) {
        return;
      }
      final chat = vault.chats.putIfAbsent(from, () => ChatThread(pin: from));
      chat.messages.add(ChatMessage(
        id: payload.id,
        chatPin: from,
        outgoing: false,
        body: 'NUDGE',
        sentAt: payload.sentAt,
        kind: 'nudge',
        status: 'delivered',
        characterId: payload.characterId,
        expiresAt: unreadExpiresAtMs(payload.sentAt),
      ));
      lastNudgePin = from;
      lastNudgeCharacter = resolveCharacterId(payload.characterId, from);
      nudgeNonce++;
      await haptics.nudge();
      await _sendPayload(
        from,
        InnerPayload(
          type: 'receipt',
          id: _uuid.v4(),
          sentAt: DateTime.now().millisecondsSinceEpoch,
          receipt: 'delivered',
          targetId: payload.id,
        ),
        preview: '',
        kind: 'system',
      );
      if (activeChatPin == from) await markChatRead(from);
      return;
    }
    if (payload.type == 'wink') {
      if (!isWinkId(payload.body)) return;
      final chat = vault.chats.putIfAbsent(from, () => ChatThread(pin: from));
      chat.messages.add(ChatMessage(
        id: payload.id,
        chatPin: from,
        outgoing: false,
        body: payload.body!,
        sentAt: payload.sentAt,
        kind: 'wink',
        status: 'delivered',
        characterId: payload.characterId,
        expiresAt: unreadExpiresAtMs(payload.sentAt),
      ));
      final incomingCharacter = resolveCharacterId(payload.characterId, from);
      final contact = vault.contacts[from];
      if (contact != null) {
        contact.characterId = incomingCharacter;
      }
      lastWinkChat = from;
      lastWinkId = payload.body;
      lastWinkCharacter = incomingCharacter;
      winkNonce++;
      await _sendPayload(
        from,
        InnerPayload(
          type: 'receipt',
          id: _uuid.v4(),
          sentAt: DateTime.now().millisecondsSinceEpoch,
          receipt: 'delivered',
          targetId: payload.id,
        ),
        preview: '',
        kind: 'system',
      );
      if (activeChatPin == from) await markChatRead(from);
      return;
    }
    if (payload.type == 'sticker') {
      if (!isStickerId(payload.body)) return;
      final chat = vault.chats.putIfAbsent(from, () => ChatThread(pin: from));
      chat.messages.add(ChatMessage(
        id: payload.id,
        chatPin: from,
        outgoing: false,
        body: payload.body!,
        sentAt: payload.sentAt,
        kind: 'sticker',
        status: 'delivered',
        expiresAt: unreadExpiresAtMs(payload.sentAt),
      ));
      await _sendPayload(
        from,
        InnerPayload(
          type: 'receipt',
          id: _uuid.v4(),
          sentAt: DateTime.now().millisecondsSinceEpoch,
          receipt: 'delivered',
          targetId: payload.id,
        ),
        preview: '',
        kind: 'system',
      );
      if (activeChatPin == from) await markChatRead(from);
      return;
    }
    if (payload.type == 'profile') {
      final id = resolveCharacterId(payload.characterId, from);
      final contact = vault.contacts[from];
      if (contact != null) {
        contact.characterId = id;
      } else {
        pendingCharacters[from] = id;
      }
      await _persist();
      notifyListeners();
      return;
    }
    if (payload.type == 'gif') {
      if (payload.mediaB64 == null || payload.mediaMime != gifMime) return;
      try {
        assertGifPayload(b64ToBytes(payload.mediaB64!));
      } catch (_) {
        return;
      }
      await _storeIncomingMedia(from, payload, 'gif', 'GIF');
      return;
    }
    if (payload.type == 'voice_note' || payload.type == 'photo' || payload.type == 'video') {
      if (payload.mediaB64 == null) return;
      try {
        final bytes = b64ToBytes(payload.mediaB64!);
        if (payload.type == 'voice_note') {
          assertVoicePayload(bytes);
        } else if (payload.type == 'photo') {
          assertPhotoPayload(bytes);
        } else {
          assertVideoPayload(bytes);
        }
      } catch (_) {
        return;
      }
      final preview = payload.type == 'voice_note' ? 'VOICE' : payload.type == 'photo' ? 'PHOTO' : 'VIDEO';
      await _storeIncomingMedia(from, payload, payload.type, preview);
      return;
    }
    final chat = vault.chats.putIfAbsent(from, () => ChatThread(pin: from));
    final body = payload.type == 'ping'
        ? 'PING!'
        : payload.type == 'screenshot'
            ? l10n.t('screenshotCaptured')
            : (payload.body ?? '');
    chat.messages.add(ChatMessage(
      id: payload.id,
      chatPin: from,
      outgoing: false,
      body: body,
      sentAt: payload.sentAt,
      kind: payload.type == 'ping' ? 'ping' : payload.type == 'screenshot' ? 'screenshot' : 'text',
      status: 'delivered',
      expiresAt: unreadExpiresAtMs(payload.sentAt),
    ));
    await _sendPayload(
      from,
      InnerPayload(
        type: 'receipt',
        id: _uuid.v4(),
        sentAt: DateTime.now().millisecondsSinceEpoch,
        receipt: 'delivered',
        targetId: payload.id,
      ),
      preview: '',
      kind: 'system',
    );
    if (activeChatPin == from) await markChatRead(from);
    if (payload.type == 'ping' && await Vibration.hasVibrator()) {
      Vibration.vibrate(duration: 120);
    }
  }

  Future<void> _storeIncomingMedia(String from, InnerPayload payload, String kind, String preview) async {
    final chat = vault.chats.putIfAbsent(from, () => ChatThread(pin: from));
    chat.messages.add(ChatMessage(
      id: payload.id,
      chatPin: from,
      outgoing: false,
      body: preview,
      sentAt: payload.sentAt,
      kind: kind,
      mediaB64: payload.mediaB64,
      mediaMime: payload.mediaMime,
      viewOnce: kind == 'photo' || kind == 'video',
      durationMs: kind == 'voice_note' ? 14000 : null,
      status: 'delivered',
      expiresAt: unreadExpiresAtMs(payload.sentAt),
    ));
    await _sendPayload(
      from,
      InnerPayload(
        type: 'receipt',
        id: _uuid.v4(),
        sentAt: DateTime.now().millisecondsSinceEpoch,
        receipt: 'delivered',
        targetId: payload.id,
      ),
      preview: '',
      kind: 'system',
    );
    if (activeChatPin == from) await markChatRead(from);
    await _persist();
    notifyListeners();
  }

  void _markStatus(String id, String status) {
    for (final chat in vault.chats.values) {
      for (final m in chat.messages) {
        if (m.id == id) m.status = status;
      }
    }
  }

  Future<void> markChatRead(String pin) async {
    final chat = vault.chats[pin];
    if (chat == null) return;
    final unreadIds = chat.messages.where((m) => m.unread).map((m) => m.id).toList();
    vault.markChatRead(pin);
    for (final id in unreadIds) {
      await _sendPayload(
        pin,
        InnerPayload(
          type: 'receipt',
          id: _uuid.v4(),
          sentAt: DateTime.now().millisecondsSinceEpoch,
          receipt: 'read',
          targetId: id,
        ),
        preview: '',
        kind: 'system',
      );
    }
    await _persist();
    notifyListeners();
  }

  Future<void> deleteChat(String pin) async {
    final outcome = vault.localDelete(pin);
    if (outcome.sendDeleteRequest) {
      try {
        await _sendPayload(
          pin,
          InnerPayload(
            type: 'chat_delete_request',
            id: _uuid.v4(),
            sentAt: DateTime.now().millisecondsSinceEpoch,
          ),
          preview: '',
          kind: 'system',
        );
        vault.chats.remove(pin);
      } catch (_) {}
      relay?.chatDelete(pin);
    }
    if (outcome.fullWipe) vault.fullWipe(pin);
    await _persist();
    notifyListeners();
  }

  Future<void> _onRemoteDelete(String from, {required bool mutual}) async {
    final outcome = vault.remoteDelete(from);
    if (outcome.fullWipe || mutual) {
      vault.fullWipe(from);
    } else {
      final chat = vault.chats[from];
      chat?.messages.add(ChatMessage(
        id: _uuid.v4(),
        chatPin: from,
        outgoing: false,
        body: 'Contact wiped their copy of this chat',
        sentAt: DateTime.now().millisecondsSinceEpoch,
        kind: 'system',
        status: 'read',
      ));
    }
    await _persist();
  }

  Future<void> startCall(String peerPin, {required bool video}) async {
    vault.callLogs.add(CallLog(
      id: _uuid.v4(),
      chatPin: peerPin,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      video: video,
      outgoing: true,
    ));
    await calls.start(
      video: video,
      turn: relay?.turn,
      sendSignal: (signal) => _sendPayload(
        peerPin,
        InnerPayload(
          type: 'call_signal',
          id: _uuid.v4(),
          sentAt: DateTime.now().millisecondsSinceEpoch,
          call: signal,
        ),
        preview: '',
        kind: 'system',
      ),
    );
    final offer = await calls.createOffer();
    await _sendPayload(
      peerPin,
      InnerPayload(
        type: 'call_signal',
        id: _uuid.v4(),
        sentAt: DateTime.now().millisecondsSinceEpoch,
        call: {...offer, 'video': video},
      ),
      preview: video ? 'Video call' : 'Voice call',
      kind: 'system',
    );
    notifyListeners();
  }

  Future<void> acceptCall() async {
    final from = incomingCallFrom;
    final offer = incomingOffer;
    if (from == null || offer == null) return;
    await calls.start(
      video: incomingVideo,
      turn: relay?.turn,
      sendSignal: (signal) => _sendPayload(
        from,
        InnerPayload(
          type: 'call_signal',
          id: _uuid.v4(),
          sentAt: DateTime.now().millisecondsSinceEpoch,
          call: signal,
        ),
        preview: '',
        kind: 'system',
      ),
    );
    final answer = await calls.acceptOffer(offer);
    await _sendPayload(
      from,
      InnerPayload(
        type: 'call_signal',
        id: _uuid.v4(),
        sentAt: DateTime.now().millisecondsSinceEpoch,
        call: answer,
      ),
      preview: '',
      kind: 'system',
    );
    incomingCallFrom = null;
    incomingOffer = null;
    notifyListeners();
  }

  Future<void> _onCallSignal(String from, Map<String, dynamic> signal) async {
    final kind = signal['kind'];
    if (kind == 'offer') {
      incomingCallFrom = from;
      incomingOffer = signal;
      incomingVideo = signal['video'] == true;
    } else if (kind == 'answer') {
      await calls.acceptAnswer(signal);
    } else if (kind == 'ice') {
      await calls.addIce(signal);
    } else if (kind == 'hangup') {
      await calls.hangup();
    }
  }

  Future<void> hangup(String peerPin) async {
    await calls.hangup();
    await _sendPayload(
      peerPin,
      InnerPayload(
        type: 'call_signal',
        id: _uuid.v4(),
        sentAt: DateTime.now().millisecondsSinceEpoch,
        call: {'kind': 'hangup'},
      ),
      preview: '',
      kind: 'system',
    );
  }

  Future<void> _onPrivacyEvent(String event) async {
    if (event == 'screenshot' || event == 'recording') {
      for (final pin in vault.chats.keys) {
        await _sendPayload(
          pin,
          InnerPayload(
            type: 'screenshot',
            id: _uuid.v4(),
            sentAt: DateTime.now().millisecondsSinceEpoch,
            body: event == 'screenshot' ? l10n.t('screenshotCaptured') : l10n.t('screenRecording'),
          ),
          preview: event == 'screenshot' ? l10n.t('screenshotCaptured') : l10n.t('screenRecording'),
          kind: 'screenshot',
        );
      }
    }
    if (event == 'background') {
      await privacy.setBlurShield(true);
      if (lockPin != null || biometricEnabled) locked = true;
    }
    if (event == 'foreground') {
      await privacy.setBlurShield(false);
    }
    notifyListeners();
  }

  Future<bool> unlock({String? pin}) async {
    if (pin != null && pin == lockPin) {
      locked = false;
      notifyListeners();
      return true;
    }
    if (biometricEnabled) {
      final auth = LocalAuthentication();
      final ok = await auth.authenticate(localizedReason: l10n.t('unlockReason'));
      if (ok) {
        locked = false;
        notifyListeners();
      }
      return ok;
    }
    return false;
  }

  Future<void> setLockPin(String pin) async {
    lockPin = pin;
    await store.writeLockPin(pin);
    notifyListeners();
  }

  Future<void> setBiometric(bool enabled) async {
    biometricEnabled = enabled;
    await _writeSettings();
    notifyListeners();
  }

  void refreshSystemLocale([List<ui.Locale>? locales]) {
    final tags = (locales ?? ui.PlatformDispatcher.instance.locales).map((l) => l.toLanguageTag()).toList();
    resolvedLanguage = resolveLanguage(osLanguageCodes: tags, override: languageOverride);
    notifyListeners();
  }

  Future<void> setLanguage(String value) async {
    languageOverride = value == 'system' || supportedLanguages.contains(value) ? value : 'system';
    refreshSystemLocale();
    await _writeSettings();
  }

  Future<void> setCharacter(String id) async {
    if (!isCharacterId(id)) return;
    characterId = id;
    pendingCharacterId = id;
    await _writeSettings();
    notifyListeners();
    if (identity == null) return;
    for (final pin in vault.contacts.keys.toList()) {
      await _sendProfile(pin);
    }
  }

  String characterFor(String pin) {
    if (identity?.pin == pin) return characterId;
    final stored = vault.contacts[pin]?.characterId ?? pendingCharacters[pin];
    return resolveCharacterId(stored, pin);
  }

  void _loadAvatar(Map<String, dynamic> settings) {
    characterId = resolveCharacterId(settings['characterId'] as String?, identity?.pin ?? 'ARK8');
    pendingCharacterId = characterId;
  }

  Future<void> _sendProfile(String peerPin) async {
    if (identity == null) return;
    await _sendPayload(
      peerPin,
      InnerPayload(
        type: 'profile',
        id: _uuid.v4(),
        sentAt: DateTime.now().millisecondsSinceEpoch,
        characterId: characterId,
      ),
      preview: '',
      kind: 'system',
    );
  }

  Future<void> _writeSettings() async {
    final settings = await store.readSettings();
    settings['relayUrl'] = relayUrl;
    settings['inviteCode'] = inviteCode;
    settings['biometric'] = biometricEnabled;
    settings['language'] = languageOverride;
    settings['characterId'] = characterId;
    await store.writeSettings(settings);
  }

  Future<void> panicWipe() async {
    await calls.hangup();
    await relay?.disconnect();
    await store.panicWipe();
    identity = null;
    preKeys = null;
    languageOverride = 'system';
    characterId = 'ark8_char_1';
    pendingCharacterId = 'ark8_char_1';
    pendingCharacters.clear();
    refreshSystemLocale();
    vault.chats.clear();
    vault.contacts.clear();
    vault.sessions.clear();
    vault.deletes.clear();
    vault.callLogs.clear();
    locked = false;
    lockPin = null;
    notifyListeners();
  }

  Future<String> safetyFor(String pin) async {
    final contact = vault.contacts[pin]!;
    return safetyNumber(
      identity!.sign.publicKey,
      identity!.pin,
      b64ToBytes(contact.signPub),
      contact.pin,
    );
  }

  Future<void> verifyContact(String pin) async {
    vault.contacts[pin]?.verified = true;
    await _persist();
    notifyListeners();
  }

  @override
  void dispose() {
    _purgeTimer?.cancel();
    _relaySub?.cancel();
    _privacySub?.cancel();
    super.dispose();
  }
}
