/// Relay reconnect and registration recovery helpers.
bool needsRelayReregister(Object error) {
  final text = error.toString().toLowerCase();
  const markers = [
    'auth_failed',
    'unknown_account',
    'not_registered',
    'account_not_found',
    'unknown',
    '401',
    '404',
    'unauthenticated',
  ];
  return markers.any(text.contains);
}

bool relayAuthSucceeded({required bool connected, required bool connecting}) {
  return connected && !connecting;
}

int reconnectDelaySeconds(int attempt) {
  const delays = [1, 2, 4, 8, 15];
  if (attempt <= 0) return delays.first;
  if (attempt >= delays.length) return delays.last;
  return delays[attempt];
}

const relayAuthTimeout = Duration(seconds: 12);
