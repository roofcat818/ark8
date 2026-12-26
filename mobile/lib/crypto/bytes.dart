import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

Uint8List utf8Bytes(String s) => Uint8List.fromList(utf8.encode(s));

String fromUtf8(List<int> b) => utf8.decode(b);

Uint8List concatBytes(List<List<int>> parts) {
  final len = parts.fold<int>(0, (n, p) => n + p.length);
  final out = Uint8List(len);
  var o = 0;
  for (final p in parts) {
    out.setRange(o, o + p.length, p);
    o += p.length;
  }
  return out;
}

String bytesToHex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

String bytesToB64(List<int> b) =>
    base64Url.encode(b).replaceAll('=', '');

Uint8List b64ToBytes(String s) {
  var padded = s;
  final rem = padded.length % 4;
  if (rem > 0) padded = padded.padRight(padded.length + (4 - rem), '=');
  return Uint8List.fromList(base64Url.decode(padded));
}

bool equalBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

Uint8List randomBytes(int n) {
  final r = Random.secure();
  return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256)));
}

Uint8List u32be(int n) {
  final b = ByteData(4)..setUint32(0, n, Endian.big);
  return b.buffer.asUint8List();
}
