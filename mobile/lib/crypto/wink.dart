import 'dart:typed_data';

import 'bytes.dart';

const winkIds = ['kiss', 'water_balloon', 'hug', 'spark'];

const winkLabels = {
  'kiss': 'Kiss',
  'water_balloon': 'Water Balloon',
  'hug': 'Hug',
  'spark': 'Ping/Spark',
};

const avatarKinds = ['monogram', 'icon', 'image'];
const avatarIcons = ['ark', 'eight', 'phosphor', 'pin', 'sanctuary', 'relay'];
const maxAvatarBytes = 48000;
const avatarImageMimes = ['image/png', 'image/jpeg', 'image/webp'];

class WinkAvatar {
  WinkAvatar({
    required this.kind,
    required this.glyph,
    this.mime,
    this.imageB64,
  });

  final String kind;
  final String glyph;
  final String? mime;
  final String? imageB64;

  Map<String, dynamic> toJson() => {
        'kind': kind,
        'glyph': glyph,
        if (mime != null) 'mime': mime,
        if (imageB64 != null) 'imageB64': imageB64,
      };

  factory WinkAvatar.fromJson(Map<String, dynamic> j) => WinkAvatar(
        kind: j['kind'] as String? ?? 'monogram',
        glyph: j['glyph'] as String? ?? 'A8',
        mime: j['mime'] as String?,
        imageB64: j['imageB64'] as String?,
      );
}

bool isWinkId(String? value) => value != null && winkIds.contains(value);

String winkLabel(String id) => winkLabels[id] ?? 'Wink';

bool isAvatarKind(String? value) => value != null && avatarKinds.contains(value);

bool isAvatarIcon(String? value) => value != null && avatarIcons.contains(value);

String defaultMonogram(String pin) {
  final compact = pin.replaceAll(RegExp(r'[^0-9A-Za-z]'), '').toUpperCase();
  final head = compact.length >= 2 ? compact.substring(0, 2) : compact;
  return (head.isEmpty ? 'A8' : head).padRight(2, '8');
}

bool isAvatarImageBytes(Uint8List bytes) => avatarMimeForBytes(bytes) != null;

String? avatarMimeForBytes(Uint8List bytes) {
  if (bytes.length >= 8 && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4e && bytes[3] == 0x47) {
    return 'image/png';
  }
  if (bytes.length >= 3 && bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff) {
    return 'image/jpeg';
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'image/webp';
  }
  return null;
}

void assertAvatarImage(Uint8List bytes) {
  if (!isAvatarImageBytes(bytes)) {
    throw const FormatException('avatar is not a PNG, JPEG, or WebP image');
  }
  if (bytes.length > maxAvatarBytes) {
    throw const FormatException('avatar image exceeds 48 KB limit');
  }
}

WinkAvatar monogramAvatar(String pin) => WinkAvatar(kind: 'monogram', glyph: defaultMonogram(pin));

void assertWinkAvatar(WinkAvatar avatar) {
  if (!isAvatarKind(avatar.kind)) {
    throw const FormatException('unknown avatar kind');
  }
  if (avatar.kind == 'monogram') {
    if (!RegExp(r'^[0-9A-Z]{1,2}$').hasMatch(avatar.glyph)) {
      throw const FormatException('invalid monogram');
    }
    return;
  }
  if (avatar.kind == 'icon') {
    if (!isAvatarIcon(avatar.glyph)) {
      throw const FormatException('unknown avatar icon');
    }
    return;
  }
  if (avatar.imageB64 == null || avatar.imageB64!.isEmpty) {
    throw const FormatException('image avatar missing bytes');
  }
  if (avatar.mime != null && !avatarImageMimes.contains(avatar.mime)) {
    throw const FormatException('unsupported avatar mime');
  }
  assertAvatarImage(b64ToBytes(avatar.imageB64!));
}

WinkAvatar winkAvatarFromPayload({
  String? avatarKind,
  String? avatarGlyph,
  String? mediaMime,
  String? mediaB64,
  required String fallbackPin,
}) {
  if (avatarKind == null) return monogramAvatar(fallbackPin);
  final avatar = WinkAvatar(
    kind: avatarKind,
    glyph: avatarGlyph ?? defaultMonogram(fallbackPin),
    mime: mediaMime,
    imageB64: mediaB64,
  );
  try {
    assertWinkAvatar(avatar);
    return avatar;
  } catch (_) {
    return monogramAvatar(fallbackPin);
  }
}
