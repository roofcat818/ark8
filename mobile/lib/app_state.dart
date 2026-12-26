import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:uuid/uuid.dart';
import 'package:vibration/vibration.dart';
import 'chat_theme.dart';
import 'config.dart';
import 'crypto/crypto.dart';
import 'l10n/ark8_l10n.dart';
import 'l10n/locale_resolve.dart';
import 'message_status.dart';
import 'models.dart';
import 'contact_sync.dart';
import 'relay_recovery.dart';
import 'services/background_sync.dart';
import 'services/call_service.dart';
import 'services/haptics.dart';
import 'services/notifications.dart';
import 'services/nearby_native.dart';
import 'services/permissions.dart';
import 'services/privacy.dart';
import 'services/relay_client.dart';
import 'services/secure_store.dart';
import 'theme.dart';

class PendingContact {
  PendingContact({
    required this.pin,
    required this.signPub,
    required this.dhPub,
    this.suggestedName,
    this.characterId,
    this.photoB64,
  });

  final String pin;
  final String signPub;
  final String dhPub;
  final String? suggestedName;
  final String? characterId;
  final String? photoB64;

  factory PendingContact.fromBundle(
    PreKeyBundlePublic bundle, {
    String? suggestedName,
    String? characterId,
    String? photoB64,
  }) {
    return PendingContact(
      pin: bundle.pin,
      signPub: bundle.identitySignPub,
      dhPub: bundle.identityDhPub,
      suggestedName: suggestedName,
      characterId: characterId,
      photoB64: photoB64,
    );
  }
}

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
  Future<void> _cryptoChain = Future<void>.value();
  Future<void> _relayChain = Future<void>.value();
  final _handledRelay = <String>{};

  Identity? identity;
  LocalPreKeys? preKeys;
  RelayClient? relay;
  String relayUrl = kDefaultRelayUrl;
  String? inviteCode;
  String nickname = '';
  String cosmeticHandle = '';
  int cosmeticHandleAt = 0;
  String statusPreset = 'available';
  String customStatus = '';
  String appThemeId = 'obsidian_amber';
  String globalChatThemeId = 'amber';
  bool readReceipts = true;
  bool typingIndicator = true;
  bool notificationsEnabled = true;
  bool hideNotificationPreview = true;
  bool appInForeground = true;
  final notifications = NotificationService();
  final backgroundSync = BackgroundSyncBridge();
  StreamSubscription<String>? _backgroundSub;
  int _reconnectAttempt = 0;
  bool callsFromContactsOnly = false;
  bool chatScreenshotProtection = true;
  String? rotatingPin;
  int rotatingPinExpiresAt = 0;
  final typingUntil = <String, int>{};
  bool ready = false;
  bool locked = false;
  bool biometricEnabled = false;
  int autoLockSeconds = 0;
  bool shareOnlineStatus = true;
  bool shareLastSeen = false;
  int? _backgroundedAt;
  String? lockError;
  String? lockPin;
  String? error;
  bool relayConnecting = false;
  String? incomingCallFrom;
  bool incomingVideo = false;
  Map<String, dynamic>? incomingOffer;
  String? activeCallPin;
  bool activeCallVideo = false;
  bool callMinimized = false;
  int? callStartedAt;
  Timer? _incomingCallTimer;
  final permissions = PermissionsService();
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
  String avatarMode = 'robot';
  String? profilePhotoB64;
  final pendingCharacters = <String, String>{};
  final pendingPhotos = <String, String>{};

  Ark8L10n get l10n => Ark8L10n(resolvedLanguage);
  bool get isRtl => isRtlLanguage(resolvedLanguage);
  Timer? _purgeTimer;
  Timer? _aliasTimer;
  Timer? _reconnectTimer;
  StreamSubscription? _relaySub;
  StreamSubscription? _privacySub;
  NativeNearbyTransport? nearby;
  bool _aliasRotating = false;
  bool _relayClosing = false;
  Future<void>? _connectInFlight;
  final pendingPlainSends = <Map<String, dynamic>>[];
  static const aliasTtlMs = 60_000;

  List<ChatThread> get threads {
    vault.purge();
    final list = vault.chats.values.toList()
      ..sort((a, b) => (b.last?.sentAt ?? 0).compareTo(a.last?.sentAt ?? 0));
    return list;
  }

  List<Contact> get incomingRequests => vault.contacts.values.where((c) => c.pendingIncoming).toList()
    ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));

  bool isAcceptedContact(String pin) => vault.contacts[pin]?.accepted ?? false;

  Future<void> boot() async {
    await privacy.disableSecureFlag();
    _privacySub = privacy.events.listen(_onPrivacyEvent);
    _backgroundSub = backgroundSync.events.listen((_) {
      unawaited(syncInBackground());
    });
    unawaited(notifications.init());
    identity = await store.readIdentity();
    preKeys = await store.readPreKeys();
    final settings = await store.readSettings();
    relayUrl = _resolveRelayUrl(settings['relayUrl'] as String?);
    inviteCode = settings['inviteCode'] as String?;
    nickname = (settings['nickname'] as String?)?.trim() ?? '';
    cosmeticHandle = (settings['cosmeticHandle'] as String?) ?? '';
    cosmeticHandleAt = settings['cosmeticHandleAt'] as int? ?? 0;
    statusPreset = settings['statusPreset'] as String? ?? 'available';
    customStatus = (settings['customStatus'] as String?) ?? '';
    appThemeId = settings['appThemeId'] as String? ?? 'obsidian_amber';
    globalChatThemeId = settings['globalChatThemeId'] as String? ?? 'amber';
    Ark8Theme.applyPalette(appThemeId);
    readReceipts = settings['readReceipts'] as bool? ?? true;
    typingIndicator = settings['typingIndicator'] as bool? ?? true;
    notificationsEnabled = settings['notificationsEnabled'] as bool? ?? true;
    hideNotificationPreview = settings['hideNotificationPreview'] as bool? ?? true;
    callsFromContactsOnly = settings['callsFromContactsOnly'] as bool? ?? false;
    chatScreenshotProtection = settings['chatScreenshotProtection'] as bool? ?? true;
    biometricEnabled = settings['biometric'] as bool? ?? false;
    autoLockSeconds = settings['autoLockSeconds'] as int? ?? 0;
    shareOnlineStatus = settings['shareOnlineStatus'] as bool? ?? true;
    shareLastSeen = settings['shareLastSeen'] as bool? ?? false;
    languageOverride = settings['language'] as String? ?? 'system';
    _loadAvatar(settings);
    await refreshCosmeticHandle();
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
    }
    _purgeTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      vault.purge();
      outbox.purgeExpired();
      await _persist();
      notifyListeners();
    });
    _aliasTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      unawaited(_tickAlias());
    });
    ready = true;
    notifyListeners();
    if (identity != null) {
      unawaited(connectRelay());
      unawaited(backgroundSync.startSync());
      if (notificationsEnabled) unawaited(notifications.requestPermission());
    }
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
    pendingPlainSends
      ..clear()
      ..addAll(((raw['pendingPlainSends'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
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
      'pendingPlainSends': pendingPlainSends,
    });
  }

  String _resolveRelayUrl(String? saved) {
    final value = saved?.trim() ?? '';
    if (value.isEmpty || value == kLegacyLocalRelayUrl) return kDefaultRelayUrl;
    return value;
  }

  Future<void> completeOnboarding({
    String? relayUrl,
    String? inviteCode,
    String? characterId,
    String? nickname,
    String? avatarMode,
    String? profilePhotoB64,
  }) async {
    this.relayUrl = _resolveRelayUrl(relayUrl ?? this.relayUrl);
    this.inviteCode = inviteCode?.trim().isEmpty == true ? null : inviteCode?.trim();
    this.nickname = (nickname ?? this.nickname).trim();
    await refreshCosmeticHandle();
    final nextIdentity = await generateIdentity();
    final nextPreKeys = await generateLocalPreKeys(nextIdentity);
    final nextRelay = RelayClient(baseUrl: this.relayUrl);
    await nextRelay.register(
      identity: nextIdentity,
      preKeys: nextPreKeys,
      inviteCode: this.inviteCode,
    );
    identity = nextIdentity;
    preKeys = nextPreKeys;
    await store.writeIdentity(identity!);
    await store.writePreKeys(preKeys!);
    this.characterId = resolveCharacterId(characterId ?? pendingCharacterId, identity!.pin);
    this.avatarMode = avatarMode == 'photo' && (profilePhotoB64 ?? this.profilePhotoB64)?.isNotEmpty == true ? 'photo' : 'robot';
    this.profilePhotoB64 = this.avatarMode == 'photo' ? (profilePhotoB64 ?? this.profilePhotoB64) : null;
    await store.writeSettings({
      'relayUrl': this.relayUrl,
      'inviteCode': this.inviteCode,
      'nickname': this.nickname,
      'cosmeticHandle': cosmeticHandle,
      'cosmeticHandleAt': cosmeticHandleAt,
      'biometric': biometricEnabled,
      'language': languageOverride,
      'characterId': this.characterId,
      'avatarMode': this.avatarMode,
      'profilePhotoB64': this.profilePhotoB64,
    });
    relay = nextRelay;
    await connectRelay();
    notifyListeners();
  }

  Future<List<String>> emojiSasFor(String pin) async {
    final contact = vault.contacts[pin];
    if (identity == null || contact == null || contact.signPub.isEmpty) return const [];
    return emojiSas(identity!.sign.publicKey, b64ToBytes(contact.signPub));
  }

  Future<void> setRelayUrl(String url) async {
    relayUrl = _resolveRelayUrl(url);
    await relay?.disconnect();
    relay = identity == null ? null : RelayClient(baseUrl: relayUrl);
    await _writeSettings();
    if (identity != null) await connectRelay();
    notifyListeners();
  }

  static const _handleTtlMs = 24 * 60 * 60 * 1000;
  static const _handleAdjectives = [
    'amber', 'silent', 'quiet', 'hidden', 'velvet', 'lunar', 'copper', 'misty', 'noble', 'rapid',
  ];
  static const _handleNouns = [
    'fox', 'kite', 'rook', 'vane', 'hex', 'lumen', 'nyx', 'sol', 'wisp', 'owl',
  ];

  String _freshCosmeticHandle() {
    final rng = Random();
    final adjective = _handleAdjectives[rng.nextInt(_handleAdjectives.length)];
    final noun = _handleNouns[rng.nextInt(_handleNouns.length)];
    final suffix = 10 + rng.nextInt(90);
    return '@${adjective}_${noun}_$suffix';
  }

  Future<void> refreshCosmeticHandle() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final expired = cosmeticHandleAt <= 0 || now - cosmeticHandleAt >= _handleTtlMs;
    if (cosmeticHandle.isNotEmpty && !expired) return;
    cosmeticHandle = _freshCosmeticHandle();
    cosmeticHandleAt = now;
    await _writeSettings();
    notifyListeners();
  }

  Future<void> setStatus({required String preset, String? custom}) async {
    statusPreset = preset;
    customStatus = (custom ?? customStatus).trim();
    await _writeSettings();
    notifyListeners();
    if (identity == null) return;
    for (final pin in vault.contacts.keys.toList()) {
      if (isAcceptedContact(pin)) await _sendProfile(pin);
    }
  }

  Future<void> setAppTheme(String id) async {
    appThemeId = ark8Palettes.containsKey(id) ? id : 'obsidian_amber';
    Ark8Theme.applyPalette(appThemeId);
    await _writeSettings();
    notifyListeners();
  }

  Future<void> setGlobalChatTheme(String id) async {
    globalChatThemeId = chatLooks.containsKey(id) ? id : 'amber';
    await _writeSettings();
    notifyListeners();
  }

  Future<void> setContactChatTheme(String pin, String? id) async {
    final contact = vault.contacts[pin];
    if (contact == null) return;
    contact.chatTheme = (id != null && chatLooks.containsKey(id)) ? id : null;
    await _persist();
    notifyListeners();
  }

  ChatLook chatLookFor(String pin) {
    final override = vault.contacts[pin]?.chatTheme;
    return resolveChatLook(override ?? globalChatThemeId);
  }

  Future<void> setPrivacy({
    bool? readReceipts,
    bool? typingIndicator,
    bool? callsFromContactsOnly,
    bool? chatScreenshotProtection,
    bool? shareOnlineStatus,
    bool? shareLastSeen,
  }) async {
    if (readReceipts != null) this.readReceipts = readReceipts;
    if (typingIndicator != null) this.typingIndicator = typingIndicator;
    if (callsFromContactsOnly != null) this.callsFromContactsOnly = callsFromContactsOnly;
    if (chatScreenshotProtection != null) this.chatScreenshotProtection = chatScreenshotProtection;
    if (shareOnlineStatus != null) this.shareOnlineStatus = shareOnlineStatus;
    if (shareLastSeen != null) this.shareLastSeen = shareLastSeen;
    await _writeSettings();
    notifyListeners();
    if (shareOnlineStatus != null && identity != null) {
      for (final pin in vault.contacts.keys.toList()) {
        if (isAcceptedContact(pin)) await _sendProfile(pin);
      }
    }
  }

  Future<void> rotateContactPin() async {
    if (identity == null) return;
    await _ensureRelayReady();
    Object? lastError;
    for (var attempt = 0; attempt < 4; attempt++) {
      final alias = generateAliasPin();
      try {
        await relay!.registerAlias(identity: identity!, aliasPin: alias);
        rotatingPin = alias;
        rotatingPinExpiresAt = DateTime.now().millisecondsSinceEpoch + aliasTtlMs;
        notifyListeners();
        return;
      } catch (e) {
        lastError = e;
        if (needsRelayReregister(e)) {
          try {
            await _reregisterRelay();
            await connectRelay();
          } catch (_) {}
        }
      }
    }
    throw lastError ?? StateError('alias_failed');
  }

  Future<void> _tickAlias() async {
    if (identity == null || relay?.connected != true || _aliasRotating) return;
    final left = rotatingPinExpiresAt - DateTime.now().millisecondsSinceEpoch;
    if (rotatingPin != null && left > 0) return;
    _aliasRotating = true;
    try {
      await rotateContactPin();
    } catch (_) {
      // Keep the last shareable PIN until the next successful relay tick.
    } finally {
      _aliasRotating = false;
    }
  }

  Future<void> sendTyping(String peerPin, {required bool typing}) async {
    if (!typingIndicator || identity == null) return;
    try {
      await _sendPayload(
        peerPin,
        InnerPayload(
          type: 'typing',
          id: _uuid.v4(),
          sentAt: DateTime.now().millisecondsSinceEpoch,
          body: typing ? 'start' : 'stop',
        ),
        preview: '',
        kind: 'system',
      );
    } catch (_) {}
  }

  bool isPeerTyping(String pin) {
    final until = typingUntil[pin];
    return until != null && until > DateTime.now().millisecondsSinceEpoch;
  }

  Future<void> setNickname(String value) async {
    nickname = value.trim();
    await _writeSettings();
    notifyListeners();
    if (identity == null) return;
    for (final pin in vault.contacts.keys.toList()) {
      if (isAcceptedContact(pin)) await _sendProfile(pin);
    }
  }

  String friendlyRelayMessage(Object error) {
    final text = error.toString();
    if (error is TimeoutException || text.contains('TimeoutException')) {
      return l10n.t('relayTimeout');
    }
    if (text.contains('contact_not_found')) return l10n.t('contactNotFound');
    if (text.contains('SocketException') ||
        text.contains('Failed host lookup') ||
        text.contains('Connection refused') ||
        text.contains('Network is unreachable') ||
        text.contains('relay_unavailable') ||
        text.contains('HandshakeException')) {
      return l10n.t('relayOffline');
    }
    if (text.contains('Exception') || text.startsWith('Bad state:')) {
      return l10n.t('relayOffline');
    }
    return text;
  }

  Future<LocalPreKeys> _ensurePreKeys() async {
    if (preKeys != null) return preKeys!;
    if (identity == null) throw StateError('identity_missing');
    preKeys = await generateLocalPreKeys(identity!);
    await store.writePreKeys(preKeys!);
    return preKeys!;
  }

  Future<void> _reregisterRelay() async {
    final keys = await _ensurePreKeys();
    relay ??= RelayClient(baseUrl: relayUrl);
    await relay!.register(
      identity: identity!,
      preKeys: keys,
      inviteCode: inviteCode,
    );
  }

  Future<void> connectRelay() {
    return _connectInFlight ??= _connectRelayBody().whenComplete(() {
      _connectInFlight = null;
    });
  }

  Future<void> _connectRelayBody() async {
    if (identity == null) return;
    _relayClosing = false;
    _reconnectTimer?.cancel();
    relayConnecting = true;
    error = null;
    notifyListeners();
    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        _relayClosing = true;
        await relay?.disconnect();
        relay = RelayClient(baseUrl: relayUrl);
        _relayClosing = false;
        await _relaySub?.cancel();
        _relaySub = relay!.messages.listen(_onRelay);
        try {
          await relay!.connect(identity!).timeout(relayAuthTimeout);
        } catch (e) {
          if (!needsRelayReregister(e)) rethrow;
          await _reregisterRelay();
          await relay!.connect(identity!).timeout(relayAuthTimeout);
        }
        relay!.onDisconnect = _onRelayDisconnect;
        error = null;
        relayConnecting = false;
        _reconnectAttempt = 0;
        notifyListeners();
        await _relaySub?.cancel();
        _relaySub = relay!.messages.listen(_onRelay);
        await relay!.drainInbox(_onRelay);
        await flushOutbox();
        unawaited(_tickAlias());
        return;
      } catch (e) {
        lastError = e;
        _relayClosing = true;
        await relay?.disconnect();
        relay = RelayClient(baseUrl: relayUrl);
        _relayClosing = false;
        if (attempt < 2) {
          await Future<void>.delayed(Duration(seconds: reconnectDelaySeconds(attempt)));
        }
      }
    }
    relayConnecting = false;
    error = friendlyRelayMessage(lastError ?? StateError('relay_unavailable'));
    notifyListeners();
    _scheduleReconnect();
  }

  void _onRelayDisconnect() {
    if (_relayClosing || identity == null) return;
    connectedRelayDropped();
  }

  void connectedRelayDropped() {
    relayConnecting = true;
    notifyListeners();
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_relayClosing || identity == null) return;
    _reconnectTimer?.cancel();
    final delay = reconnectDelaySeconds(_reconnectAttempt);
    _reconnectAttempt += 1;
    _reconnectTimer = Timer(Duration(seconds: delay), () {
      if (identity == null || relay?.connected == true) return;
      unawaited(connectRelay());
    });
  }

  Future<void> flushOutbox() async {
    if (relay?.connected != true) return;
    await _flushPendingPlainSends();
    await outbox.flush((item) async {
      relay!.sendEnvelope(id: item.id, to: item.toPin, blob: item.blob);
      _markStatus(item.id, 'sent');
    });
    for (final item in outbox.items.where((i) => i.status == 'failed')) {
      _markStatus(item.id, 'failed');
    }
    await _persist();
    notifyListeners();
  }

  Future<void> _ensureRelayReady() async {
    if (identity == null) {
      throw StateError('identity_missing');
    }
    relay ??= RelayClient(baseUrl: relayUrl);
    if (relay!.connected != true) {
      await connectRelay();
    }
    if (relay?.connected != true) {
      throw StateError(error ?? l10n.t('relayOffline'));
    }
  }

  Future<void> _ensureLookupReady() async {
    try {
      await _ensureRelayReady();
    } catch (_) {
      await _reregisterRelay();
      await connectRelay();
      await _ensureRelayReady();
    }
  }

  Future<PendingContact> lookupContact(String raw) async {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) throw const FormatException('PIN must be 8 characters');
    await _ensureLookupReady();
    relay ??= RelayClient(baseUrl: relayUrl);
    if (trimmed.contains('ark8:v1:') && !trimmed.startsWith('ark8:v1:')) {
      return lookupContact(trimmed.substring(trimmed.indexOf('ark8:v1:')));
    }
    if (trimmed.startsWith('ark8:v1:')) {
      final qr = decodeQrPayload(trimmed);
      final permanentPin = await derivePin(b64ToBytes(qr.signPub), b64ToBytes(qr.dhPub));
      PreKeyBundlePublic? bundle;
      try {
        bundle = await relay!.fetchBundle(qr.pin);
      } catch (_) {
        bundle = await relay!.fetchBundle(permanentPin);
      }
      if (bundle.identitySignPub != qr.signPub || bundle.identityDhPub != qr.dhPub) {
        throw StateError('bundle PIN does not match identity keys');
      }
      return PendingContact.fromBundle(
        bundle,
        suggestedName: vault.contacts[bundle.pin]?.displayName,
        characterId: pendingCharacters[bundle.pin] ?? vault.contacts[bundle.pin]?.characterId,
        photoB64: pendingPhotos[bundle.pin] ?? vault.contacts[bundle.pin]?.photoB64,
      );
    }
    PreKeyBundlePublic bundle;
    try {
      bundle = await relay!.fetchBundle(formatPin(trimmed));
    } catch (e) {
      if (!needsRelayReregister(e) && !e.toString().contains('contact_not_found')) rethrow;
      await _reregisterRelay();
      await connectRelay();
      bundle = await relay!.fetchBundle(formatPin(trimmed));
    }
    return PendingContact.fromBundle(
      bundle,
      suggestedName: vault.contacts[bundle.pin]?.displayName,
      characterId: pendingCharacters[bundle.pin] ?? vault.contacts[bundle.pin]?.characterId,
      photoB64: pendingPhotos[bundle.pin] ?? vault.contacts[bundle.pin]?.photoB64,
    );
  }

  Future<void> addContactFromPin(String pin) async {
    final pending = await lookupContact(pin);
    await sendContactRequest(pending, pending.suggestedName ?? '');
  }

  Future<void> addContactFromQr(String raw) async {
    final pending = await lookupContact(raw);
    await sendContactRequest(pending, pending.suggestedName ?? '');
  }

  Future<void> sendContactRequest(PendingContact pending, String displayName) async {
    if (identity != null && pending.pin == identity!.pin) {
      throw StateError('contact_not_found');
    }
    final existing = vault.contacts[pending.pin];
    final handshake = onOutgoingContactRequest(existing?.linkStatus);
    if (handshake == ContactHandshake.keep) {
      vault.chats.putIfAbsent(pending.pin, () => ChatThread(pin: pending.pin));
      await _persist();
      notifyListeners();
      return;
    }
    final name = displayName.trim();
    vault.contacts[pending.pin] = Contact(
      pin: pending.pin,
      signPub: pending.signPub,
      dhPub: pending.dhPub,
      displayName: name.isEmpty ? (existing?.displayName ?? pending.suggestedName) : name,
      verified: existing?.verified ?? false,
      characterId: pending.characterId ?? pendingCharacters.remove(pending.pin) ?? existing?.characterId,
      photoB64: pending.photoB64 ?? pendingPhotos.remove(pending.pin) ?? existing?.photoB64,
      status: existing?.status,
      statusText: existing?.statusText,
      linkStatus: handshake == ContactHandshake.accept ? 'accepted' : 'pending_outgoing',
      nameCustomized: name.isNotEmpty || (existing?.nameCustomized ?? false),
    );
    vault.chats.putIfAbsent(pending.pin, () => ChatThread(pin: pending.pin));
    await _persist();
    notifyListeners();
    await _ensureLookupReady();
    final signal = handshake == ContactHandshake.accept ? 'contact_accept' : 'contact_request';
    var sent = await _sendContactSignal(pending.pin, signal);
    if (!sent) {
      await _reregisterRelay();
      await connectRelay();
      sent = await _sendContactSignal(pending.pin, signal);
    }
    if (!sent) throw StateError(error ?? 'send_failed');
  }

  Future<void> acceptContact(String pin, String displayName) async {
    final contact = vault.contacts[pin];
    if (contact == null) return;
    final name = displayName.trim();
    if (name.isNotEmpty) {
      contact.displayName = name;
      contact.nameCustomized = true;
    }
    contact.linkStatus = 'accepted';
    vault.chats.putIfAbsent(pin, () => ChatThread(pin: pin));
    await _persist();
    notifyListeners();
    try {
      await _ensureRelayReady();
      await _sendContactSignal(pin, 'contact_accept');
    } catch (_) {}
  }

  Future<void> declineContact(String pin) async {
    final contact = vault.contacts[pin];
    if (contact == null) return;
    try {
      await _ensureRelayReady();
      await _sendContactSignal(pin, 'contact_decline');
    } catch (_) {}
    vault.contacts.remove(pin);
    vault.chats.remove(pin);
    vault.sessions.remove(pin);
    await _persist();
    notifyListeners();
  }

  Future<bool> _sendContactSignal(String peerPin, String type) async {
    if (identity == null) return false;
    return _sendPayload(
      peerPin,
      InnerPayload(
        type: type,
        id: _uuid.v4(),
        sentAt: DateTime.now().millisecondsSinceEpoch,
        body: nickname.isEmpty ? null : nickname,
        characterId: characterId,
        status: shareOnlineStatus ? statusPreset : 'invisible',
        statusText: shareOnlineStatus && customStatus.trim().isNotEmpty ? customStatus.trim() : null,
        mediaMime: 'image/jpeg',
        mediaB64: avatarMode == 'photo' ? profilePhotoB64 : '',
        pin: identity!.pin,
        identitySignPub: bytesToB64(identity!.sign.publicKey),
        identityDhPub: bytesToB64(identity!.dh.publicKey),
      ),
      preview: '',
      kind: 'system',
    );
  }

  Future<void> onAppPaused() async {
    appInForeground = false;
    await backgroundSync.beginBackgroundTask();
    await backgroundSync.startSync();
    await flushOutbox();
    notifyListeners();
  }

  Future<void> onAppResumed() async {
    appInForeground = true;
    await backgroundSync.endBackgroundTask();
    if (identity == null) return;
    if (relay?.connected != true) {
      await connectRelay();
    } else {
      await relay!.drainInbox(_onRelay);
      await flushOutbox();
    }
    await _tickAlias();
  }

  Future<void> syncInBackground() async {
    if (identity == null) return;
    if (relay?.connected != true) {
      await connectRelay();
    } else {
      await relay!.drainInbox(_onRelay);
      await flushOutbox();
    }
  }

  Future<void> setNotifications({bool? enabled, bool? hidePreview}) async {
    if (enabled != null) notificationsEnabled = enabled;
    if (hidePreview != null) hideNotificationPreview = hidePreview;
    await _writeSettings();
    if (notificationsEnabled) {
      await notifications.requestPermission();
      await backgroundSync.startSync();
    }
    notifyListeners();
  }

  Future<void> _notifyIncoming(String from, String kind, String preview) async {
    final contact = vault.contacts[from];
    final decision = notificationForIncoming(
      l10n: l10n,
      notificationsEnabled: notificationsEnabled,
      hidePreview: hideNotificationPreview,
      locked: locked,
      appInForeground: appInForeground,
      activeChatPin: activeChatPin,
      fromPin: from,
      senderName: contact?.label ?? from,
      kind: kind,
      preview: preview,
    );
    await notifications.showIncoming(decision: decision, payload: from);
  }

  void _applyPeerProfile(Contact contact, InnerPayload payload, {required bool allowRename}) {
    final id = resolveCharacterId(payload.characterId, contact.pin);
    contact.characterId = id;
    final incomingName = payload.body?.trim();
    if (allowRename && !contact.nameCustomized && incomingName != null && incomingName.isNotEmpty) {
      contact.displayName = incomingName;
    }
    if (payload.status != null) contact.status = payload.status;
    if (payload.statusText != null) contact.statusText = payload.statusText;
    if (payload.mediaMime == 'image/jpeg') {
      contact.photoB64 = (payload.mediaB64 != null && payload.mediaB64!.isNotEmpty) ? payload.mediaB64 : null;
    }
    if (payload.identitySignPub != null && payload.identitySignPub!.isNotEmpty) {
      final changed = contactKeysChanged(
        contact,
        signPub: payload.identitySignPub,
        dhPub: payload.identityDhPub,
      );
      if (changed || contact.signPub.isEmpty || contact.dhPub.isEmpty) {
        vault.contacts[contact.pin] = mergeContact(
          existing: contact,
          pin: contact.pin,
          signPub: payload.identitySignPub,
          dhPub: payload.identityDhPub,
        );
        if (changed) {
          vault.sessions.remove(contact.pin);
          vault.sessionCreatedAt.remove(contact.pin);
        }
      }
    }
  }

  Future<SessionState> _ensureSession(String peerPin) async {
    final existing = vault.sessions[peerPin];
    if (existing != null) return existing;
    try {
      final bundle = await relay!.fetchBundle(peerPin);
      final contact = vault.contacts[peerPin];
      if (contact != null && contactKeysChanged(contact, signPub: bundle.identitySignPub, dhPub: bundle.identityDhPub)) {
        vault.contacts[peerPin] = mergeContact(
          existing: contact,
          pin: peerPin,
          signPub: bundle.identitySignPub,
          dhPub: bundle.identityDhPub,
        );
      }
      final started = await startSessionAlice(identity!, bundle);
      vault.sessions[peerPin] = started.session;
      vault.sessionCreatedAt[peerPin] = DateTime.now().millisecondsSinceEpoch;
      vault.sessions[peerPin]!.established = true;
      _pendingX3dh[peerPin] = started.x3dh;
      return started.session;
    } catch (e) {
      vault.sessions.remove(peerPin);
      rethrow;
    }
  }

  Future<void> _flushPendingPlainSends() async {
    if (pendingPlainSends.isEmpty) return;
    final queued = List<Map<String, dynamic>>.from(pendingPlainSends);
    pendingPlainSends.clear();
    for (final item in queued) {
      final payload = InnerPayload.fromJson(Map<String, dynamic>.from(item['payload'] as Map));
      final ok = await _sendPayload(
        item['toPin'] as String,
        payload,
        preview: item['preview'] as String? ?? '',
        kind: item['kind'] as String? ?? 'text',
        messageBody: item['messageBody'] as String?,
        mediaB64: item['mediaB64'] as String?,
        mediaMime: item['mediaMime'] as String?,
        characterId: item['characterId'] as String?,
        durationMs: item['durationMs'] as int?,
        fromQueue: true,
      );
      if (!ok) {
        pendingPlainSends.add(item);
      }
    }
  }

  final Map<String, X3dhHeader> _pendingX3dh = {};

  void setCallMinimized(bool value) {
    callMinimized = value;
    notifyListeners();
  }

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
    try {
      if (await Vibration.hasVibrator()) {
        Vibration.vibrate(duration: 80);
      }
    } catch (_) {}
  }

  Future<bool> sendNudge(String peerPin) async {
    vault.purge();
    if (!vault.nudges.trySend(peerPin)) {
      error = l10n.fill('nudgeLimit', {'quota': vault.nudges.label(peerPin)});
      notifyListeners();
      return false;
    }
    error = null;
    final sent = await _sendPayload(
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
    if (!sent) {
      error ??= l10n.t('sendFailed');
      notifyListeners();
      return false;
    }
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
    final sent = await _sendPayload(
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
    if (!sent) {
      error ??= l10n.t('sendFailed');
      notifyListeners();
      return;
    }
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
        durationMs: durationMs,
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

  Future<bool> _sendPayload(
    String peerPin,
    InnerPayload payload, {
    required String preview,
    String kind = 'text',
    String? messageBody,
    String? mediaB64,
    String? mediaMime,
    String? characterId,
    int? durationMs,
    bool fromQueue = false,
  }) async {
    vault.purge();
    outbox.purgeExpired();
    final handshake = payload.type == 'contact_request' ||
        payload.type == 'contact_accept' ||
        payload.type == 'contact_decline';
    if (!handshake && payload.type != 'receipt' && !isAcceptedContact(peerPin) && vault.contacts[peerPin] != null) {
      return false;
    }
    final silent = payload.type == 'receipt' ||
        payload.type == 'call_signal' ||
        payload.type == 'chat_delete_request' ||
        payload.type == 'profile' ||
        payload.type == 'typing' ||
        handshake;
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
    if (!fromQueue && !silent && preview.isNotEmpty) {
      chat.messages.add(msg);
      notifyListeners();
    }

    try {
      final blob = await _serializeCrypto(() async {
        final session = await _ensureSession(peerPin);
        final x3dh = _pendingX3dh.remove(peerPin);
        final envelope = await encryptPayload(identity!, peerPin, session, payload, x3dh: x3dh);
        return envelope.encodeBlob();
      });
      final envId = payload.id;
      if (relay?.connected == true) {
        if (!silent) {
          if (fromQueue) {
            _markStatus(payload.id, 'sent');
          } else {
            _advanceOutgoing(msg, 'sent');
          }
        }
        relay!.sendEnvelope(id: envId, to: peerPin, blob: blob);
      } else {
        outbox.enqueue(OutboxItem(id: envId, toPin: peerPin, blob: blob, createdAt: payload.sentAt));
        await _sendNearby(peerPin, blob);
      }
      await _persist();
      notifyListeners();
      return true;
    } catch (e) {
      if (!silent && preview.isNotEmpty) {
        if (fromQueue) {
          _markStatus(payload.id, 'failed');
        } else {
          _advanceOutgoing(msg, 'failed');
        }
      }
      if (shouldQueueUntilPeerReturns(e)) {
        pendingPlainSends.removeWhere((item) => item['id'] == payload.id);
        pendingPlainSends.add({
          'id': payload.id,
          'toPin': peerPin,
          'payload': payload.toJson(),
          'preview': preview,
          'kind': kind,
          'messageBody': messageBody,
          'mediaB64': mediaB64,
          'mediaMime': mediaMime,
          'characterId': characterId,
          'durationMs': durationMs,
        });
      } else {
        error = e.toString();
      }
      await _persist();
      notifyListeners();
      return false;
    }
  }

  Future<T> _serializeCrypto<T>(Future<T> Function() action) {
    final result = _cryptoChain.then((_) => action());
    _cryptoChain = result.then((_) {}, onError: (_) {});
    return result;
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

  Future<void> _onRelay(Map<String, dynamic> msg) {
    relay?.forgetInbox(msg);
    final previous = _relayChain;
    final gate = Completer<void>();
    _relayChain = gate.future;
    return previous.then((_) => _handleRelay(msg)).whenComplete(gate.complete);
  }

  Future<void> _handleRelay(Map<String, dynamic> msg) async {
    try {
      final type = msg['type'];
      if (type == 'envelope' || type == 'delivered') {
        final id = msg['id'] as String? ?? '';
        if (id.isNotEmpty && !_handledRelay.add('$type:$id')) return;
      }
      if (type == 'envelope') {
        await _onEnvelope(msg['id'] as String, msg['from'] as String, msg['blob'] as String);
      } else if (type == 'delivered') {
        _markStatus(msg['id'] as String, 'delivered');
        await _persist();
      } else if (type == 'sent') {
        _markStatus(msg['id'] as String, 'sent');
      } else if (type == 'chat_delete') {
        await _onRemoteDelete(msg['from'] as String, mutual: msg['mutual'] == true);
      } else if (type == 'pair_wiped') {
        vault.fullWipe(msg['peer'] as String);
        await _persist();
      }
    } catch (e) {
      error = e.toString();
    } finally {
      notifyListeners();
    }
  }

  Future<void> _onEnvelope(String id, String from, String blob) async {
    vault.purge();
    final envelope = SessionEnvelope.decodeBlob(blob);
    await _ensurePreKeys();
    InnerPayload payload;
    try {
      payload = await _serializeCrypto(() async {
        SessionState session;
        if (envelope.kind == 'prekey' || vault.sessions[from] == null) {
          session = await startSessionBob(identity!, preKeys!, envelope);
          vault.sessions[from] = session;
          vault.sessionCreatedAt[from] = DateTime.now().millisecondsSinceEpoch;
        } else {
          session = vault.sessions[from]!;
        }
        return decryptPayload(session, envelope);
      });
    } catch (_) {
      vault.sessions.remove(from);
      vault.sessionCreatedAt.remove(from);
      payload = await _serializeCrypto(() async {
        final session = await startSessionBob(identity!, preKeys!, envelope);
        vault.sessions[from] = session;
        vault.sessionCreatedAt[from] = DateTime.now().millisecondsSinceEpoch;
        return decryptPayload(session, envelope);
      });
    }
    relay?.ack(id);
    await _ensureIncomingContact(from, envelope);
    await _applyPayload(from, payload);
    await _persist();
    unawaited(flushOutbox());
  }

  Future<void> _ensureIncomingContact(String from, SessionEnvelope envelope) async {
    final existing = vault.contacts[from];
    if (existing != null && existing.signPub.isNotEmpty && existing.dhPub.isNotEmpty) {
      vault.chats.putIfAbsent(from, () => ChatThread(pin: from));
      return;
    }
    String? signPub = envelope.x3dh?.identitySignPub;
    String? dhPub = envelope.x3dh?.identityDhPub;
    if (signPub == null || dhPub == null || signPub.isEmpty || dhPub.isEmpty) {
      try {
        final bundle = await relay!.fetchBundle(from);
        signPub = bundle.identitySignPub;
        dhPub = bundle.identityDhPub;
      } catch (_) {}
    }
    vault.contacts[from] = mergeContact(
      existing: existing,
      pin: from,
      signPub: signPub ?? existing?.signPub,
      dhPub: dhPub ?? existing?.dhPub,
      characterId: pendingCharacters.remove(from) ?? existing?.characterId,
      photoB64: pendingPhotos.remove(from) ?? existing?.photoB64,
      linkStatus: existing?.linkStatus ?? 'pending_incoming',
    );
    vault.chats.putIfAbsent(from, () => ChatThread(pin: from));
  }

  Future<void> _applyPayload(String from, InnerPayload payload) async {
    vault.contacts.putIfAbsent(
      from,
      () => Contact(pin: from, signPub: '', dhPub: '', linkStatus: 'pending_incoming'),
    );
    if (payload.type == 'contact_request') {
      final handshake = onIncomingContactRequest(vault.contacts[from]?.linkStatus);
      vault.contacts[from] = mergeContact(
        existing: vault.contacts[from],
        pin: from,
        displayName: payload.body,
        characterId: payload.characterId,
        photoB64: payload.mediaB64,
        signPub: payload.identitySignPub,
        dhPub: payload.identityDhPub,
        linkStatus: handshake == ContactHandshake.accept || handshake == ContactHandshake.keep
            ? 'accepted'
            : 'pending_incoming',
      );
      final contact = vault.contacts[from]!;
      _applyPeerProfile(contact, payload, allowRename: true);
      vault.chats.putIfAbsent(from, () => ChatThread(pin: from));
      await _persist();
      notifyListeners();
      if (handshake == ContactHandshake.accept) {
        unawaited(_sendContactSignal(from, 'contact_accept'));
      } else if (handshake != ContactHandshake.keep) {
        await _notifyIncoming(from, 'contact_request', payload.body ?? '');
      }
      return;
    }
    if (payload.type == 'contact_accept') {
      vault.contacts[from] = mergeContact(
        existing: vault.contacts[from],
        pin: from,
        displayName: payload.body,
        characterId: payload.characterId,
        photoB64: payload.mediaB64,
        linkStatus: 'accepted',
      );
      final contact = vault.contacts[from]!;
      _applyPeerProfile(contact, payload, allowRename: true);
      vault.chats.putIfAbsent(from, () => ChatThread(pin: from));
      await _persist();
      notifyListeners();
      return;
    }
    if (payload.type == 'contact_decline') {
      vault.contacts.remove(from);
      vault.chats.remove(from);
      vault.sessions.remove(from);
      await _persist();
      notifyListeners();
      return;
    }
    if (!isAcceptedContact(from) &&
        payload.type != 'profile' &&
        payload.type != 'receipt' &&
        payload.type != 'typing') {
      return;
    }
    if (payload.type == 'chat_delete_request') {
      await _onRemoteDelete(from, mutual: false);
      return;
    }
    if (payload.type == 'receipt') {
      _markStatus(payload.targetId ?? '', payload.receipt == 'read' ? 'read' : 'delivered');
      await _persist();
      notifyListeners();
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
      await _notifyIncoming(from, 'nudge', l10n.t('nudgeEffect'));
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
      await _notifyIncoming(from, 'wink', l10n.winkName(payload.body ?? 'wink'));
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
      await _notifyIncoming(from, 'sticker', l10n.t('sticker'));
      return;
    }
    if (payload.type == 'typing') {
      if (!typingIndicator) return;
      if (payload.body == 'stop') {
        typingUntil.remove(from);
      } else {
        typingUntil[from] = DateTime.now().millisecondsSinceEpoch + 4000;
      }
      notifyListeners();
      return;
    }
    if (payload.type == 'profile') {
      final contact = vault.contacts[from];
      if (contact != null) {
        _applyPeerProfile(contact, payload, allowRename: contact.accepted || contact.pendingIncoming);
      } else {
        pendingCharacters[from] = resolveCharacterId(payload.characterId, from);
        if (payload.mediaMime == 'image/jpeg' && payload.mediaB64 != null && payload.mediaB64!.isNotEmpty) {
          pendingPhotos[from] = payload.mediaB64!;
        }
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
        await _storeMediaNotice(from, payload, l10n.t('mediaReceiveFailed'));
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
    await _notifyIncoming(from, payload.type == 'ping' ? 'message' : 'message', body);
    try {
      if (payload.type == 'ping' && await Vibration.hasVibrator()) {
        Vibration.vibrate(duration: 120);
      }
    } catch (_) {}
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
      durationMs: kind == 'voice_note' ? (payload.durationMs ?? 1000) : null,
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
    await _notifyIncoming(from, kind, preview);
    await _persist();
    notifyListeners();
  }

  void _advanceOutgoing(ChatMessage message, String status) {
    advanceOutgoingStatus(message.status, status, (next) => message.status = next);
  }

  void _markStatus(String id, String status) {
    if (id.isEmpty) return;
    for (final chat in vault.chats.values) {
      for (final m in chat.messages) {
        if (m.id == id && m.outgoing) _advanceOutgoing(m, status);
      }
    }
  }

  /// Test-only status injection for consecutive outgoing receipts.
  void applyOutgoingStatus(String id, String status) {
    _markStatus(id, status);
    notifyListeners();
  }

  Future<void> markChatRead(String pin) async {
    final chat = vault.chats[pin];
    if (chat == null) return;
    final unreadIds = chat.messages.where((m) => m.unread).map((m) => m.id).toList();
    vault.markChatRead(pin);
    if (readReceipts) {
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

  String contactLabel(String pin) {
    final contact = vault.contacts[pin];
    if (contact != null && contact.displayName != null && contact.displayName!.trim().isNotEmpty) {
      return contact.displayName!.trim();
    }
    return pin;
  }

  Future<bool> _sendCallSignal(String peerPin, Map<String, dynamic> signal) {
    return _sendPayload(
      peerPin,
      InnerPayload(
        type: 'call_signal',
        id: _uuid.v4(),
        sentAt: DateTime.now().millisecondsSinceEpoch,
        call: signal,
      ),
      preview: '',
      kind: 'system',
    );
  }

  Future<void> startCall(String peerPin, {required bool video}) async {
    if (!isAcceptedContact(peerPin)) return;
    vault.callLogs.add(CallLog(
      id: _uuid.v4(),
      chatPin: peerPin,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      video: video,
      outgoing: true,
    ));
    try {
      await calls.start(
        video: video,
        turn: relay?.turn,
        iceTransportPolicy: relay?.iceTransportPolicy ?? 'all',
        sendSignal: (signal) => _sendCallSignal(peerPin, signal),
      );
    } catch (e) {
      error = video ? l10n.t('cameraMicFailed') : l10n.t('micFailed');
      notifyListeners();
      rethrow;
    }
    activeCallPin = peerPin;
    activeCallVideo = video;
    callMinimized = false;
    callStartedAt = DateTime.now().millisecondsSinceEpoch;
    final offer = await calls.createOffer();
    await _sendCallSignal(peerPin, {...offer, 'video': video});
    notifyListeners();
  }

  Future<void> acceptCall() async {
    final from = incomingCallFrom;
    final offer = incomingOffer;
    final video = incomingVideo;
    if (from == null || offer == null) return;
    _incomingCallTimer?.cancel();
    try {
      await calls.start(
        video: video,
        turn: relay?.turn,
        iceTransportPolicy: relay?.iceTransportPolicy ?? 'all',
        sendSignal: (signal) => _sendCallSignal(from, signal),
      );
    } catch (e) {
      error = video ? l10n.t('cameraMicFailed') : l10n.t('micFailed');
      incomingCallFrom = null;
      incomingOffer = null;
      notifyListeners();
      rethrow;
    }
    final answer = await calls.acceptOffer(offer);
    await _sendCallSignal(from, answer);
    activeCallPin = from;
    activeCallVideo = video;
    callMinimized = false;
    callStartedAt = DateTime.now().millisecondsSinceEpoch;
    incomingCallFrom = null;
    incomingOffer = null;
    notifyListeners();
  }

  Future<void> rejectCall() async {
    final from = incomingCallFrom;
    _incomingCallTimer?.cancel();
    incomingCallFrom = null;
    incomingOffer = null;
    notifyListeners();
    if (from != null) await _sendCallSignal(from, {'kind': 'call_reject'});
  }

  Future<void> cancelCall() async {
    final pin = activeCallPin;
    await calls.hangup();
    activeCallPin = null;
    callMinimized = false;
    callStartedAt = null;
    notifyListeners();
    if (pin != null) await _sendCallSignal(pin, {'kind': 'call_cancel'});
  }

  Future<void> _onCallSignal(String from, Map<String, dynamic> signal) async {
    final kind = signal['kind'];
    if (kind == 'offer') {
      if (callsFromContactsOnly && !vault.contacts.containsKey(from)) {
        return;
      }
      incomingCallFrom = from;
      incomingOffer = signal;
      incomingVideo = signal['video'] == true;
      unawaited(_notifyIncoming(from, 'call', ''));
      _incomingCallTimer?.cancel();
      _incomingCallTimer = Timer(const Duration(seconds: 45), () {
        if (incomingCallFrom == from) unawaited(rejectCall());
      });
    } else if (kind == 'answer') {
      await calls.acceptAnswer(signal);
      callStartedAt ??= DateTime.now().millisecondsSinceEpoch;
    } else if (kind == 'ice') {
      await calls.addIce(signal);
    } else if (kind == 'hangup' || kind == 'call_end' || kind == 'call_reject' || kind == 'call_cancel') {
      _incomingCallTimer?.cancel();
      await calls.hangup();
      incomingCallFrom = null;
      incomingOffer = null;
      activeCallPin = null;
      callMinimized = false;
      callStartedAt = null;
    }
  }

  Future<void> hangup(String peerPin) async {
    await calls.hangup();
    activeCallPin = null;
    callMinimized = false;
    callStartedAt = null;
    notifyListeners();
    if (peerPin.isEmpty) return;
    await _sendCallSignal(peerPin, {'kind': 'call_end'});
  }

  Future<void> _storeMediaNotice(String from, InnerPayload payload, String body) async {
    final chat = vault.chats.putIfAbsent(from, () => ChatThread(pin: from));
    chat.messages.add(ChatMessage(
      id: payload.id,
      chatPin: from,
      outgoing: false,
      body: body,
      sentAt: payload.sentAt,
      kind: 'system',
      status: 'delivered',
    ));
    await _persist();
  }

  Future<void> _onPrivacyEvent(String event) async {
    if ((event == 'screenshot' || event == 'recording') && activeChatPin != null) {
      final pin = activeChatPin!;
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
    if (event == 'background') {
      await privacy.setBlurShield(true);
      _backgroundedAt = DateTime.now().millisecondsSinceEpoch;
      if ((lockPin != null || biometricEnabled) && autoLockSeconds <= 0) locked = true;
    }
    if (event == 'foreground') {
      await privacy.setBlurShield(false);
      final started = _backgroundedAt;
      if ((lockPin != null || biometricEnabled) && started != null) {
        final away = DateTime.now().millisecondsSinceEpoch - started;
        if (away >= autoLockSeconds * 1000) locked = true;
      }
    }
    notifyListeners();
  }

  Future<bool> unlock({String? pin}) async {
    lockError = null;
    if (pin != null && pin == lockPin) {
      locked = false;
      notifyListeners();
      return true;
    }
    if (biometricEnabled) {
      try {
        final auth = LocalAuthentication();
        final supported = await auth.isDeviceSupported();
        final canCheck = await auth.canCheckBiometrics;
        if (!supported && !canCheck) {
          lockError = l10n.t('biometricUnavailable');
          notifyListeners();
          return false;
        }
        final ok = await auth.authenticate(
          localizedReason: l10n.t('unlockReason'),
          options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
        );
        if (ok) {
          locked = false;
          notifyListeners();
        } else {
          lockError = l10n.t('biometricFailed');
          notifyListeners();
        }
        return ok;
      } catch (e) {
        lockError = l10n.t('biometricUnavailable');
        notifyListeners();
        return false;
      }
    }
    lockError = l10n.t('biometricFailed');
    notifyListeners();
    return false;
  }

  Future<void> setLockPin(String pin) async {
    lockPin = pin;
    await store.writeLockPin(pin);
    notifyListeners();
  }

  Future<void> setBiometric(bool enabled) async {
    lockError = null;
    if (enabled) {
      try {
        final auth = LocalAuthentication();
        final supported = await auth.isDeviceSupported();
        final canCheck = await auth.canCheckBiometrics;
        if (!supported && !canCheck) {
          lockError = l10n.t('biometricUnavailable');
          error = lockError;
          notifyListeners();
          return;
        }
        final ok = await auth.authenticate(
          localizedReason: l10n.t('unlockReason'),
          options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
        );
        if (!ok) {
          lockError = l10n.t('biometricFailed');
          error = lockError;
          notifyListeners();
          return;
        }
      } catch (_) {
        lockError = l10n.t('biometricUnavailable');
        error = lockError;
        notifyListeners();
        return;
      }
    }
    biometricEnabled = enabled;
    await _writeSettings();
    notifyListeners();
  }

  Future<void> setAutoLockSeconds(int seconds) async {
    autoLockSeconds = seconds < 0 ? 0 : seconds;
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
    avatarMode = 'robot';
    await _writeSettings();
    notifyListeners();
    if (identity == null) return;
    for (final pin in vault.contacts.keys.toList()) {
      if (isAcceptedContact(pin)) await _sendProfile(pin);
    }
  }

  Future<void> setProfilePhoto(String? photoB64) async {
    if (photoB64 == null || photoB64.isEmpty) {
      avatarMode = 'robot';
      profilePhotoB64 = null;
    } else {
      avatarMode = 'photo';
      profilePhotoB64 = photoB64;
    }
    await _writeSettings();
    notifyListeners();
    if (identity == null) return;
    for (final pin in vault.contacts.keys.toList()) {
      if (isAcceptedContact(pin)) await _sendProfile(pin);
    }
  }

  Future<void> setAvatarMode(String mode) async {
    avatarMode = mode == 'photo' && profilePhotoB64 != null && profilePhotoB64!.isNotEmpty ? 'photo' : 'robot';
    await _writeSettings();
    notifyListeners();
    if (identity == null) return;
    for (final pin in vault.contacts.keys.toList()) {
      if (isAcceptedContact(pin)) await _sendProfile(pin);
    }
  }

  String characterFor(String pin) {
    if (identity?.pin == pin) return characterId;
    final stored = vault.contacts[pin]?.characterId ?? pendingCharacters[pin];
    return resolveCharacterId(stored, pin);
  }

  String? photoFor(String pin) {
    if (identity?.pin == pin) return avatarMode == 'photo' ? profilePhotoB64 : null;
    return vault.contacts[pin]?.photoB64 ?? pendingPhotos[pin];
  }

  void _loadAvatar(Map<String, dynamic> settings) {
    characterId = resolveCharacterId(settings['characterId'] as String?, identity?.pin ?? 'ARK8');
    pendingCharacterId = characterId;
    profilePhotoB64 = settings['profilePhotoB64'] as String?;
    avatarMode = settings['avatarMode'] as String? ?? (profilePhotoB64 == null ? 'robot' : 'photo');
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
        body: nickname.isEmpty ? null : nickname,
        status: shareOnlineStatus ? statusPreset : 'invisible',
        statusText: shareOnlineStatus && customStatus.trim().isNotEmpty ? customStatus.trim() : null,
        mediaMime: 'image/jpeg',
        mediaB64: avatarMode == 'photo' ? profilePhotoB64 : '',
      ),
      preview: '',
      kind: 'system',
    );
  }

  Future<void> _writeSettings() async {
    final settings = await store.readSettings();
    settings['relayUrl'] = relayUrl;
    settings['inviteCode'] = inviteCode;
    settings['nickname'] = nickname;
    settings['cosmeticHandle'] = cosmeticHandle;
    settings['cosmeticHandleAt'] = cosmeticHandleAt;
    settings['statusPreset'] = statusPreset;
    settings['customStatus'] = customStatus;
    settings['appThemeId'] = appThemeId;
    settings['globalChatThemeId'] = globalChatThemeId;
    settings['readReceipts'] = readReceipts;
    settings['typingIndicator'] = typingIndicator;
    settings['notificationsEnabled'] = notificationsEnabled;
    settings['hideNotificationPreview'] = hideNotificationPreview;
    settings['callsFromContactsOnly'] = callsFromContactsOnly;
    settings['chatScreenshotProtection'] = chatScreenshotProtection;
    settings['biometric'] = biometricEnabled;
    settings['autoLockSeconds'] = autoLockSeconds;
    settings['shareOnlineStatus'] = shareOnlineStatus;
    settings['shareLastSeen'] = shareLastSeen;
    settings['language'] = languageOverride;
    settings['characterId'] = characterId;
    settings['avatarMode'] = avatarMode;
    settings['profilePhotoB64'] = profilePhotoB64;
    await store.writeSettings(settings);
  }

  void _zeroIdentity() {
    final id = identity;
    if (id != null) {
      zeroBytes(id.sign.secretKey);
      zeroBytes(id.dh.secretKey);
    }
    final keys = preKeys;
    if (keys != null) {
      zeroBytes(keys.signed.secretKey);
      for (final k in keys.oneTime) {
        zeroBytes(k.secretKey);
      }
    }
  }

  Future<void> panicWipe() async {
    await calls.hangup();
    await relay?.disconnect();
    _zeroIdentity();
    await store.panicWipe();
    identity = null;
    preKeys = null;
    languageOverride = 'system';
    characterId = 'ark8_char_1';
    pendingCharacterId = 'ark8_char_1';
    avatarMode = 'robot';
    profilePhotoB64 = null;
    pendingPhotos.clear();
    nickname = '';
    cosmeticHandle = '';
    cosmeticHandleAt = 0;
    statusPreset = 'available';
    customStatus = '';
    readReceipts = true;
    typingIndicator = true;
    callsFromContactsOnly = false;
    chatScreenshotProtection = true;
    rotatingPin = null;
    rotatingPinExpiresAt = 0;
    typingUntil.clear();
    relayUrl = kDefaultRelayUrl;
    inviteCode = null;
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
    _relayClosing = true;
    _purgeTimer?.cancel();
    _incomingCallTimer?.cancel();
    _aliasTimer?.cancel();
    _reconnectTimer?.cancel();
    _relaySub?.cancel();
    _privacySub?.cancel();
    _backgroundSub?.cancel();
    super.dispose();
  }
}
