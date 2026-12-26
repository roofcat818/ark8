import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'crypto/crypto.dart';
import 'theme.dart';

/// Original ARK8 avatar: monogram, geometric icon, or a compact local image.
class Ark8Avatar extends StatelessWidget {
  const Ark8Avatar({
    super.key,
    required this.avatar,
    this.size = 40,
    this.glow = false,
  });

  final WinkAvatar avatar;
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    Widget child;
    if (avatar.kind == 'image' && avatar.imageB64 != null) {
      try {
        final bytes = b64ToBytes(avatar.imageB64!);
        child = ClipOval(
          child: Image.memory(
            bytes,
            width: size,
            height: size,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => _Monogram(glyph: avatar.glyph, size: size),
          ),
        );
      } catch (_) {
        child = _Monogram(glyph: avatar.glyph, size: size);
      }
    } else if (avatar.kind == 'icon') {
      child = CustomPaint(
        size: Size.square(size),
        painter: _AvatarIconPainter(icon: avatar.glyph),
      );
    } else {
      child = _Monogram(glyph: avatar.glyph, size: size);
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Ark8Theme.surfaceAlt,
        border: Border.all(color: glow ? Ark8Theme.phosphor : Ark8Theme.line, width: glow ? 1.6 : 1),
        boxShadow: glow
            ? [
                BoxShadow(
                  color: Ark8Theme.phosphor.withValues(alpha: 0.28),
                  blurRadius: 18,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _Monogram extends StatelessWidget {
  const _Monogram({required this.glyph, required this.size});
  final String glyph;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        glyph.toUpperCase(),
        style: Ark8Theme.mono.copyWith(
          color: Ark8Theme.phosphor,
          fontSize: size * 0.34,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.1,
        ),
      ),
    );
  }
}

class _AvatarIconPainter extends CustomPainter {
  _AvatarIconPainter({required this.icon});
  final String icon;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final stroke = Paint()
      ..color = Ark8Theme.phosphor
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.06
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = Ark8Theme.phosphor.withValues(alpha: 0.16);

    switch (icon) {
      case 'ark':
        final hull = Path()
          ..moveTo(size.width * 0.18, size.height * 0.58)
          ..quadraticBezierTo(size.width * 0.5, size.height * 0.86, size.width * 0.82, size.height * 0.58)
          ..lineTo(size.width * 0.72, size.height * 0.58)
          ..lineTo(size.width * 0.28, size.height * 0.58)
          ..close();
        canvas.drawPath(hull, fill);
        canvas.drawPath(hull, stroke);
        canvas.drawLine(Offset(c.dx, size.height * 0.22), Offset(c.dx, size.height * 0.58), stroke);
        canvas.drawLine(Offset(c.dx, size.height * 0.26), Offset(size.width * 0.68, size.height * 0.40), stroke);
      case 'eight':
        canvas.drawOval(Rect.fromCenter(center: Offset(c.dx, size.height * 0.36), width: size.width * 0.34, height: size.height * 0.28), stroke);
        canvas.drawOval(Rect.fromCenter(center: Offset(c.dx, size.height * 0.64), width: size.width * 0.40, height: size.height * 0.32), stroke);
      case 'phosphor':
        canvas.drawCircle(c, size.width * 0.16, fill);
        canvas.drawCircle(c, size.width * 0.16, stroke);
        for (var i = 0; i < 6; i++) {
          final a = i * math.pi / 3;
          canvas.drawLine(
            Offset(c.dx + math.cos(a) * size.width * 0.24, c.dy + math.sin(a) * size.width * 0.24),
            Offset(c.dx + math.cos(a) * size.width * 0.36, c.dy + math.sin(a) * size.width * 0.36),
            stroke,
          );
        }
      case 'pin':
        final diamond = Path()
          ..moveTo(c.dx, size.height * 0.18)
          ..lineTo(size.width * 0.78, c.dy)
          ..lineTo(c.dx, size.height * 0.82)
          ..lineTo(size.width * 0.22, c.dy)
          ..close();
        canvas.drawPath(diamond, fill);
        canvas.drawPath(diamond, stroke);
      case 'sanctuary':
        final arch = Path()
          ..moveTo(size.width * 0.24, size.height * 0.74)
          ..lineTo(size.width * 0.24, size.height * 0.46)
          ..quadraticBezierTo(c.dx, size.height * 0.16, size.width * 0.76, size.height * 0.46)
          ..lineTo(size.width * 0.76, size.height * 0.74);
        canvas.drawPath(arch, stroke);
        canvas.drawLine(Offset(size.width * 0.18, size.height * 0.74), Offset(size.width * 0.82, size.height * 0.74), stroke);
      default:
        canvas.drawCircle(Offset(size.width * 0.32, c.dy), size.width * 0.10, stroke);
        canvas.drawCircle(Offset(size.width * 0.68, c.dy), size.width * 0.10, stroke);
        canvas.drawLine(Offset(size.width * 0.42, c.dy), Offset(size.width * 0.58, c.dy), stroke);
    }
  }

  @override
  bool shouldRepaint(covariant _AvatarIconPainter oldDelegate) => oldDelegate.icon != icon;
}

WinkAvatar avatarFromBytes(Uint8List bytes, {required String fallbackGlyph}) {
  assertAvatarImage(bytes);
  return WinkAvatar(
    kind: 'image',
    glyph: fallbackGlyph,
    mime: avatarMimeForBytes(bytes),
    imageB64: bytesToB64(bytes),
  );
}
