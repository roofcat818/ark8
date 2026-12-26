import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'crypto/wink.dart';
import 'theme.dart';

class WinkBubble extends StatelessWidget {
  const WinkBubble({super.key, required this.winkId});
  final String winkId;

  @override
  Widget build(BuildContext context) {
    return Text(
      winkLabel(winkId).toUpperCase(),
      style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontSize: 12, letterSpacing: 1.2),
    );
  }
}

/// Full-screen procedural wink. Original canvas art only — no third-party assets.
class WinkOverlay extends StatefulWidget {
  const WinkOverlay({super.key, required this.winkId, required this.onDone});
  final String winkId;
  final VoidCallback onDone;

  @override
  State<WinkOverlay> createState() => _WinkOverlayState();
}

class _WinkOverlayState extends State<WinkOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
      ..forward().whenComplete(widget.onDone);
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
          return CustomPaint(
            painter: _FullScreenWinkPainter(winkId: widget.winkId, t: _controller.value),
            child: const SizedBox.expand(),
          );
        },
      ),
    );
  }
}

class _FullScreenWinkPainter extends CustomPainter {
  _FullScreenWinkPainter({required this.winkId, required this.t});
  final String winkId;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final fade = t < 0.12 ? t / 0.12 : (t > 0.82 ? (1 - t) / 0.18 : 1.0);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Ark8Theme.obsidian.withValues(alpha: 0.55 * fade),
    );

    if (winkId == 'kiss') {
      _paintKiss(canvas, size, fade);
    } else if (winkId == 'water_balloon') {
      _paintWater(canvas, size, fade);
    } else {
      _paintSpark(canvas, size, fade);
    }
  }

  void _paintKiss(Canvas canvas, Size size, double fade) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final approach = Curves.easeOutCubic.transform(t.clamp(0, 0.55) / 0.55);
    final leftX = cx - size.width * 0.42 + size.width * 0.28 * approach;
    final rightX = cx + size.width * 0.42 - size.width * 0.28 * approach;
    final lip = Paint()
      ..color = Ark8Theme.phosphor.withValues(alpha: 0.92 * fade)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    _lip(canvas, Offset(leftX, cy), 1, lip);
    _lip(canvas, Offset(rightX, cy), -1, lip);

    if (t > 0.5) {
      final pulse = (t - 0.5) / 0.5;
      for (var i = 0; i < 4; i++) {
        final r = 18.0 + pulse * (40 + i * 28);
        canvas.drawCircle(
          Offset(cx, cy),
          r,
          Paint()
            ..color = Ark8Theme.phosphor.withValues(alpha: (1 - pulse) * 0.45 * fade)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      }
    }
  }

  void _lip(Canvas canvas, Offset c, double dir, Paint paint) {
    final path = Path()
      ..moveTo(c.dx - 28 * dir, c.dy)
      ..quadraticBezierTo(c.dx, c.dy - 22, c.dx + 28 * dir, c.dy)
      ..quadraticBezierTo(c.dx, c.dy + 16, c.dx - 28 * dir, c.dy);
    canvas.drawPath(path, paint);
  }

  void _paintWater(Canvas canvas, Size size, double fade) {
    final cx = size.width / 2;
    final rise = Curves.easeOut.transform(t.clamp(0, 0.45) / 0.45);
    final balloonY = size.height * 0.78 - size.height * 0.42 * rise;
    if (t < 0.5) {
      final balloon = Paint()..color = Ark8Theme.phosphor.withValues(alpha: 0.18 * fade);
      final stroke = Paint()
        ..color = Ark8Theme.phosphor.withValues(alpha: 0.9 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      canvas.drawOval(Rect.fromCenter(center: Offset(cx, balloonY), width: 54, height: 68), balloon);
      canvas.drawOval(Rect.fromCenter(center: Offset(cx, balloonY), width: 54, height: 68), stroke);
      canvas.drawLine(Offset(cx, balloonY + 34), Offset(cx, balloonY + 58), stroke);
    } else {
      final splash = (t - 0.5) / 0.5;
      final origin = Offset(cx, size.height * 0.38);
      canvas.drawCircle(
        origin,
        12 + 90 * splash,
        Paint()
          ..color = Ark8Theme.phosphor.withValues(alpha: (1 - splash) * 0.5 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      final drop = Paint()..color = Ark8Theme.phosphor.withValues(alpha: 0.85 * fade);
      for (var i = 0; i < 18; i++) {
        final seed = i * 1.7;
        final dx = math.sin(seed) * size.width * 0.38 * splash;
        final dy = -40 * splash + 220 * splash * splash + (i % 5) * 8;
        canvas.drawCircle(Offset(origin.dx + dx, origin.dy + dy), 2.2 + (i % 3), drop);
      }
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, size.height * 0.82), width: 80 + 160 * splash, height: 10 + 8 * splash),
        Paint()
          ..color = Ark8Theme.phosphor.withValues(alpha: (1 - splash) * 0.35 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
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
