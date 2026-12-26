import 'dart:io';
import 'dart:ui' as ui;

import 'package:ark8/app_state.dart';
import 'package:ark8/avatar_view.dart';
import 'package:ark8/crypto/crypto.dart';
import 'package:ark8/l10n/ark8_l10n.dart';
import 'package:ark8/media_view.dart';
import 'package:ark8/models.dart';
import 'package:ark8/screens.dart';
import 'package:ark8/services/secure_store.dart';
import 'package:ark8/theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _artifactDir = '/opt/cursor/artifacts';
const _logicalSize = Size(390, 844);
const _pixelRatio = 2.0;

class MemorySecureStore extends SecureStore {
  Map<String, dynamic> vault = {};

  @override
  Future<void> writeIdentity(Identity identity) async {}

  @override
  Future<Identity?> readIdentity() async => null;

  @override
  Future<void> writePreKeys(LocalPreKeys keys) async {}

  @override
  Future<LocalPreKeys?> readPreKeys() async => null;

  @override
  Future<Uint8List> dbKey() async => Uint8List(32);

  @override
  Future<void> writeLockPin(String pin) async {}

  @override
  Future<String?> readLockPin() async => null;

  @override
  Future<void> writeSettings(Map<String, dynamic> settings) async {}

  @override
  Future<Map<String, dynamic>> readSettings() async => {};

  @override
  Future<void> writeVault(Map<String, dynamic> vault) async {
    this.vault = Map<String, dynamic>.from(vault);
  }

  @override
  Future<Map<String, dynamic>> readVault() async => vault;

  @override
  Future<void> panicWipe() async {
    vault = {};
  }
}

Future<void> _loadFont(String family, String path) async {
  final bytes = await File(path).readAsBytes();
  final loader = FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

String _materialFontsDir() {
  final roots = <String>[
    if (Platform.environment['FLUTTER_ROOT'] != null) Platform.environment['FLUTTER_ROOT']!,
    '/tmp/flutter-sdk/flutter',
    '/home/ubuntu/develop/flutter',
  ];
  for (final root in roots) {
    final dir = Directory('$root/bin/cache/artifacts/material_fonts');
    if (dir.existsSync()) return dir.path;
  }
  return '${roots.first}/bin/cache/artifacts/material_fonts';
}

Future<void> _loadScreenshotFonts() async {
  final material = _materialFontsDir();
  await _loadFont('Roboto', '$material/Roboto-Regular.ttf');
  await _loadFont('Roboto', '$material/Roboto-Medium.ttf');
  await _loadFont('Roboto', '$material/Roboto-Bold.ttf');
  await _loadFont('Noto Sans', '/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf');
  await _loadFont('Noto Color Emoji', '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf');
  await _loadFont('monospace', '/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf');
  await _loadFont('MaterialIcons', '$material/MaterialIcons-Regular.otf');
}

ThemeData _screenshotTheme() {
  final base = Ark8Theme.dark();
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'Roboto'),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Roboto'),
  );
}

Widget _app(Widget home, {String language = 'en'}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: _screenshotTheme(),
    home: Directionality(
      textDirection: TextDirection.ltr,
      child: Ark8L10nScope(
        l10n: Ark8L10n(language),
        child: RepaintBoundary(
          key: const ValueKey('ark8-shot'),
          child: home,
        ),
      ),
    ),
  );
}

Future<void> _pumpPhone(WidgetTester tester, Widget home, {String language = 'en'}) async {
  tester.view.physicalSize = Size(_logicalSize.width * _pixelRatio, _logicalSize.height * _pixelRatio);
  tester.view.devicePixelRatio = _pixelRatio;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_app(home, language: language));
  await tester.pump();
}

Future<void> _writeShot(WidgetTester tester, String filename) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('ark8-shot')));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: _pixelRatio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    expect(bytes, isNotNull);
    final file = File('$_artifactDir/$filename');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
    expect(file.existsSync(), isTrue);
    expect(file.lengthSync(), greaterThan(8 * 1024));
  });
}

Future<AppState> _seededState({String language = 'en'}) async {
  final state = AppState(store: MemorySecureStore());
  final identity = await generateIdentity();
  final peer = await generateIdentity();
  state.identity = identity;
  state.characterId = 'ark8_char_1';
  state.ready = true;
  state.locked = false;
  state.languageOverride = language;
  state.resolvedLanguage = language;
  final now = DateTime.now().millisecondsSinceEpoch;
  state.vault.contacts[peer.pin] = Contact(
    pin: peer.pin,
    signPub: bytesToB64(peer.sign.publicKey),
    dhPub: bytesToB64(peer.dh.publicKey),
    displayName: 'NOVA',
    characterId: 'ark8_char_5',
  );
  final photoWipeAt = now + 7 * 60 * 1000 + 52 * 1000;
  final voiceWipeAt = now + 7 * 60 * 1000 + 38 * 1000;
  state.vault.chats[peer.pin] = ChatThread(
    pin: peer.pin,
    createdAt: now - 60 * 1000,
    messages: [
      ChatMessage(
        id: 'voice-heard',
        chatPin: peer.pin,
        outgoing: false,
        body: 'VOICE',
        sentAt: now - 50 * 1000,
        kind: 'voice_note',
        mediaB64: bytesToB64(Uint8List.fromList(List<int>.filled(16, 7))),
        mediaMime: voiceMime,
        status: 'read',
        readAt: now - 40 * 1000,
        consumedAt: now - 5 * 1000,
        durationMs: 14000,
        expiresAt: voiceWipeAt,
      ),
      ChatMessage(
        id: 'photo-once',
        chatPin: peer.pin,
        outgoing: false,
        body: 'PHOTO',
        sentAt: now - 45 * 1000,
        kind: 'photo',
        mediaB64: bytesToB64(Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9, 0, 1, 2, 3])),
        mediaMime: photoMime,
        viewOnce: true,
        status: 'read',
        readAt: now - 40 * 1000,
        expiresAt: now + maxRetentionMs,
      ),
      ChatMessage(
        id: 'video-once',
        chatPin: peer.pin,
        outgoing: false,
        body: 'VIDEO',
        sentAt: now - 42 * 1000,
        kind: 'video',
        mediaB64: bytesToB64(Uint8List.fromList([0, 0, 0, 0, 0x66, 0x74, 0x79, 0x70, 0, 0, 0, 0])),
        mediaMime: videoMime,
        viewOnce: true,
        status: 'read',
        readAt: now - 40 * 1000,
        expiresAt: now + maxRetentionMs,
      ),
      ChatMessage(
        id: 'photo-opened',
        chatPin: peer.pin,
        outgoing: false,
        body: 'PHOTO',
        sentAt: now - 38 * 1000,
        kind: 'photo',
        viewOnce: true,
        status: 'read',
        readAt: now - 30 * 1000,
        consumedAt: now - 4 * 1000,
        expiresAt: photoWipeAt,
      ),
      ChatMessage(
        id: 'out-d',
        chatPin: peer.pin,
        outgoing: true,
        body: 'Relay ACK received.',
        sentAt: now - 20 * 1000,
        status: 'delivered',
        expiresAt: now + maxRetentionMs,
      ),
      ChatMessage(
        id: 'out-r',
        chatPin: peer.pin,
        outgoing: true,
        body: 'PING!',
        sentAt: now - 10 * 1000,
        status: 'read',
        kind: 'ping',
        expiresAt: now + maxRetentionMs,
      ),
    ],
  );
  return state;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await _loadScreenshotFonts();
    await Directory(_artifactDir).create(recursive: true);
  });

  testWidgets('capture home PIN and QR identity screen', (tester) async {
    final state = await _seededState();
    await _pumpPhone(tester, HomeScreen(state: state));
    expect(find.text('YOUR ARK8 PIN'), findsNothing);
    await _writeShot(tester, 'ark8-home-pin.png');
    await _pumpPhone(tester, QrHubScreen(state: state));
    expect(find.text('My Code'), findsOneWidget);
    expect(find.text(state.identity!.pin), findsOneWidget);
    await _writeShot(tester, 'ark8-qr-hub.png');
  });

  testWidgets('capture chat screen with compact view-once pills and voice countdown', (tester) async {
    final state = await _seededState(language: 'tr');
    final pin = state.vault.contacts.keys.single;
    await _pumpPhone(tester, ChatScreen(state: state, pin: pin), language: 'tr');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('NOVA'), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-header-voice')), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-header-video')), findsOneWidget);
    expect(find.text('İletildi'), findsWidgets);
    expect(find.text('Okundu'), findsWidgets);
    expect(find.text('Fotoğraf'), findsWidgets);
    expect(find.text('Video'), findsWidgets);
    expect(find.text('Açıldı'), findsOneWidget);
    expect(find.text('0:14'), findsOneWidget);
    expect(find.text('ARK8'), findsWidgets);
    expect(find.byKey(const ValueKey('composer-attach')), findsOneWidget);
    expect(find.byKey(const ValueKey('composer-emoji')), findsOneWidget);
    expect(find.byType(ViewOncePill), findsNWidgets(3));
    expect(find.byType(VoiceNoteBubble), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    expect(find.textContaining('last seen'), findsNothing);
    expect(find.textContaining('Son görülme'), findsNothing);
    expect(find.textContaining('SİLİNME'), findsNothing);
    expect(find.text('07:52'), findsOneWidget);
    expect(find.text('07:38'), findsOneWidget);
    await _writeShot(tester, 'ark8-chat-screen.png');
  });

  testWidgets('capture chat screen with Efekt media drawer open', (tester) async {
    final state = await _seededState(language: 'tr');
    final pin = state.vault.contacts.keys.single;
    await _pumpPhone(tester, ChatScreen(state: state, pin: pin), language: 'tr');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('composer-emoji')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('media-tab-efekt')));
    await tester.pump();
    expect(find.byKey(const ValueKey('media-drawer')), findsOneWidget);
    expect(find.text('Efekt'), findsOneWidget);
    expect(find.text('Öpücük'), findsOneWidget);
    expect(find.textContaining('Titreşim'), findsOneWidget);
    expect(find.text('Şşş'), findsOneWidget);
    expect(find.text('Göz Kırpma'), findsOneWidget);
    await _writeShot(tester, 'ark8-efekt-drawer.png');
  });

  testWidgets('capture all eight robotic-human ARK8 characters', (tester) async {
    await _pumpPhone(
      tester,
      Scaffold(
        appBar: AppBar(title: const Ark8Wordmark()),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '8 CYBER-HUMANOIDS  ·  4 MALE  ·  4 FEMALE',
                style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontSize: 12),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 16,
                children: [
                  for (final character in ark8Characters)
                    SizedBox(
                      width: 80,
                      child: Column(
                        children: [
                          Ark8Avatar(
                            characterId: character.id,
                            size: 78,
                            glow: true,
                            circular: false,
                            fullBody: true,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${character.codename}  ${character.presentation.toUpperCase()}',
                            textAlign: TextAlign.center,
                            style: Ark8Theme.mono.copyWith(fontSize: 10, color: Ark8Theme.muted),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(Ark8Avatar), findsNWidgets(8));
    for (final character in ark8Characters) {
      expect(find.textContaining(character.codename), findsWidgets);
    }
    await _writeShot(tester, 'ark8-characters.png');
  });

  testWidgets('capture Knock cracked-glass overlay', (tester) async {
    final state = await _seededState(language: 'tr');
    final pin = state.vault.contacts.keys.single;
    await _pumpPhone(tester, ChatScreen(state: state, pin: pin), language: 'tr');
    await tester.pump();
    state.lastWinkChat = pin;
    state.lastWinkId = 'knock';
    state.lastWinkCharacter = 'ark8_char_2';
    state.winkNonce++;
    state.notifyListeners();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1080));
    expect(find.byKey(const ValueKey('knock-fracture')), findsOneWidget);
    expect(find.byType(Ark8Avatar), findsWidgets);
    expect(find.text('NOVA'), findsOneWidget);
    await _writeShot(tester, 'ark8-knock-peak.png');
    await tester.pump(const Duration(milliseconds: 240));
    await _writeShot(tester, 'ark8-knock-crack.png');
  });

  testWidgets('capture Kiss POV overlay with robotic-human character', (tester) async {
    final state = await _seededState(language: 'tr');
    final pin = state.vault.contacts.keys.single;
    await _pumpPhone(tester, ChatScreen(state: state, pin: pin), language: 'tr');
    await tester.pump();
    state.lastWinkChat = pin;
    state.lastWinkId = 'kiss';
    state.lastWinkCharacter = 'ark8_char_6';
    state.winkNonce++;
    state.notifyListeners();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1920));
    expect(find.byType(Ark8Avatar), findsWidgets);
    expect(find.text('NOVA'), findsOneWidget);
    await _writeShot(tester, 'ark8-pov-kiss.png');
    await _writeShot(tester, 'ark8-kiss-peak.png');
  });

  testWidgets('capture Water Balloon peak over live chat', (tester) async {
    final state = await _seededState(language: 'tr');
    final pin = state.vault.contacts.keys.single;
    await _pumpPhone(tester, ChatScreen(state: state, pin: pin), language: 'tr');
    await tester.pump();
    state.lastWinkChat = pin;
    state.lastWinkId = 'water_balloon';
    state.lastWinkCharacter = 'ark8_char_3';
    state.winkNonce++;
    state.notifyListeners();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1340));
    expect(find.byType(Ark8Avatar), findsWidgets);
    expect(find.text('NOVA'), findsOneWidget);
    await _writeShot(tester, 'ark8-balloon-peak.png');
  });

  testWidgets('capture Nudge grab-and-shake overlay', (tester) async {
    final state = await _seededState(language: 'tr');
    final pin = state.vault.contacts.keys.single;
    await _pumpPhone(tester, ChatScreen(state: state, pin: pin), language: 'tr');
    await tester.pump();
    state.lastNudgePin = pin;
    state.lastNudgeCharacter = 'ark8_char_5';
    state.nudgeNonce++;
    state.notifyListeners();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 640));
    expect(find.byKey(const ValueKey('nudge-grip')), findsOneWidget);
    expect(find.byType(Ark8Avatar), findsWidgets);
    expect(find.text('NOVA'), findsOneWidget);
    await _writeShot(tester, 'ark8-nudge-grab.png');
  });
}
