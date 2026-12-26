import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../crypto/bytes.dart';
import '../crypto/media.dart';

/// In-memory media I/O. Temp files are overwritten and deleted; nothing is saved to gallery/music.
class MediaIo {
  AudioPlayer? _player;
  AudioRecorder? _recorder;
  File? _voiceTemp;

  Future<String?> pickProfilePhotoB64() async {
    try {
      return await _pickProfilePhotoB64();
    } catch (_) {
      final bytes = await pickPhotoBytes();
      if (bytes == null) return null;
      return _encodeProfileThumb(bytes);
    }
  }

  Future<String?> _pickProfilePhotoB64() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 85,
    );
    if (picked == null) return null;
    final raw = await picked.readAsBytes();
    return _encodeProfileThumb(raw);
  }

  String? _encodeProfileThumb(Uint8List raw) {
    final decoded = img.decodeImage(raw);
    if (decoded == null) return null;
    final side = decoded.width < decoded.height ? decoded.width : decoded.height;
    final cropped = img.copyCrop(
      decoded,
      x: (decoded.width - side) ~/ 2,
      y: (decoded.height - side) ~/ 2,
      width: side,
      height: side,
    );
    final resized = img.copyResize(cropped, width: 128, height: 128, interpolation: img.Interpolation.average);
    var quality = 78;
    var jpeg = Uint8List.fromList(img.encodeJpg(resized, quality: quality));
    while (jpeg.length > 18_000 && quality > 42) {
      quality -= 8;
      jpeg = Uint8List.fromList(img.encodeJpg(resized, quality: quality));
    }
    if (jpeg.length > 24_000) return null;
    return bytesToB64(jpeg);
  }

  Future<Uint8List?> pickPhotoBytes() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'gif'],
      withData: true,
    );
    final bytes = result?.files.single.bytes;
    if (bytes == null) return null;
    assertPhotoPayload(bytes);
    return bytes;
  }

  Future<Uint8List?> pickVideoBytes() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['mp4'],
      withData: true,
    );
    final bytes = result?.files.single.bytes;
    if (bytes == null) return null;
    assertVideoPayload(bytes);
    return bytes;
  }

  Future<Uint8List?> pickVoiceBytes() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['m4a', 'aac', 'mp4', 'wav'],
      withData: true,
    );
    final bytes = result?.files.single.bytes;
    if (bytes == null) return null;
    assertVoicePayload(bytes);
    return bytes;
  }

  Future<bool> startVoiceRecord() async {
    try {
      _recorder ??= AudioRecorder();
      if (!await _recorder!.hasPermission()) return false;
      final dir = await getTemporaryDirectory();
      _voiceTemp = File('${dir.path}/ark8-voice-${DateTime.now().microsecondsSinceEpoch}.m4a');
      await _recorder!.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: _voiceTemp!.path);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Uint8List?> stopVoiceRecord() async {
    try {
      final path = await _recorder?.stop();
      final file = path == null ? _voiceTemp : File(path);
      if (file == null || !await file.exists()) return null;
      final bytes = await file.readAsBytes();
      await wipeTempFile(file);
      _voiceTemp = null;
      assertVoicePayload(bytes);
      return bytes;
    } catch (_) {
      if (_voiceTemp != null) await wipeTempFile(_voiceTemp!);
      _voiceTemp = null;
      return null;
    }
  }

  Future<void> playVoiceBytes(Uint8List bytes) async {
    try {
      _player ??= AudioPlayer();
      await _player!.stop();
      await _player!.play(BytesSource(bytes, mimeType: voiceMime));
    } catch (_) {}
  }

  Future<void> wipeTempFile(File file) async {
    if (!await file.exists()) return;
    final len = await file.length();
    await file.writeAsBytes(Uint8List(len == 0 ? 64 : len), flush: true);
    await file.delete();
  }

  Future<File> writePrivateTemp(Uint8List bytes, String suffix) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/ark8-${DateTime.now().microsecondsSinceEpoch}.$suffix');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }
}
