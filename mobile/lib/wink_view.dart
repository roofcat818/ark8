import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'avatar_view.dart';
import 'crypto/wink.dart';
import 'l10n/ark8_l10n.dart';
import 'theme.dart';

class WinkBubble extends StatelessWidget {
  const WinkBubble({super.key, required this.winkId});
  final String winkId;

  @override
  Widget build(BuildContext context) {
    return Text(
      Ark8L10n.of(context).winkName(winkId).toUpperCase(),
      style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontSize: 12, letterSpacing: 1.2),
    );
  }
}

/// Full-screen procedural wink. Original canvas art only — no third-party assets.
class WinkOverlay extends StatefulWidget {
  const WinkOverlay({
    super.key,
    required this.winkId,
    required this.avatar,
    required this.onDone,
  });

  final String winkId;
  final WinkAvatar avatar;
  final VoidCallback onDone;

  @override
  State<WinkOverlay> createState() => _WinkOverlayState();
}

class _WinkOverlayState extends State<WinkOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  Duration get _duration {
    switch (widget.winkId) {
      case 'kiss':
        return const Duration(milliseconds: 2800);
      case 'water_balloon':
        return const Duration(milliseconds: 2600);
      case 'hug':
        return const Duration(milliseconds: 2700);
      default:
        return const Duration(milliseconds: 1600);
    }
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _duration)..forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          return LayoutBuilder(
            builder: (context, constraints) {
              final size = Size(constraints.maxWidth, constraints.maxHeight);
              return Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: _FullScreenWinkPainter(winkId: widget.winkId, t: t),
                    child: const SizedBox.expand(),
                  ),
                  _avatarLayer(size, t),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _avatarLayer(Size size, double t) {
    final pose = _avatarPose(widget.winkId, size, t);
    if (pose.opacity <= 0.01) return const SizedBox.shrink();
    return Positioned(
      left: pose.center.dx - pose.size / 2,
      top: pose.center.dy - pose.size / 2,
      child: Opacity(
        opacity: pose.opacity,
        child: Transform.scale(
          scale: pose.scale,
          child: Ark8Avatar(avatar: widget.avatar, size: pose.size, glow: true),
        ),
      ),
    );
  }
}

class _AvatarPose {
  const _AvatarPose({
    required this.center,
    required this.size,
    required this.scale,
    required this.opacity,
  });
  final Offset center;
  final double size;
  final double scale;
  final double opacity;
}

_AvatarPose _avatarPose(String winkId, Size size, double t) {
  final fade = t < 0.10 ? t / 0.10 : (t > 0.86 ? (1 - t) / 0.14 : 1.0);
  if (winkId == 'kiss' || winkId == 'hug') {
    final approach = Curves.easeOutCubic.transform((t / 0.38).clamp(0.0, 1.0));
    final settle = t > 0.72 ? (1 - ((t - 0.72) / 0.28).clamp(0.0, 1.0)) : 1.0;
    return _AvatarPose(
      center: Offset(size.width / 2, size.height * (0.78 - 0.22 * approach)),
      size: 92,
      scale: 0.62 + 0.58 * approach,
      opacity: fade * settle,
    );
  }
  if (winkId == 'water_balloon') {
    final appear = (t / 0.18).clamp(0.0, 1.0);
    return _AvatarPose(
      center: Offset(size.width / 2, size.height * 0.82),
      size: 72,
      scale: 0.85 + 0.1 * appear,
      opacity: fade * (t < 0.48 ? 1 : (1 - ((t - 0.48) / 0.18).clamp(0.0, 1.0))),
    );
  }
  return _AvatarPose(
    center: Offset(size.width / 2, size.height * 0.72),
    size: 64,
    scale: 1,
    opacity: fade * 0.9,
  );
}

class _FullScreenWinkPainter extends CustomPainter {
  _FullScreenWinkPainter({required this.winkId, required this.t});
  final String winkId;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final fade = t < 0.10 ? t / 0.10 : (t > 0.86 ? (1 - t) / 0.14 : 1.0);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Ark8Theme.obsidian.withValues(alpha: 0.62 * fade),
    );

    if (winkId == 'kiss') {
      _paintKiss(canvas, size, fade);
    } else if (winkId == 'water_balloon') {
      _paintWater(canvas, size, fade);
    } else if (winkId == 'hug') {
      _paintHug(canvas, size, fade);
    } else {
      _paintSpark(canvas, size, fade);
    }
  }

  void _paintKiss(Canvas canvas, Size size, double fade) {
    final pose = _avatarPose('kiss', size, t);
    final mouth = Offset(pose.center.dx + pose.size * 0.18, pose.center.dy + pose.size * 0.08);

    if (t > 0.22 && t < 0.62) {
      final handT = ((t - 0.22) / 0.28).clamp(0.0, 1.0);
      _paintHand(canvas, Offset.lerp(Offset(pose.center.dx + 70, pose.center.dy + 36), mouth, Curves.easeOut.transform(handT))!, fade);
    }

    if (t > 0.42 && t < 0.78) {
      final fly = Curves.easeInCubic.transform(((t - 0.42) / 0.30).clamp(0.0, 1.0));
      final start = mouth;
      final end = Offset(size.width / 2, size.height * 0.42);
      final pos = Offset.lerp(start, end, fly)!;
      final scale = 0.35 + 1.55 * fly;
      _paintKissMark(canvas, pos, 18 * scale, fade * (0.55 + 0.45 * fly), glow: false);
    }

    if (t >= 0.70) {
      final land = ((t - 0.70) / 0.16).clamp(0.0, 1.0);
      final glass = Offset(size.width / 2, size.height * 0.42);
      final squash = 1.0 + 0.18 * math.sin(land * math.pi);
      _paintKissMark(canvas, glass, 54 * squash, fade, glow: true);
      for (var i = 0; i < 4; i++) {
        canvas.drawCircle(
          glass,
          28 + land * (36 + i * 26),
          Paint()
            ..color = Ark8Theme.phosphor.withValues(alpha: (1 - land) * 0.38 * fade)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      }
    }
  }

  void _paintHand(Canvas canvas, Offset c, double fade) {
    final paint = Paint()
      ..color = Ark8Theme.phosphor.withValues(alpha: 0.88 * fade)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    final palm = RRect.fromRectAndRadius(
      Rect.fromCenter(center: c, width: 22, height: 16),
      const Radius.circular(6),
    );
    canvas.drawRRect(palm, paint);
    for (var i = 0; i < 4; i++) {
      final x = c.dx - 8 + i * 5.2;
      canvas.drawLine(Offset(x, c.dy - 7), Offset(x - 1, c.dy - 16), paint);
    }
    canvas.drawLine(Offset(c.dx - 12, c.dy + 2), Offset(c.dx - 20, c.dy - 4), paint);
  }

  void _paintKissMark(Canvas canvas, Offset c, double r, double fade, {required bool glow}) {
    if (glow) {
      canvas.drawCircle(
        c,
        r * 1.15,
        Paint()..color = Ark8Theme.phosphor.withValues(alpha: 0.16 * fade),
      );
    }
    final paint = Paint()
      ..color = Ark8Theme.phosphor.withValues(alpha: 0.94 * fade)
      ..style = PaintingStyle.stroke
      ..strokeWidth = glow ? 2.4 : 1.8
      ..strokeCap = StrokeCap.round;
    final left = Path()
      ..moveTo(c.dx - r * 0.92, c.dy)
      ..quadraticBezierTo(c.dx - r * 0.42, c.dy - r * 0.72, c.dx, c.dy - r * 0.08)
      ..quadraticBezierTo(c.dx - r * 0.38, c.dy + r * 0.55, c.dx - r * 0.92, c.dy);
    final right = Path()
      ..moveTo(c.dx + r * 0.92, c.dy)
      ..quadraticBezierTo(c.dx + r * 0.42, c.dy - r * 0.72, c.dx, c.dy - r * 0.08)
      ..quadraticBezierTo(c.dx + r * 0.38, c.dy + r * 0.55, c.dx + r * 0.92, c.dy);
    canvas.drawPath(left, paint);
    canvas.drawPath(right, paint);
    canvas.drawLine(Offset(c.dx - r * 0.18, c.dy + r * 0.08), Offset(c.dx + r * 0.18, c.dy + r * 0.08), paint);
  }

  void _paintWater(Canvas canvas, Size size, double fade) {
    final cx = size.width / 2;
    final impact = Offset(cx, size.height * 0.40);
    if (t < 0.48) {
      final u = Curves.easeIn.transform((t / 0.48).clamp(0.0, 1.0));
      final start = Offset(cx, size.height * 0.78);
      final control = Offset(cx + size.width * 0.08, size.height * 0.18);
      final pos = _quad(start, control, impact, u);
      final scale = 0.55 + 1.15 * u;
      _paintBalloon(canvas, pos, scale, fade);
    } else {
      final splash = ((t - 0.48) / 0.52).clamp(0.0, 1.0);
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = Ark8Theme.phosphor.withValues(alpha: (1 - splash) * 0.10 * fade),
      );
      canvas.drawCircle(
        impact,
        10 + splash * size.shortestSide * 0.72,
        Paint()
          ..color = Ark8Theme.phosphor.withValues(alpha: (1 - splash) * 0.55 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      canvas.drawCircle(
        impact,
        6 + splash * size.shortestSide * 0.42,
        Paint()
          ..color = Ark8Theme.phosphor.withValues(alpha: (1 - splash) * 0.28 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8,
      );
      final drop = Paint()..color = Ark8Theme.phosphor.withValues(alpha: 0.82 * fade);
      final trail = Paint()
        ..color = Ark8Theme.phosphor.withValues(alpha: 0.28 * fade)
        ..strokeWidth = 1.1;
      for (var i = 0; i < 28; i++) {
        final seed = i * 1.37;
        final dx = math.sin(seed) * size.width * 0.46 * math.min(1, splash * 1.4);
        final slide = splash * splash * (size.height * 0.55 + (i % 6) * 18);
        final x = impact.dx + dx;
        final y = impact.dy + slide;
        canvas.drawLine(Offset(x, y - 16 - (i % 4) * 4), Offset(x, y), trail);
        canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: 4.2, height: 7.5 + (i % 3)), drop);
      }
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, size.height * 0.90), width: 90 + 180 * splash, height: 12 + 10 * splash),
        Paint()
          ..color = Ark8Theme.phosphor.withValues(alpha: (1 - splash) * 0.32 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
  }

  void _paintBalloon(Canvas canvas, Offset c, double scale, double fade) {
    final fill = Paint()..color = Ark8Theme.phosphor.withValues(alpha: 0.16 * fade);
    final stroke = Paint()
      ..color = Ark8Theme.phosphor.withValues(alpha: 0.92 * fade)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final rect = Rect.fromCenter(center: c, width: 46 * scale, height: 58 * scale);
    canvas.drawOval(rect, fill);
    canvas.drawOval(rect, stroke);
    canvas.drawLine(Offset(c.dx, c.dy + 29 * scale), Offset(c.dx, c.dy + 48 * scale), stroke);
    canvas.drawCircle(Offset(c.dx - 8 * scale, c.dy - 10 * scale), 3.2 * scale, Paint()..color = Ark8Theme.phosphor.withValues(alpha: 0.35 * fade));
  }

  Offset _quad(Offset a, Offset b, Offset c, double t) {
    final u = 1 - t;
    return Offset(
      u * u * a.dx + 2 * u * t * b.dx + t * t * c.dx,
      u * u * a.dy + 2 * u * t * b.dy + t * t * c.dy,
    );
  }

  void _paintHug(Canvas canvas, Size size, double fade) {
    final wrap = Curves.easeInOutCubic.transform(((t - 0.22) / 0.50).clamp(0.0, 1.0));
    if (wrap <= 0) return;
    final arm = Paint()
      ..color = Ark8Theme.phosphor.withValues(alpha: 0.88 * fade)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    final glow = Paint()
      ..color = Ark8Theme.phosphor.withValues(alpha: 0.16 * fade * wrap)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22
      ..strokeCap = StrokeCap.round;

    final left = Path()
      ..moveTo(-20, size.height * 0.78)
      ..cubicTo(
        size.width * (0.02 + 0.10 * wrap),
        size.height * 0.62,
        size.width * (0.04 + 0.08 * wrap),
        size.height * 0.28,
        size.width * (0.18 + 0.16 * wrap),
        size.height * 0.16,
      );
    final right = Path()
      ..moveTo(size.width + 20, size.height * 0.78)
      ..cubicTo(
        size.width * (0.98 - 0.10 * wrap),
        size.height * 0.62,
        size.width * (0.96 - 0.08 * wrap),
        size.height * 0.28,
        size.width * (0.82 - 0.16 * wrap),
        size.height * 0.16,
      );
    canvas.drawPath(left, glow);
    canvas.drawPath(right, glow);
    canvas.drawPath(left, arm);
    canvas.drawPath(right, arm);

    final hand = Paint()
      ..color = Ark8Theme.phosphor.withValues(alpha: 0.9 * fade)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    _openHand(canvas, Offset(size.width * (0.18 + 0.16 * wrap), size.height * 0.16), 1, hand);
    _openHand(canvas, Offset(size.width * (0.82 - 0.16 * wrap), size.height * 0.16), -1, hand);

    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF7CFF9A).withValues(alpha: 0.05 * wrap * fade),
    );
  }

  void _openHand(Canvas canvas, Offset c, double dir, Paint paint) {
    canvas.drawOval(Rect.fromCenter(center: c, width: 18, height: 14), paint);
    for (var i = 0; i < 4; i++) {
      canvas.drawLine(
        Offset(c.dx + dir * 2, c.dy - 4 + i * 2.4),
        Offset(c.dx + dir * 14, c.dy - 10 + i * 3.2),
        paint,
      );
    }
  }

  void _paintSpark(Canvas canvas, Size size, double fade) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    for (var i = 0; i < 5; i++) {
      canvas.drawCircle(
        Offset(cx, cy),
        20 + t * (50 + i * 36),
        Paint()
          ..color = Ark8Theme.phosphor.withValues(alpha: (1 - t) * 0.4 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
    }
    final ray = Paint()
      ..color = Ark8Theme.phosphor.withValues(alpha: 0.8 * fade)
      ..strokeWidth = 1.2;
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + t * 0.8;
      canvas.drawLine(
        Offset(cx + math.cos(a) * 16, cy + math.sin(a) * 16),
        Offset(cx + math.cos(a) * (40 + 80 * t), cy + math.sin(a) * (40 + 80 * t)),
        ray,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FullScreenWinkPainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.winkId != winkId;
}
