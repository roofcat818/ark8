const winkIds = ['kiss', 'water_balloon', 'spark'];

const winkLabels = {
  'kiss': 'Kiss',
  'water_balloon': 'Water Balloon',
  'spark': 'Ping/Spark',
};

bool isWinkId(String? value) => value != null && winkIds.contains(value);

String winkLabel(String id) => winkLabels[id] ?? 'Wink';
