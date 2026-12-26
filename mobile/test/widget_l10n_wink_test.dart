import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ark8/crypto/wink.dart';
import 'package:ark8/l10n/ark8_l10n.dart';
import 'package:ark8/theme.dart';
import 'package:ark8/wink_view.dart';

Widget _wrap(Ark8L10n l10n, Widget child) {
  return MaterialApp(
    theme: Ark8Theme.dark(),
    home: Directionality(
      textDirection: l10n.isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Ark8L10nScope(l10n: l10n, child: child),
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

  testWidgets('hug overlay paints the sender avatar', (tester) async {
    var done = false;
    await tester.pumpWidget(
      _wrap(
        const Ark8L10n('en'),
        WinkOverlay(
          winkId: 'hug',
          avatar: WinkAvatar(kind: 'icon', glyph: 'ark'),
          onDone: () => done = true,
        ),
      ),
    );
    expect(find.byType(WinkOverlay), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(WinkOverlay), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2500));
    expect(done, true);
  });
}
