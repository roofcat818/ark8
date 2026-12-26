import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import 'crypto/media.dart';
import 'crypto/retention.dart';
import 'l10n/ark8_l10n.dart';
import 'models.dart';
import 'services/media_io.dart';
import 'theme.dart';

class _AmberTimerPill extends StatelessWidget {
  const _AmberTimerPill({required this.label, this.pillKey});
  final String label;
  final Key? pillKey;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: pillKey,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Ark8Theme.amber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Ark8Theme.amber, width: 1),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontFamily: 'Roboto',
          color: Ark8Theme.amber,
          fontWeight: FontWeight.w700,
          fontSize: 11,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

/// Compact view-once row. Never paints a timeline thumbnail.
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
      borderRadius: BorderRadius.circular(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: Ark8Theme.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Ark8Theme.line, width: 1),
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
                  border: Border.all(color: opened ? Ark8Theme.muted : Ark8Theme.amber, width: 1.3),
                ),
                child: const Text(
                  '1',
                  style: TextStyle(
                    fontFamily: 'Roboto',
                    color: Ark8Theme.text,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                opened ? l10n.t('viewOnceOpened') : label,
                style: TextStyle(
                  fontFamily: 'Roboto',
                  color: opened ? Ark8Theme.muted : Ark8Theme.text,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              if (!opened) ...[
                const SizedBox(width: 6),
                const Icon(Icons.lock_outline, size: 13, color: Ark8Theme.muted),
                const SizedBox(width: 6),
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(color: Ark8Theme.amber, shape: BoxShape.circle),
                ),
              ] else ...[
                const SizedBox(width: 8),
                _AmberTimerPill(
                  label: remaining!,
                  pillKey: ValueKey('media-countdown-${message.id}'),
                ),
              ],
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
    final listened = message.consumedAt != null;
    final remaining = listened
        ? formatCountdown(message.expiresAt - DateTime.now().millisecondsSinceEpoch)
        : null;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.78;
    return InkWell(
      key: ValueKey('voice-note-${message.id}'),
      onTap: message.mediaB64 == null ? null : onListen,
      borderRadius: BorderRadius.circular(18),
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: 196, maxWidth: maxWidth),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
          decoration: BoxDecoration(
            color: Ark8Theme.surfaceAlt,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Ark8Theme.line, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Ark8Theme.surface,
                  border: Border.all(color: Ark8Theme.line),
                ),
                child: const Icon(Icons.play_arrow_rounded, color: Ark8Theme.text, size: 20),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 92,
                height: 22,
                child: CustomPaint(painter: _WaveformPainter(seed: message.id.hashCode)),
              ),
              const SizedBox(width: 8),
              Text(
                _formatDuration(message.durationMs ?? 14000),
                style: const TextStyle(
                  fontFamily: 'Roboto',
                  color: Ark8Theme.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (listened) ...[
                const SizedBox(width: 8),
                _AmberTimerPill(
                  label: remaining!,
                  pillKey: ValueKey('media-countdown-${message.id}'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({required this.seed});
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Ark8Theme.text.withValues(alpha: 0.82)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2;
    const bars = 16;
    final gap = size.width / bars;
    for (var i = 0; i < bars; i++) {
      final n = math.sin((seed % 97) * 0.17 + i * 0.73).abs();
      final h = 5 + n * (size.height - 6);
      final x = gap * i + gap / 2;
      canvas.drawLine(Offset(x, (size.height - h) / 2), Offset(x, (size.height + h) / 2), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) => oldDelegate.seed != seed;
}

String _formatDuration(int ms) {
  final total = (ms / 1000).round().clamp(1, 599);
  final m = total ~/ 60;
  final s = total % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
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
                      const Icon(Icons.videocam, color: Ark8Theme.amber, size: 56),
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
