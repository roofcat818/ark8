import 'dart:typed_data';

const maxGifBytes = 400000;
const gifMime = 'image/gif';

bool isGifBytes(Uint8List bytes) {
  if (bytes.length < 6) return false;
  final sig = String.fromCharCodes(bytes.sublist(0, 6));
  return sig == 'GIF87a' || sig == 'GIF89a';
}

void assertGifPayload(Uint8List bytes) {
  if (!isGifBytes(bytes)) {
    throw const FormatException('attachment is not a GIF');
  }
  if (bytes.length > maxGifBytes) {
    throw const FormatException('GIF exceeds 400 KB limit');
  }
}
