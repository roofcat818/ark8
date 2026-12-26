import 'dart:typed_data';

const maxGifBytes = 400000;
const gifMime = 'image/gif';

const maxVoiceBytes = 1500000;
const maxPhotoBytes = 1500000;
const maxVideoBytes = 4500000;
const voiceMime = 'audio/mp4';
const photoMime = 'image/jpeg';
const videoMime = 'video/mp4';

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

bool isVoiceNoteKind(String? kind) => kind == 'voice_note';
bool isViewOnceKind(String? kind) => kind == 'photo' || kind == 'video';
bool isEphemeralMediaKind(String? kind) => kind == 'voice_note' || kind == 'photo' || kind == 'video';

bool isJpegBytes(Uint8List bytes) =>
    bytes.length >= 3 && bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff;

bool isPngBytes(Uint8List bytes) =>
    bytes.length >= 8 && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4e && bytes[3] == 0x47;

bool isWebpBytes(Uint8List bytes) =>
    bytes.length >= 12 &&
    bytes[0] == 0x52 &&
    bytes[1] == 0x49 &&
    bytes[2] == 0x46 &&
    bytes[3] == 0x46 &&
    bytes[8] == 0x57 &&
    bytes[9] == 0x45 &&
    bytes[10] == 0x42 &&
    bytes[11] == 0x50;

bool isMp4Bytes(Uint8List bytes) =>
    bytes.length >= 12 && bytes[4] == 0x66 && bytes[5] == 0x74 && bytes[6] == 0x79 && bytes[7] == 0x70;

void assertVoicePayload(Uint8List bytes) {
  if (bytes.length < 8) {
    throw const FormatException('voice note is empty');
  }
  if (bytes.length > maxVoiceBytes) {
    throw const FormatException('voice note exceeds size limit');
  }
}

void assertPhotoPayload(Uint8List bytes) {
  if (!isJpegBytes(bytes) && !isPngBytes(bytes) && !isGifBytes(bytes) && !isWebpBytes(bytes)) {
    throw const FormatException('photo must be JPEG, PNG, GIF, or WebP');
  }
  if (bytes.length > maxPhotoBytes) {
    throw const FormatException('photo exceeds size limit');
  }
}

void assertVideoPayload(Uint8List bytes) {
  if (!isMp4Bytes(bytes)) {
    throw const FormatException('video must be MP4 or MOV');
  }
  if (bytes.length > maxVideoBytes) {
    throw const FormatException('video exceeds size limit');
  }
}

void zeroBytes(Uint8List bytes) {
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = 0;
  }
}
