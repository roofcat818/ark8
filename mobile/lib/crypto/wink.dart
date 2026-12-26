const effectIds = [
  'nudge',
  'kiss',
  'water_balloon',
  'hug',
  'knock',
  'high_five',
  'shhh',
  'wink',
];

const winkIds = [
  'kiss',
  'water_balloon',
  'hug',
  'knock',
  'high_five',
  'shhh',
  'wink',
];

const winkLabels = {
  'kiss': 'Kiss',
  'water_balloon': 'Water Balloon',
  'hug': 'Hug',
  'knock': 'Knock',
  'high_five': 'High Five',
  'shhh': 'Shhh',
  'wink': 'Wink',
};

bool isEffectId(String? value) => value != null && effectIds.contains(value);

bool isWinkId(String? value) => value != null && winkIds.contains(value);

String winkLabel(String id) => winkLabels[id] ?? 'Wink';
