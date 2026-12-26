import 'package:flutter_test/flutter_test.dart';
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
    Ark8Theme.applyPalette('obsidian_amber');
    expect(Ark8Theme.canvas.toARGB32(), 0xFF0B0D11);
    expect(ark8Palettes.keys, containsAll(['obsidian_amber', 'night_sapphire', 'emerald_dark', 'burgundy_velvet', 'oled_black']));
  });
}
