import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ark8/avatar_view.dart';
import 'package:ark8/crypto/character.dart';
import 'package:ark8/crypto/wink.dart';
import 'package:ark8/l10n/ark8_l10n.dart';
import 'package:ark8/media_view.dart';
import 'package:ark8/models.dart';
import 'package:ark8/screens.dart';
import 'package:ark8/theme.dart';
import 'package:ark8/wink_view.dart';

Widget _wrap(Ark8L10n l10n, Widget child) {
  return MaterialApp(
    theme: Ark8Theme.dark(),
    home: Directionality(
      textDirection: l10n.isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Ark8L10nScope(
        l10n: l10n,
        child: SizedBox.expand(child: child),
      ),
    ),
  );
}

void main() {
  testWidgets('Turkish lock copy and Arabic RTL resolve through Ark8L10n', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const Ark8L10n('tr'),
        Builder(
          builder: (context) => Text(Ark8L10n.of(context).t('unlock')),
        ),
      ),
    );
    expect(find.text('Kilidi aç'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        const Ark8L10n('ar'),
        Builder(
          builder: (context) => Text(Ark8L10n.of(context).t('hug')),
        ),
      ),
    );
    expect(find.text('عناق'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('عناق'))), TextDirection.rtl);
  });

  testWidgets('all eight ARK8 characters render as procedural avatars', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const Ark8L10n('en'),
        Wrap(
          children: [
            for (final id in characterIds) Ark8Avatar(characterId: id, size: 48),
          ],
        ),
      ),
    );
    expect(find.byType(Ark8Avatar), findsNWidgets(8));
    expect(characterIds, [
      'ark8_char_1',
      'ark8_char_2',
      'ark8_char_3',
      'ark8_char_4',
      'ark8_char_5',
      'ark8_char_6',
      'ark8_char_7',
      'ark8_char_8',
    ]);
  });

  testWidgets('all eight POV overlays render the sender character', (tester) async {
    expect(effectIds.length, 8);
    for (final effectId in effectIds) {
      var done = false;
      await tester.pumpWidget(
        _wrap(
          const Ark8L10n('en'),
          WinkOverlay(
            key: ValueKey(effectId),
            winkId: effectId,
            characterId: 'ark8_char_5',
            onDone: () => done = true,
          ),
        ),
      );
      expect(find.byType(WinkOverlay), findsOneWidget);
      await tester.pump();
      expect(find.byType(Ark8Avatar), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(Ark8Avatar), findsOneWidget);
      if (effectId == 'knock') {
        expect(find.byKey(const ValueKey('knock-fracture')), findsOneWidget);
      }
      if (effectId == 'nudge') {
        expect(find.byKey(const ValueKey('nudge-grip')), findsOneWidget);
        expect(nudgeReach(0.30), 1);
        expect(nudgeShakeOffset(0).distance, 0);
        expect(nudgeShakeOffset(0.32).distance, greaterThan(4));
      }
      await tester.pump(const Duration(milliseconds: 4200));
      expect(done, true);
    }
  });

  testWidgets('all eight cyber-humanoid poses paint for every character', (tester) async {
    const poses = CharacterPose.values;
    for (final id in characterIds) {
      await tester.pumpWidget(
        _wrap(
          const Ark8L10n('en'),
          Wrap(
            children: [
              for (final pose in poses) Ark8Avatar(characterId: id, size: 56, pose: pose, circular: false),
            ],
          ),
        ),
      );
      expect(find.byType(Ark8Avatar), findsNWidgets(poses.length));
    }
  });

  testWidgets('chat header centers identity and keeps call buttons on the trailing edge', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const Ark8L10n('en'),
        Scaffold(
          appBar: ChatAppBar(
            characterId: 'ark8_char_5',
            label: 'NOVA',
            onVoice: () {},
            onVideo: () {},
            onMenu: (_) {},
            menuItems: const [PopupMenuItem(value: 'safety', child: Text('Safety'))],
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('chat-header-identity')), findsOneWidget);
    expect(find.text('NOVA'), findsOneWidget);
    expect(find.byType(Ark8Avatar), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-header-voice')), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-header-video')), findsOneWidget);
    expect(find.textContaining('last seen'), findsNothing);
    expect(find.textContaining('Last seen'), findsNothing);

    final identity = tester.getCenter(find.byKey(const ValueKey('chat-header-identity')));
    final voice = tester.getCenter(find.byKey(const ValueKey('chat-header-voice')));
    final video = tester.getCenter(find.byKey(const ValueKey('chat-header-video')));
    final screen = tester.getSize(find.byType(Scaffold));
    expect(identity.dx, closeTo(screen.width / 2, 8));
    expect(voice.dx, greaterThan(screen.width * 0.7));
    expect(video.dx, greaterThan(voice.dx));
  });

  testWidgets('view-once media stays a compact pill with no timeline thumbnail', (tester) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await tester.pumpWidget(
      _wrap(
        const Ark8L10n('tr'),
        Scaffold(
          body: Column(
          children: [
            ViewOncePill(
              message: ChatMessage(
                id: 'ph',
                chatPin: 'PEER',
                outgoing: false,
                body: 'PHOTO',
                sentAt: now,
                kind: 'photo',
                mediaB64: 'xx',
                viewOnce: true,
              ),
              onOpen: () {},
            ),
            ViewOncePill(
              message: ChatMessage(
                id: 'opened',
                chatPin: 'PEER',
                outgoing: false,
                body: 'PHOTO',
                sentAt: now,
                kind: 'photo',
                viewOnce: true,
                consumedAt: now,
                expiresAt: now + 8 * 60 * 1000,
              ),
              onOpen: null,
            ),
            VoiceNoteBubble(
              message: ChatMessage(
                id: 'vn',
                chatPin: 'PEER',
                outgoing: false,
                body: 'VOICE',
                sentAt: now,
                kind: 'voice_note',
                mediaB64: 'yy',
                consumedAt: now,
                expiresAt: now + 8 * 60 * 1000,
              ),
              onListen: () {},
            ),
          ],
        ),
        ),
      ),
    );
    expect(find.text('Fotoğraf'), findsOneWidget);
    expect(find.text('Açıldı'), findsOneWidget);
    expect(find.text('0:14'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
    expect(find.byType(Image), findsNothing);
    expect(find.textContaining(RegExp(r'0[0-8]:[0-5][0-9]')), findsWidgets);
  });
}
