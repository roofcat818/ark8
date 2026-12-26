import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import 'crypto/media.dart';
import 'crypto/retention.dart';
import 'l10n/ark8_l10n.dart';
import 'models.dart';
import 'services/media_io.dart';
import 'theme.dart';

/// Compact WhatsApp-style view-once row. Never paints a timeline thumbnail.
class ViewOncePill extends StatelessWidget {
  const ViewOncePill({
    super.key,
    required this.message,
    required this.onOpen,
  });

  final ChatMessage message;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    final opened = message.viewOnceSpent;
    final label = message.kind == 'video' ? l10n.t('video') : l10n.t('photo');
    final remaining = opened
        ? formatCountdown(message.expiresAt - DateTime.now().millisecondsSinceEpoch)
        : null;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.86;
    return InkWell(
      key: ValueKey(opened ? 'view-once-opened-${message.id}' : 'view-once-pill-${message.id}'),
      onTap: opened ? null : onOpen,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: Ark8Theme.surfaceAlt,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: opened ? Ark8Theme.line : Ark8Theme.phosphorDim, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: opened ? Ark8Theme.muted : Ark8Theme.phosphor, width: 1.4),
                ),
                child: Text(
                  opened ? '·' : '1',
                  style: Ark8Theme.mono.copyWith(
                    color: opened ? Ark8Theme.muted : Ark8Theme.phosphor,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                opened ? l10n.t('viewOnceOpened') : label,
                style: Ark8Theme.mono.copyWith(
                  color: opened ? Ark8Theme.muted : Ark8Theme.text,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  opened ? remaining! : l10n.t('tapToOpen'),
                  key: opened ? ValueKey('media-countdown-${message.id}') : null,
                  overflow: TextOverflow.ellipsis,
                  style: Ark8Theme.mono.copyWith(
                    color: opened ? Ark8Theme.phosphor : Ark8Theme.muted,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class VoiceNoteBubble extends StatelessWidget {
  const VoiceNoteBubble({
    super.key,
    required this.message,
    required this.onListen,
  });

  final ChatMessage message;
  final VoidCallback onListen;

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    final listened = message.consumedAt != null;
    final remaining = listened
        ? formatCountdown(message.expiresAt - DateTime.now().millisecondsSinceEpoch)
        : null;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.86;
    return InkWell(
      key: ValueKey('voice-note-${message.id}'),
      onTap: message.mediaB64 == null ? null : onListen,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: Ark8Theme.surfaceAlt,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Ark8Theme.line, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.play_arrow, color: Ark8Theme.phosphor, size: 20),
              const SizedBox(width: 6),
              Text(
                l10n.t('voiceNote'),
                style: Ark8Theme.mono.copyWith(color: Ark8Theme.text, fontWeight: FontWeight.w700, fontSize: 13),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  listened ? remaining! : l10n.t('tapToListen'),
                  key: listened ? ValueKey('media-countdown-${message.id}') : null,
                  overflow: TextOverflow.ellipsis,
                  style: Ark8Theme.mono.copyWith(
                    color: listened ? Ark8Theme.phosphor : Ark8Theme.muted,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-screen screenshot-protected viewer. Bytes stay in memory; video temp files are wiped on close.
class ViewOnceViewer extends StatefulWidget {
  const ViewOnceViewer({
    super.key,
    required this.kind,
    required this.bytes,
  });

  final String kind;
  final Uint8List bytes;

  @override
  State<ViewOnceViewer> createState() => _ViewOnceViewerState();
}

class _ViewOnceViewerState extends State<ViewOnceViewer> {
  final _io = MediaIo();
  VideoPlayerController? _video;
  File? _temp;

  @override
  void initState() {
    super.initState();
    if (widget.kind == 'video') {
      _openVideo();
    }
  }

  Future<void> _openVideo() async {
    try {
      final file = await _io.writePrivateTemp(widget.bytes, 'mp4');
      _temp = file;
      final controller = VideoPlayerController.file(file);
      await controller.initialize();
      await controller.play();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _video = controller);
    } catch (_) {}
  }

  @override
  void dispose() {
    _video?.dispose();
    final temp = _temp;
    if (temp != null) {
      _io.wipeTempFile(temp);
    }
    zeroBytes(widget.bytes);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(widget.kind == 'video' ? l10n.t('video') : l10n.t('photo')),
      ),
      body: Center(
        child: widget.kind == 'photo'
            ? Image.memory(widget.bytes, fit: BoxFit.contain, gaplessPlayback: true)
            : (_video != null && _video!.value.isInitialized)
                ? AspectRatio(
                    aspectRatio: _video!.value.aspectRatio == 0 ? 16 / 9 : _video!.value.aspectRatio,
                    child: VideoPlayer(_video!),
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.videocam, color: Ark8Theme.phosphor, size: 56),
                      const SizedBox(height: 12),
                      Text(
                        l10n.t('viewOnceHint'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Ark8Theme.muted),
                      ),
                    ],
                  ),
      ),
    );
  }
}

bool isCompactMediaKind(String kind) => isViewOnceKind(kind) || isVoiceNoteKind(kind);
