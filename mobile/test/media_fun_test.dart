import 'package:ark8/crypto/gif_codec.dart';
import 'package:ark8/crypto/nudge.dart';
import 'package:ark8/crypto/sticker.dart';
import 'package:ark8/l10n/ark8_l10n.dart';
import 'package:ark8/msn_emoticon.dart';
import 'package:ark8/services/gif_channel.dart';
import 'package:ark8/sticker_view.dart';
import 'package:ark8/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('nudge ledger stays unlimited for sender and receiver', () {
    final ledger = NudgeLedger();
    for (var i = 0; i < 6; i++) {
      expect(ledger.trySend('PEER'), true);
      expect(ledger.tryAccept('PEER'), true);
    }
  });

  test('three original sticker packs expose sendable ids', () {
    expect(stickerPackIds('robots').length, 64);
    expect(stickerPackIds('retro'), contains('retro_smile'));
    expect(stickerPackIds('daily'), contains('daily_fire'));
    expect(isStickerId('robot_lumen_love'), true);
    expect(ark8GifCards(), isNotEmpty);
    expect(GifChannel(relayUrl: 'https://example.invalid').fallbackPack(), isNotEmpty);
  });

  testWidgets('MSN classics and robot stickers paint original art', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: Ark8Theme.dark(),
        home: Ark8L10nScope(
          l10n: const Ark8L10n('tr'),
          child: const Scaffold(
            body: Wrap(
              children: [
                MsnEmoticon(code: ':)', size: 32),
                MsnEmoticon(code: ':D', size: 32),
                MsnEmoticon(code: '(L)', size: 32),
                Ark8Sticker(stickerId: 'robot_kite_lol', size: 72),
                Ark8Sticker(stickerId: 'retro_wink', size: 72),
                Ark8Sticker(stickerId: 'daily_wave', size: 72),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.byType(MsnEmoticon), findsNWidgets(3));
    expect(find.byType(Ark8Sticker), findsNWidgets(3));
    expect(msnAwareSpans('selam :)').length, greaterThan(1));
  });
}
