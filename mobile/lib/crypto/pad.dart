import 'dart:typed_data';
import 'bytes.dart';

const padBucket = 256;
final padMagic = utf8Bytes('ARK8PAD1');

Uint8List padPayload(List<int> plaintext) {
  final header = concatBytes([padMagic, u32be(plaintext.length)]);
  final minLen = header.length + plaintext.length;
  final paddedLen = ((minLen + padBucket - 1) ~/ padBucket) * padBucket;
  final out = Uint8List(paddedLen);
  out.setRange(0, header.length, header);
  out.setRange(header.length, header.length + plaintext.length, plaintext);
  if (paddedLen > minLen) {
    out.setRange(minLen, paddedLen, randomBytes(paddedLen - minLen));
  }
  return out;
}

Uint8List unpadPayload(List<int> padded) {
  final bytes = padded is Uint8List ? padded : Uint8List.fromList(padded);
  if (bytes.length >= padMagic.length + 4 && _startsWith(bytes, padMagic)) {
    final len = ByteData.sublistView(bytes, padMagic.length, padMagic.length + 4).getUint32(0, Endian.big);
    final start = padMagic.length + 4;
    if (len > bytes.length - start) {
      throw const FormatException('invalid padded payload');
    }
    return Uint8List.fromList(bytes.sublist(start, start + len));
  }
  return bytes;
}

bool _startsWith(Uint8List bytes, List<int> prefix) {
  if (bytes.length < prefix.length) return false;
  for (var i = 0; i < prefix.length; i++) {
    if (bytes[i] != prefix[i]) return false;
  }
  return true;
}
