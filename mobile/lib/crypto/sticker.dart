const legacyStickerIds = [
  'ark',
  'eight',
  'phosphor',
  'pin',
  'wipe',
  'relay',
  'sanctuary',
  'nudge',
];

const robotStickerCast = ['kite', 'rook', 'vane', 'hex', 'lumen', 'nyx', 'sol', 'wisp'];
const robotStickerReacts = ['lol', 'love', 'shock', 'cool', 'gg', 'sleepy', 'wave', 'fire'];
const retroStickerIds = [
  'retro_smile',
  'retro_grin',
  'retro_wink',
  'retro_tongue',
  'retro_sad',
  'retro_cry',
  'retro_cool',
  'retro_heart',
  'retro_kiss',
  'retro_angry',
  'retro_sleep',
  'retro_party',
];
const dailyStickerIds = [
  'daily_lol',
  'daily_love',
  'daily_shock',
  'daily_cool',
  'daily_gg',
  'daily_sleepy',
  'daily_wave',
  'daily_fire',
  'daily_ok',
  'daily_no',
  'daily_yes',
  'daily_think',
];

final robotStickerIds = [
  for (final cast in robotStickerCast)
    for (final react in robotStickerReacts) 'robot_${cast}_$react',
];

final stickerIds = [
  ...legacyStickerIds,
  ...robotStickerIds,
  ...retroStickerIds,
  ...dailyStickerIds,
];

List<String> stickerPackIds(String pack) {
  if (pack == 'robots') return robotStickerIds;
  if (pack == 'retro') return retroStickerIds;
  if (pack == 'daily') return dailyStickerIds;
  return stickerIds;
}

const stickerLabels = {
  'ark': 'Ark',
  'eight': 'Eight',
  'phosphor': 'Phosphor',
  'pin': 'PIN',
  'wipe': 'Wipe',
  'relay': 'Relay',
  'sanctuary': 'Sanctuary',
  'nudge': 'Nudge',
};

bool isStickerId(String? value) => value != null && stickerIds.contains(value);

String stickerLabel(String id) => stickerLabels[id] ?? (isStickerId(id) ? id : 'Sticker');

String? robotStickerCharacterId(String stickerId) {
  const map = {
    'kite': 'ark8_char_1',
    'rook': 'ark8_char_2',
    'vane': 'ark8_char_3',
    'hex': 'ark8_char_4',
    'lumen': 'ark8_char_5',
    'nyx': 'ark8_char_6',
    'sol': 'ark8_char_7',
    'wisp': 'ark8_char_8',
  };
  if (!stickerId.startsWith('robot_')) return null;
  final parts = stickerId.split('_');
  if (parts.length < 3) return null;
  return map[parts[1]];
}

String? robotStickerReact(String stickerId) {
  if (!stickerId.startsWith('robot_')) return null;
  final parts = stickerId.split('_');
  if (parts.length < 3) return null;
  return parts.sublist(2).join('_');
}
