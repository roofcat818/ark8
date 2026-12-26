import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ark8/avatar_view.dart';
import 'package:ark8/crypto/character.dart';
import 'package:ark8/crypto/wink.dart';
import 'package:ark8/l10n/ark8_l10n.dart';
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
      await tester.pump(const Duration(milliseconds: 2800));
      expect(done, true);
    }
  });
}
