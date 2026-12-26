import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'avatar_view.dart';
import 'crypto/sticker.dart';
import 'theme.dart';

class Ark8Sticker extends StatelessWidget {
  const Ark8Sticker({super.key, required this.stickerId, this.size = 88});
  final String stickerId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final characterId = robotStickerCharacterId(stickerId);
    final react = robotStickerReact(stickerId);
    if (characterId != null && react != null) {
      return SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Ark8Avatar(characterId: characterId, size: size * 0.78, circular: false, glow: true),
            Positioned(
              right: 0,
              bottom: 0,
              child: _ReactionBadge(react: react, size: size * 0.38),
            ),
          ],
        ),
      );
    }
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _StickerPainter(stickerId)),
    );
  }
}

class _ReactionBadge extends StatelessWidget {
  const _ReactionBadge({required this.react, required this.size});
  final String react;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _BadgePainter(react)),
    );
  }
}

class _BadgePainter extends CustomPainter {
  _BadgePainter(this.react);
  final String react;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide * 0.48;
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF141820));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Ark8Theme.amber,
    );
    final ink = Paint()
      ..color = Ark8Theme.amber
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    switch (react) {
      case 'lol':
        canvas.drawArc(Rect.fromCenter(center: c.translate(0, 1), width: r, height: r * 0.7), 0.2, math.pi - 0.4, false, ink);
        break;
      case 'love':
        canvas.drawCircle(c.translate(-r * 0.18, -r * 0.06), r * 0.18, Paint()..color = const Color(0xFFE11D48));
        canvas.drawCircle(c.translate(r * 0.18, -r * 0.06), r * 0.18, Paint()..color = const Color(0xFFE11D48));
        canvas.drawPath(
          Path()
            ..moveTo(c.dx - r * 0.34, c.dy)
            ..lineTo(c.dx, c.dy + r * 0.38)
            ..lineTo(c.dx + r * 0.34, c.dy)
            ..close(),
          Paint()..color = const Color(0xFFE11D48),
        );
        break;
      case 'shock':
        canvas.drawCircle(c, r * 0.22, ink);
        break;
      case 'cool':
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: r * 1.1, height: r * 0.32), const Radius.circular(2)), ink);
        break;
      case 'gg':
        final tp = TextPainter(
          text: const TextSpan(text: 'GG', style: TextStyle(color: Color(0xFFE2A23B), fontSize: 9, fontWeight: FontWeight.w800)),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(c.dx - tp.width / 2, c.dy - tp.height / 2));
        break;
      case 'sleepy':
        canvas.drawLine(c.translate(-r * 0.28, 0), c.translate(-r * 0.08, 0), ink);
        canvas.drawLine(c.translate(r * 0.08, 0), c.translate(r * 0.28, 0), ink);
        break;
      case 'wave':
        canvas.drawArc(Rect.fromCenter(center: c, width: r, height: r), -0.8, 1.8, false, ink);
        break;
      default:
        canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy + r * 0.32)
            ..quadraticBezierTo(c.dx - r * 0.28, c.dy, c.dx, c.dy - r * 0.34)
            ..quadraticBezierTo(c.dx + r * 0.28, c.dy, c.dx, c.dy + r * 0.32),
          Paint()..color = const Color(0xFFFF7A18),
        );
    }
  }

  @override
  bool shouldRepaint(covariant _BadgePainter oldDelegate) => oldDelegate.react != react;
}

class _StickerPainter extends CustomPainter {
  _StickerPainter(this.id);
  final String id;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide * 0.42;
    if (id.startsWith('retro_') || id.startsWith('daily_')) {
      _paintGlossBadge(canvas, size, c, r, retro: id.startsWith('retro_'));
      return;
    }
    final stroke = Paint()
      ..color = Ark8Theme.amber
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(16)),
      Paint()..color = Ark8Theme.surfaceAlt,
    );
    canvas.drawCircle(c, r * 0.7, stroke);
  }

  void _paintGlossBadge(Canvas canvas, Size size, Offset c, double r, {required bool retro}) {
    final fill = retro
        ? const [Color(0xFFFFF4B0), Color(0xFFFFD24A), Color(0xFFE2A23B)]
        : const [Color(0xFF2A3140), Color(0xFF1A1F29), Color(0xFF141820)];
    canvas.drawRRect(
      RRect.fromRectAndRadius((Offset.zero & size).deflate(2), const Radius.circular(18)),
      Paint()
        ..shader = RadialGradient(center: const Alignment(-0.3, -0.4), colors: fill).createShader(Offset.zero & size),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius((Offset.zero & size).deflate(2), const Radius.circular(18)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = retro ? Color(0xFF8A6A2A) : Ark8Theme.amber.withValues(alpha: 0.7),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(c.dx - r * 0.25, c.dy - r * 0.42), width: r * 0.7, height: r * 0.28),
      Paint()..color = const Color(0x55FFFFFF),
    );
    final ink = Paint()
      ..color = retro ? Color(0xFF1A1408) : Ark8Theme.amber
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round;
    final eye = Paint()..color = retro ? const Color(0xFF1A1408) : Ark8Theme.text;
    canvas.drawCircle(Offset(c.dx - r * 0.28, c.dy - r * 0.12), r * 0.08, eye);
    canvas.drawCircle(Offset(c.dx + r * 0.28, c.dy - r * 0.12), r * 0.08, eye);

    if (id.contains('grin') || id.contains('lol') || id.contains('smile') || id.contains('yes')) {
      canvas.drawArc(Rect.fromCenter(center: Offset(c.dx, c.dy + r * 0.12), width: r * 0.8, height: r * 0.5), 0.2, math.pi - 0.4, false, ink);
    } else if (id.contains('sad') || id.contains('cry') || id.contains('no')) {
      canvas.drawArc(Rect.fromCenter(center: Offset(c.dx, c.dy + r * 0.38), width: r * 0.7, height: r * 0.4), math.pi + 0.2, math.pi - 0.4, false, ink);
    } else if (id.contains('heart') || id.contains('love')) {
      canvas.drawCircle(Offset(c.dx - r * 0.12, c.dy + r * 0.16), r * 0.16, Paint()..color = const Color(0xFFE11D48));
      canvas.drawCircle(Offset(c.dx + r * 0.12, c.dy + r * 0.16), r * 0.16, Paint()..color = const Color(0xFFE11D48));
    } else if (id.contains('angry')) {
      canvas.drawLine(Offset(c.dx - r * 0.22, c.dy + r * 0.28), Offset(c.dx + r * 0.22, c.dy + r * 0.22), ink);
    } else if (id.contains('sleep')) {
      canvas.drawLine(Offset(c.dx - r * 0.34, c.dy - r * 0.12), Offset(c.dx - r * 0.16, c.dy - r * 0.12), ink);
      canvas.drawLine(Offset(c.dx + r * 0.16, c.dy - r * 0.12), Offset(c.dx + r * 0.34, c.dy - r * 0.12), ink);
    } else if (id.contains('wink') || id.contains('cool')) {
      canvas.drawLine(Offset(c.dx - r * 0.38, c.dy - r * 0.12), Offset(c.dx - r * 0.16, c.dy - r * 0.12), ink);
    } else if (id.contains('kiss')) {
      canvas.drawOval(Rect.fromCenter(center: Offset(c.dx, c.dy + r * 0.22), width: r * 0.28, height: r * 0.16), Paint()..color = const Color(0xFFE11D48));
    } else if (id.contains('tongue')) {
      canvas.drawOval(Rect.fromCenter(center: Offset(c.dx + r * 0.06, c.dy + r * 0.34), width: r * 0.22, height: r * 0.28), Paint()..color = const Color(0xFFE06C75));
    } else if (id.contains('fire')) {
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy + r * 0.4)
          ..quadraticBezierTo(c.dx - r * 0.3, c.dy, c.dx, c.dy - r * 0.35)
          ..quadraticBezierTo(c.dx + r * 0.3, c.dy, c.dx, c.dy + r * 0.4),
        Paint()..color = const Color(0xFFFF7A18),
      );
    } else if (id.contains('party') || id.contains('gg') || id.contains('ok') || id.contains('wave') || id.contains('think') || id.contains('shock')) {
      canvas.drawCircle(c.translate(0, r * 0.22), r * 0.12, ink);
    } else {
      canvas.drawArc(Rect.fromCenter(center: Offset(c.dx, c.dy + r * 0.12), width: r * 0.7, height: r * 0.4), 0.2, math.pi - 0.4, false, ink);
    }
  }

  @override
  bool shouldRepaint(covariant _StickerPainter oldDelegate) => oldDelegate.id != id;
}
