import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'crypto/crypto.dart';
import 'sticker_view.dart';
import 'theme.dart';

const ark8Emoji = [
  '😀', '😁', '😂', '😊', '😍', '😘', '😎', '🤔',
  '😴', '😢', '😡', '👍', '👎', '👏', '🙏', '🔥',
  '✨', '💧', '🎯', '🛡️', '🛰️', '⚓', '🟢', '⬛',
];

Future<String?> showEmojiPicker(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Ark8Theme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(2)),
      side: BorderSide(color: Ark8Theme.line),
    ),
    builder: (context) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: GridView.count(
          crossAxisCount: 8,
          shrinkWrap: true,
          children: [
            for (final e in ark8Emoji)
              InkWell(
                onTap: () => Navigator.pop(context, e),
                child: Center(child: Text(e, style: const TextStyle(fontSize: 22))),
              ),
          ],
        ),
      );
    },
  );
}

Future<String?> showStickerPicker(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Ark8Theme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(2)),
      side: BorderSide(color: Ark8Theme.line),
    ),
    builder: (context) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          children: [
            for (final id in stickerIds)
              InkWell(
                onTap: () => Navigator.pop(context, id),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Ark8Sticker(stickerId: id, size: 68),
                ),
              ),
          ],
        ),
      );
    },
  );
}

Future<Uint8List?> pickGifBytes() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['gif'],
    withData: true,
  );
  final bytes = result?.files.single.bytes;
  if (bytes == null) return null;
  assertGifPayload(bytes);
  return bytes;
}

Future<Uint8List?> pickAvatarBytes() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
    withData: true,
  );
  final bytes = result?.files.single.bytes;
  if (bytes == null) return null;
  assertAvatarImage(bytes);
  return bytes;
}
