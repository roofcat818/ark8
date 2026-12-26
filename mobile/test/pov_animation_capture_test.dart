import 'dart:io';
import 'dart:ui' as ui;

import 'package:ark8/app_state.dart';
import 'package:ark8/crypto/crypto.dart';
import 'package:ark8/l10n/ark8_l10n.dart';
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
const _frameCount = 48;
const _clipMs = 2400;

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

Future<void> _loadFonts() async {
  final material = _materialFontsDir();
  await _loadFont('Roboto', '$material/Roboto-Regular.ttf');
  await _loadFont('Roboto', '$material/Roboto-Medium.ttf');
  await _loadFont('Roboto', '$material/Roboto-Bold.ttf');
  await _loadFont('Noto Sans', '/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf');
  await _loadFont('MaterialIcons', '$material/MaterialIcons-Regular.otf');
}

Future<AppState> _seededState() async {
  final state = AppState(store: MemorySecureStore());
  final identity = await generateIdentity();
  final peer = await generateIdentity();
  state.identity = identity;
  state.characterId = 'ark8_char_1';
  state.ready = true;
  state.locked = false;
  state.languageOverride = 'tr';
  state.resolvedLanguage = 'tr';
  final now = DateTime.now().millisecondsSinceEpoch;
  state.vault.contacts[peer.pin] = Contact(
    pin: peer.pin,
    signPub: bytesToB64(peer.sign.publicKey),
    dhPub: bytesToB64(peer.dh.publicKey),
    displayName: 'NOVA',
    characterId: 'ark8_char_5',
  );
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
        expiresAt: now + 7 * 60 * 1000 + 38 * 1000,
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

Future<void> _pumpChat(WidgetTester tester, AppState state, String pin) async {
  tester.view.physicalSize = Size(_logicalSize.width * _pixelRatio, _logicalSize.height * _pixelRatio);
  tester.view.devicePixelRatio = _pixelRatio;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final base = Ark8Theme.dark();
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(
        textTheme: base.textTheme.apply(fontFamily: 'Roboto'),
        primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Roboto'),
      ),
      home: Directionality(
        textDirection: TextDirection.ltr,
        child: Ark8L10nScope(
          l10n: const Ark8L10n('tr'),
          child: RepaintBoundary(
            key: const ValueKey('ark8-shot'),
            child: ChatScreen(state: state, pin: pin),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _writeFrame(WidgetTester tester, String path) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('ark8-shot')));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: _pixelRatio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    expect(bytes, isNotNull);
    await File(path).writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
  });
}

Future<void> _encodeMp4(String framesDir, String output) async {
  final result = await Process.run('ffmpeg', [
    '-y',
    '-framerate',
    '20',
    '-i',
    '$framesDir/frame_%03d.png',
    '-c:v',
    'libx264',
    '-pix_fmt',
    'yuv420p',
    '-movflags',
    '+faststart',
    output,
  ]);
  expect(result.exitCode, 0, reason: result.stderr.toString());
  expect(File(output).existsSync(), isTrue);
  expect(File(output).lengthSync(), greaterThan(20 * 1024));
}

Future<void> _encodeMp4ToArtifacts(String framesDir, String mp4Name) async {
  final tmp = '/tmp/$mp4Name';
  await _encodeMp4(framesDir, tmp);
  await File(tmp).copy('$_artifactDir/$mp4Name');
}

Future<void> _captureClip(
  WidgetTester tester, {
  required String winkId,
  required String characterId,
  required String mp4Name,
}) async {
  final state = await _seededState();
  final pin = state.vault.contacts.keys.single;
  await _pumpChat(tester, state, pin);
  state.lastWinkChat = pin;
  state.lastWinkId = winkId;
  state.lastWinkCharacter = characterId;
  state.winkNonce++;
  state.notifyListeners();
  await tester.pump();

  final framesDir = Directory('/tmp/ark8-anim-$winkId');
  if (framesDir.existsSync()) {
    framesDir.deleteSync(recursive: true);
  }
  framesDir.createSync(recursive: true);

  final clipMs = winkId == 'water_balloon' ? 3800 : winkId == 'kiss' ? 3600 : _clipMs;
  final step = Duration(milliseconds: clipMs ~/ _frameCount);
  for (var i = 0; i < _frameCount; i++) {
    if (i > 0) await tester.pump(step);
    await _writeFrame(tester, '${framesDir.path}/frame_${i.toString().padLeft(3, '0')}.png');
  }

  expect(find.text('NOVA'), findsOneWidget);
  await tester.runAsync(() => _encodeMp4ToArtifacts(framesDir.path, mp4Name));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await _loadFonts();
    await Directory(_artifactDir).create(recursive: true);
  });

  testWidgets('export Knock MP4 over live chat', (tester) async {
    await _captureClip(
      tester,
      winkId: 'knock',
      characterId: 'ark8_char_2',
      mp4Name: 'ark8-anim-knock.mp4',
    );
  });

  testWidgets('export Water Balloon MP4 over live chat', (tester) async {
    await _captureClip(
      tester,
      winkId: 'water_balloon',
      characterId: 'ark8_char_3',
      mp4Name: 'ark8-anim-water-balloon.mp4',
    );
  });

  testWidgets('export Kiss MP4 over live chat', (tester) async {
    await _captureClip(
      tester,
      winkId: 'kiss',
      characterId: 'ark8_char_6',
      mp4Name: 'ark8-anim-kiss.mp4',
    );
  });
}
