import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'bytes.dart';

const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

Future<String> derivePin(List<int> identitySignPub, List<int> identityDhPub) async {
  final digest = await Sha256().hash(
    concatBytes([utf8Bytes('ARK8-PIN-v1'), identitySignPub, identityDhPub]),
  );
  return formatPin(_encodeCrockford(digest.bytes.sublist(0, 5)));
}

String formatPin(String raw) {
  final n = normalizePin(raw);
  return '${n.substring(0, 4)}-${n.substring(4, 8)}';
}

String normalizePin(String pin) {
  final cleaned = pin
      .toUpperCase()
      .replaceAll(RegExp(r'[\u200B-\u200D\uFEFF]'), '')
      .replaceAll(RegExp(r'[^0-9A-Z]'), '');
  if (cleaned.length != 8) {
    throw FormatException('PIN must be 8 characters');
  }
  return cleaned
      .replaceAll('O', '0')
      .replaceAll('I', '1')
      .replaceAll('L', '1')
      .replaceAll('U', 'V');
}

String generateAliasPin([Random? random]) {
  final rng = random ?? Random.secure();
  final chars = List<String>.generate(8, (_) => _alphabet[rng.nextInt(_alphabet.length)]);
  return formatPin(chars.join());
}

String _encodeCrockford(List<int> bytes) {
  var bits = 0;
  var value = 0;
  final out = StringBuffer();
  for (final b in bytes) {
    value = (value << 8) | b;
    bits += 8;
    while (bits >= 5) {
      out.write(_alphabet[(value >> (bits - 5)) & 31]);
      bits -= 5;
    }
  }
  if (bits > 0) {
    out.write(_alphabet[(value << (5 - bits)) & 31]);
  }
  return out.toString().substring(0, 8);
}

class QrIdentity {
  QrIdentity({
    required this.pin,
    required this.signPub,
    required this.dhPub,
  });
  final String pin;
  final String signPub;
  final String dhPub;
}

String encodeQrPayload(String pin, String signPubB64, String dhPubB64) {
  final payload = jsonEncode({
    'v': 1,
    'pin': formatPin(pin),
    'signPub': signPubB64,
    'dhPub': dhPubB64,
  });
  return 'ark8:v1:${bytesToB64(utf8.encode(payload))}';
}

QrIdentity decodeQrPayload(String raw) {
  final trimmed = raw.trim();
  if (!trimmed.startsWith('ark8:v1:')) {
    throw FormatException('not an ARK8 QR payload');
  }
  final json = jsonDecode(fromUtf8(b64ToBytes(trimmed.substring('ark8:v1:'.length))))
      as Map<String, dynamic>;
  if (json['v'] != 1) throw FormatException('invalid ARK8 QR payload');
  return QrIdentity(
    pin: formatPin(json['pin'] as String),
    signPub: json['signPub'] as String,
    dhPub: json['dhPub'] as String,
  );
}
