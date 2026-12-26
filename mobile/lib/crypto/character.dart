const characterIds = [
  'ark8_char_1',
  'ark8_char_2',
  'ark8_char_3',
  'ark8_char_4',
  'ark8_char_5',
  'ark8_char_6',
  'ark8_char_7',
  'ark8_char_8',
];

class Ark8Character {
  const Ark8Character({
    required this.id,
    required this.codename,
    required this.presentation,
  });

  final String id;
  final String codename;
  final String presentation; // male | female
}

const ark8Characters = [
  Ark8Character(id: 'ark8_char_1', codename: 'KITE', presentation: 'male'),
  Ark8Character(id: 'ark8_char_2', codename: 'ROOK', presentation: 'male'),
  Ark8Character(id: 'ark8_char_3', codename: 'VANE', presentation: 'male'),
  Ark8Character(id: 'ark8_char_4', codename: 'HEX', presentation: 'male'),
  Ark8Character(id: 'ark8_char_5', codename: 'LUMEN', presentation: 'female'),
  Ark8Character(id: 'ark8_char_6', codename: 'NYX', presentation: 'female'),
  Ark8Character(id: 'ark8_char_7', codename: 'SOL', presentation: 'female'),
  Ark8Character(id: 'ark8_char_8', codename: 'WISP', presentation: 'female'),
];

bool isCharacterId(String? value) => value != null && characterIds.contains(value);

Ark8Character? characterById(String id) {
  for (final character in ark8Characters) {
    if (character.id == id) return character;
  }
  return null;
}

String defaultCharacterId(String pin) {
  var n = 0;
  for (var i = 0; i < pin.length; i++) {
    n = (n + pin.codeUnitAt(i) * (i + 1)) % characterIds.length;
  }
  return characterIds[n];
}

String resolveCharacterId(String? value, String fallbackPin) {
  return isCharacterId(value) ? value! : defaultCharacterId(fallbackPin);
}

void assertCharacterId(String? value) {
  if (!isCharacterId(value)) {
    throw const FormatException('unknown ARK8 character');
  }
}
