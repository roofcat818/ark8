const stickerIds = [
  'ark',
  'eight',
  'phosphor',
  'pin',
  'wipe',
  'relay',
  'sanctuary',
  'nudge',
];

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

String stickerLabel(String id) => stickerLabels[id] ?? 'Sticker';
