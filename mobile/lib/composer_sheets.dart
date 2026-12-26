import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'crypto/crypto.dart';
import 'l10n/ark8_l10n.dart';
import 'theme.dart';

export 'media_drawer.dart' show ark8Emoji;

Future<String?> showAttachSheet(BuildContext context) {
  final l10n = Ark8L10n.of(context);
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Ark8Theme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_outlined, color: Ark8Theme.amber),
                title: Text(l10n.t('photoGallery')),
                onTap: () => Navigator.pop(context, 'photo'),
              ),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined, color: Ark8Theme.amber),
                title: Text(l10n.t('photoCamera')),
                onTap: () => Navigator.pop(context, 'camera'),
              ),
              ListTile(
                leading: const Icon(Icons.videocam_outlined, color: Ark8Theme.amber),
                title: Text(l10n.t('videoGallery')),
                onTap: () => Navigator.pop(context, 'video'),
              ),
            ],
          ),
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
