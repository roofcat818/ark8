import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ark8/theme.dart';

void main() {
  test('ARK8 luxury theme uses matte charcoal and a warm amber accent', () {
    expect(Ark8Theme.canvas.toARGB32(), 0xFF0B0D11);
    expect(Ark8Theme.surface.toARGB32(), 0xFF141820);
    expect(Ark8Theme.surfaceAlt.toARGB32(), 0xFF1A1F29);
    expect(Ark8Theme.line.toARGB32(), 0xFF252C38);
    expect(Ark8Theme.amber.toARGB32(), 0xFFE2A23B);
    expect(Ark8Theme.emerald.toARGB32(), 0xFF4ADE80);
    expect(Ark8Theme.text.toARGB32(), 0xFFF3F5F8);
    expect(Ark8Theme.muted.toARGB32(), 0xFF8E97A6);
    expect(Ark8Theme.timestamp.toARGB32(), 0xFF616B7A);
    Ark8Theme.applyPalette('oled_black');
    expect(Ark8Theme.canvas.toARGB32(), 0xFF000000);
    Ark8Theme.applyPalette('night_sapphire');
    expect(Ark8Theme.canvas.toARGB32(), 0xFF06101F);
    expect(Ark8Theme.amber.toARGB32(), 0xFF7EB0FF);
    Ark8Theme.applyPalette('obsidian_amber');
    expect(Ark8Theme.canvas.toARGB32(), 0xFF0B0D11);
    expect(ark8Palettes.keys, containsAll(['obsidian_amber', 'night_sapphire', 'emerald_dark', 'burgundy_velvet', 'oled_black']));
  });

  testWidgets('switching app theme changes the rendered scaffold and accent', (tester) async {
    Ark8Theme.applyPalette('obsidian_amber');
    await tester.pumpWidget(
      MaterialApp(
        theme: Ark8Theme.dark(),
        home: Scaffold(
          backgroundColor: Ark8Theme.canvas,
          body: ColoredBox(color: Ark8Theme.amber, child: const SizedBox.expand()),
        ),
      ),
    );
    final amberScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(amberScaffold.backgroundColor?.toARGB32(), 0xFF0B0D11);

    Ark8Theme.applyPalette('burgundy_velvet');
    await tester.pumpWidget(
      MaterialApp(
        theme: Ark8Theme.dark(),
        home: Scaffold(
          backgroundColor: Ark8Theme.canvas,
          body: ColoredBox(color: Ark8Theme.amber, child: const SizedBox.expand()),
        ),
      ),
    );
    final burgundyScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(burgundyScaffold.backgroundColor?.toARGB32(), 0xFF18080E);
    expect(Ark8Theme.amber.toARGB32(), 0xFFE08A98);
    Ark8Theme.applyPalette('obsidian_amber');
  });
}
