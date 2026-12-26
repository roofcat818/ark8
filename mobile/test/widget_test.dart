import 'package:flutter_test/flutter_test.dart';
import 'package:ark8/theme.dart';

void main() {
  test('ARK8 Arcade-Noir theme uses obsidian and a single phosphor accent', () {
    expect(Ark8Theme.obsidian.toARGB32(), 0xFF070908);
    expect(Ark8Theme.phosphor.toARGB32(), 0xFF7CFF9A);
    expect(Ark8Theme.green.toARGB32(), Ark8Theme.phosphor.toARGB32());
    expect(Ark8Theme.mono.fontFamily, 'monospace');
  });
}
