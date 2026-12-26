/// Build-time relay endpoint. Override with `--dart-define=ARK8_RELAY_URL=...`.
const String kDefaultRelayUrl = String.fromEnvironment(
  'ARK8_RELAY_URL',
  defaultValue: 'https://ark8-relay.onrender.com',
);

const String kLegacyLocalRelayUrl = 'http://127.0.0.1:8443';
