import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Original glossy MSN-era emoticons. Codes only — no Microsoft artwork.
const msnClassicCodes = <String>[
  ':)',
  ':D',
  ';)',
  ':P',
  ':(',
  ":'(",
  '(H)',
  '(6)',
  '(A)',
  '(L)',
  '(K)',
  ':@',
  ':S',
  '|-)',
];

const _msnAliases = <String, String>{
  ':-)': ':)',
  ':-D': ':D',
  ';-)': ';)',
  ':-P': ':P',
  ':-p': ':P',
  ':p': ':P',
  ':-(': ':(',
  ":'-(": ":'(",
  '(h)': '(H)',
  '(a)': '(A)',
  '(l)': '(L)',
  '(k)': '(K)',
  ':-@': ':@',
  ':-S': ':S',
  ':-s': ':S',
  ':s': ':S',
  '|-D': '|-)',
};

String? canonicalMsnCode(String raw) {
  if (msnClassicCodes.contains(raw)) return raw;
  return _msnAliases[raw];
}

List<InlineSpan> msnAwareSpans(String body, {TextStyle? style, double size = 20}) {
  final codes = [...msnClassicCodes, ..._msnAliases.keys]..sort((a, b) => b.length.compareTo(a.length));
  final spans = <InlineSpan>[];
  var i = 0;
  while (i < body.length) {
    String? hit;
    for (final code in codes) {
      if (body.startsWith(code, i)) {
        hit = code;
        break;
      }
    }
    if (hit != null) {
      final canonical = canonicalMsnCode(hit)!;
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 1),
          child: MsnEmoticon(code: canonical, size: size),
        ),
      ));
      i += hit.length;
      continue;
    }
    spans.add(TextSpan(text: body[i], style: style));
    i += 1;
  }
  return spans;
}

class MsnEmoticon extends StatelessWidget {
  const MsnEmoticon({super.key, required this.code, this.size = 28});
  final String code;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _MsnPainter(canonicalMsnCode(code) ?? code)),
    );
  }
}

class _MsnPainter extends CustomPainter {
  _MsnPainter(this.code);
  final String code;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide * 0.46;
    if (code == '(H)' || code == '(A)') {
      _paintDevilOrAngel(canvas, c, r, angel: code == '(A)');
      return;
    }
    if (code == '(L)' || code == '(K)') {
      _paintHeartOrKiss(canvas, c, r, kiss: code == '(K)');
      return;
    }
    if (code == '(6)') {
      _paintDevilOrAngel(canvas, c, r, angel: false);
      return;
    }

    final face = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c.translate(0.6, 1.1),
      r,
      Paint()..color = const Color(0x66000000),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.42),
          colors: [Color(0xFFFFF4B0), Color(0xFFFFD24A), Color(0xFFE2A23B)],
        ).createShader(face),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = const Color(0xFF8A6A2A),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(c.dx - r * 0.28, c.dy - r * 0.38), width: r * 0.55, height: r * 0.28),
      Paint()..color = const Color(0x88FFFFFF),
    );

    final eye = Paint()..color = const Color(0xFF1A1408);
    final left = Offset(c.dx - r * 0.32, c.dy - r * 0.12);
    final right = Offset(c.dx + r * 0.32, c.dy - r * 0.12);
    if (code == ';)') {
      canvas.drawLine(left.translate(-r * 0.12, 0), left.translate(r * 0.14, 0), eye..strokeWidth = 1.6..strokeCap = StrokeCap.round);
      canvas.drawCircle(right, r * 0.09, eye);
    } else if (code == '|-)') {
      canvas.drawLine(left.translate(-r * 0.1, 0), left.translate(r * 0.12, 0), eye..strokeWidth = 1.5);
      canvas.drawLine(right.translate(-r * 0.1, 0), right.translate(r * 0.12, 0), eye);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(c.dx, c.dy - r * 0.12), width: r * 1.15, height: r * 0.28), const Radius.circular(2)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = const Color(0xFF1A1408),
      );
    } else if (code == ':@') {
      canvas.drawCircle(left, r * 0.1, eye);
      canvas.drawCircle(right, r * 0.1, eye);
      canvas.drawLine(left.translate(-r * 0.16, -r * 0.16), left.translate(r * 0.12, -r * 0.04), eye..strokeWidth = 1.4);
      canvas.drawLine(right.translate(r * 0.16, -r * 0.16), right.translate(-r * 0.12, -r * 0.04), eye);
    } else {
      canvas.drawCircle(left, r * 0.09, eye);
      canvas.drawCircle(right, r * 0.09, eye);
    }

    final mouth = Paint()
      ..color = const Color(0xFF1A1408)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    if (code == ':D') {
      final grin = Path()
        ..moveTo(c.dx - r * 0.38, c.dy + r * 0.18)
        ..quadraticBezierTo(c.dx, c.dy + r * 0.62, c.dx + r * 0.38, c.dy + r * 0.18);
      canvas.drawPath(grin, mouth);
      canvas.drawPath(
        Path()
          ..moveTo(c.dx - r * 0.30, c.dy + r * 0.22)
          ..quadraticBezierTo(c.dx, c.dy + r * 0.50, c.dx + r * 0.30, c.dy + r * 0.22)
          ..close(),
        Paint()..color = const Color(0xFFFFF8E8),
      );
    } else if (code == ':P') {
      canvas.drawArc(Rect.fromCenter(center: Offset(c.dx, c.dy + r * 0.16), width: r * 0.7, height: r * 0.42), 0.15, math.pi - 0.3, false, mouth);
      canvas.drawOval(
        Rect.fromCenter(center: Offset(c.dx + r * 0.08, c.dy + r * 0.42), width: r * 0.28, height: r * 0.34),
        Paint()..color = const Color(0xFFE06C75),
      );
    } else if (code == ':(' || code == ":'(") {
      canvas.drawArc(Rect.fromCenter(center: Offset(c.dx, c.dy + r * 0.42), width: r * 0.7, height: r * 0.42), math.pi + 0.2, math.pi - 0.4, false, mouth);
      if (code == ":'(") {
        canvas.drawOval(
          Rect.fromCenter(center: Offset(c.dx - r * 0.34, c.dy + r * 0.18), width: r * 0.16, height: r * 0.28),
          Paint()..color = const Color(0xFF7DD3FC),
        );
      }
    } else if (code == ':@') {
      canvas.drawOval(Rect.fromCenter(center: Offset(c.dx, c.dy + r * 0.32), width: r * 0.42, height: r * 0.28), Paint()..color = const Color(0xFF9F1239));
    } else if (code == ':S') {
      final squiggle = Path()
        ..moveTo(c.dx - r * 0.28, c.dy + r * 0.28)
        ..quadraticBezierTo(c.dx - r * 0.08, c.dy + r * 0.12, c.dx + r * 0.04, c.dy + r * 0.30)
        ..quadraticBezierTo(c.dx + r * 0.18, c.dy + r * 0.46, c.dx + r * 0.30, c.dy + r * 0.26);
      canvas.drawPath(squiggle, mouth);
    } else {
      canvas.drawArc(Rect.fromCenter(center: Offset(c.dx, c.dy + r * 0.10), width: r * 0.72, height: r * 0.48), 0.2, math.pi - 0.4, false, mouth);
    }
  }

  void _paintDevilOrAngel(Canvas canvas, Offset c, double r, {required bool angel}) {
    canvas.drawCircle(
      c,
      r * 0.92,
      Paint()
        ..shader = RadialGradient(
          colors: angel ? const [Color(0xFFFFF7D6), Color(0xFFE2A23B)] : const [Color(0xFFFF8A6A), Color(0xFFB42318)],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    if (angel) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(c.dx, c.dy - r * 0.95), width: r * 1.15, height: r * 0.28),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFFF3F5F8),
      );
    } else {
      final horn = Paint()..color = const Color(0xFF7F1D1D);
      canvas.drawPath(Path()..moveTo(c.dx - r * 0.55, c.dy - r * 0.45)..lineTo(c.dx - r * 0.78, c.dy - r * 1.05)..lineTo(c.dx - r * 0.22, c.dy - r * 0.62)..close(), horn);
      canvas.drawPath(Path()..moveTo(c.dx + r * 0.55, c.dy - r * 0.45)..lineTo(c.dx + r * 0.78, c.dy - r * 1.05)..lineTo(c.dx + r * 0.22, c.dy - r * 0.62)..close(), horn);
    }
    canvas.drawCircle(Offset(c.dx - r * 0.28, c.dy - r * 0.08), r * 0.08, Paint()..color = const Color(0xFF1A1408));
    canvas.drawCircle(Offset(c.dx + r * 0.28, c.dy - r * 0.08), r * 0.08, Paint()..color = const Color(0xFF1A1408));
    canvas.drawArc(
      Rect.fromCenter(center: Offset(c.dx, c.dy + r * 0.18), width: r * 0.6, height: r * 0.36),
      0.2,
      math.pi - 0.4,
      false,
      Paint()
        ..color = const Color(0xFF1A1408)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  void _paintHeartOrKiss(Canvas canvas, Offset c, double r, {required bool kiss}) {
    final color = kiss ? const Color(0xFFE11D48) : const Color(0xFFE11D48);
    final path = Path()
      ..moveTo(c.dx, c.dy + r * 0.72)
      ..cubicTo(c.dx - r * 1.15, c.dy + r * 0.05, c.dx - r * 0.55, c.dy - r * 0.85, c.dx, c.dy - r * 0.22)
      ..cubicTo(c.dx + r * 0.55, c.dy - r * 0.85, c.dx + r * 1.15, c.dy + r * 0.05, c.dx, c.dy + r * 0.72);
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFF9F1239),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(c.dx - r * 0.22, c.dy - r * 0.18), width: r * 0.28, height: r * 0.16),
      Paint()..color = const Color(0x66FFFFFF),
    );
    if (kiss) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(c.dx + r * 0.42, c.dy + r * 0.08), width: r * 0.34, height: r * 0.18),
        Paint()..color = const Color(0xFFFF8AA0),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MsnPainter oldDelegate) => oldDelegate.code != code;
}
