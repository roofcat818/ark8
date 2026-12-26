import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import 'crypto/bytes.dart';
import 'l10n/ark8_l10n.dart';
import 'theme.dart';

class ProfileCropScreen extends StatefulWidget {
  const ProfileCropScreen({super.key, required this.bytes});
  final Uint8List bytes;

  @override
  State<ProfileCropScreen> createState() => _ProfileCropScreenState();
}

class _ProfileCropScreenState extends State<ProfileCropScreen> {
  final _boundary = GlobalKey();
  final _transform = TransformationController();
  bool _saving = false;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final boundary = _boundary.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) return;
      final decoded = img.decodeImage(data.buffer.asUint8List());
      if (decoded == null) return;
      final side = decoded.width < decoded.height ? decoded.width : decoded.height;
      final cropped = img.copyCrop(
        decoded,
        x: (decoded.width - side) ~/ 2,
        y: (decoded.height - side) ~/ 2,
        width: side,
        height: side,
      );
      final resized = img.copyResize(cropped, width: 256, height: 256, interpolation: img.Interpolation.average);
      var quality = 82;
      var jpeg = Uint8List.fromList(img.encodeJpg(resized, quality: quality));
      while (jpeg.length > 28000 && quality > 46) {
        quality -= 8;
        jpeg = Uint8List.fromList(img.encodeJpg(resized, quality: quality));
      }
      if (!mounted) return;
      Navigator.pop(context, bytesToB64(jpeg));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return Scaffold(
      backgroundColor: Ark8Theme.canvas,
      appBar: AppBar(title: Text(l10n.t('adjustPhoto'))),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: SizedBox(
                width: 280,
                height: 280,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RepaintBoundary(
                      key: _boundary,
                      child: ClipOval(
                        child: InteractiveViewer(
                          transformationController: _transform,
                          minScale: 1,
                          maxScale: 4,
                          child: Image.memory(widget.bytes, fit: BoxFit.cover, width: 280, height: 280),
                        ),
                      ),
                    ),
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Ark8Theme.amber, width: 2),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Text(l10n.t('adjustPhotoHint'), textAlign: TextAlign.center, style: const TextStyle(color: Ark8Theme.muted)),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(l10n.t('save')),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
