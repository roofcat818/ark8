import 'package:material_ui/material_ui.dart';

import 'crypto/character.dart';
import 'theme.dart';

enum CharacterPose { idle, kiss, toss, hug, knock, highFive, shhh, wink, nudge }

/// Original procedural ARK8 cyber-humanoid. No bitmaps, no third-party art.
class Ark8Avatar extends StatelessWidget {
  const Ark8Avatar({
    super.key,
    required this.characterId,
    this.size = 40,
    this.glow = false,
    this.pose = CharacterPose.idle,
    this.circular = true,
  });

  final String characterId;
  final double size;
  final bool glow;
  final CharacterPose pose;
  final bool circular;

  @override
  Widget build(BuildContext context) {
    final id = resolveCharacterId(characterId, 'ARK8');
    final figure = CustomPaint(
      size: Size.square(size),
      painter: Ark8CharacterPainter(characterId: id, pose: pose),
    );
    if (!circular) {
      return SizedBox(width: size, height: size, child: figure);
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
      child: figure,
    );
  }
}

class Ark8CharacterPainter extends CustomPainter {
  Ark8CharacterPainter({required this.characterId, required this.pose});

  final String characterId;
  final CharacterPose pose;

  static const _obsidian = Color(0xFF0C100E);
  static const _plate = Color(0xFF151B18);
  static const _joint = Color(0xFF1C2420);

  @override
  void paint(Canvas canvas, Size size) {
    final spec = _specs[characterId] ?? _specs['ark8_char_1']!;
    final s = size.shortestSide;
    canvas.save();
    canvas.translate((size.width - s) / 2, (size.height - s) / 2);
    canvas.scale(s / 100, s / 100);

    final ink = Paint()
      ..color = spec.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.square
      ..strokeJoin = StrokeJoin.miter;
    final fill = Paint()..color = _plate;
    final body = Paint()..color = _obsidian;
    final glow = Paint()..color = spec.accent.withValues(alpha: 0.22);

    _drawChassis(canvas, spec, fill, body, ink);
    _drawNeck(canvas, spec, body, ink);
    _drawCranium(canvas, spec, fill, body, ink, glow);
    _drawVisor(canvas, spec, ink, glow);
    _drawArms(canvas, spec, ink, fill);
    canvas.restore();
  }

  void _drawChassis(Canvas canvas, _CharSpec spec, Paint fill, Paint body, Paint ink) {
    final torso = Path()
      ..moveTo(22, 96)
      ..lineTo(26, spec.shoulderY)
      ..lineTo(38, spec.shoulderY - 4)
      ..lineTo(62, spec.shoulderY - 4)
      ..lineTo(74, spec.shoulderY)
      ..lineTo(78, 96)
      ..close();
    canvas.drawPath(torso, fill);
    canvas.drawPath(torso, ink);
    canvas.drawRect(const Rect.fromLTWH(44, 74, 12, 10), body);
    canvas.drawRect(const Rect.fromLTWH(44, 74, 12, 10), ink);
    if (spec.feminine) {
      canvas.drawLine(const Offset(34, 80), const Offset(42, 88), ink);
      canvas.drawLine(const Offset(66, 80), const Offset(58, 88), ink);
    } else {
      canvas.drawRect(const Rect.fromLTWH(30, 78, 10, 8), ink);
      canvas.drawRect(const Rect.fromLTWH(60, 78, 10, 8), ink);
    }
    canvas.drawLine(Offset(28, spec.shoulderY + 2), Offset(36, spec.shoulderY + 2), ink);
    canvas.drawLine(Offset(64, spec.shoulderY + 2), Offset(72, spec.shoulderY + 2), ink);
  }

  void _drawNeck(Canvas canvas, _CharSpec spec, Paint body, Paint ink) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(45, 56, 10, spec.neckH), const Radius.circular(1)),
      body,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(45, 56, 10, spec.neckH), const Radius.circular(1)),
      ink,
    );
    canvas.drawLine(const Offset(47, 60), const Offset(53, 60), ink);
  }

  void _drawCranium(Canvas canvas, _CharSpec spec, Paint fill, Paint body, Paint ink, Paint glow) {
    final helm = RRect.fromRectAndRadius(
      Rect.fromCenter(center: const Offset(50, 38), width: spec.faceW, height: spec.faceH),
      const Radius.circular(3),
    );
    canvas.drawRRect(helm, fill);
    canvas.drawRRect(helm, ink);
    canvas.drawRect(Rect.fromLTWH(50 - spec.faceW / 2 + 3, 28, spec.faceW - 6, 16), body);

    switch (spec.crest) {
      case _Crest.fin:
        final fin = Path()
          ..moveTo(46, 20)
          ..lineTo(50, 10)
          ..lineTo(54, 20)
          ..close();
        canvas.drawPath(fin, glow);
        canvas.drawPath(fin, ink);
      case _Crest.ridge:
        canvas.drawRect(const Rect.fromLTWH(36, 16, 28, 5), fill);
        canvas.drawRect(const Rect.fromLTWH(36, 16, 28, 5), ink);
      case _Crest.twin:
        canvas.drawRect(const Rect.fromLTWH(32, 18, 6, 14), fill);
        canvas.drawRect(const Rect.fromLTWH(62, 18, 6, 14), fill);
        canvas.drawRect(const Rect.fromLTWH(32, 18, 6, 14), ink);
        canvas.drawRect(const Rect.fromLTWH(62, 18, 6, 14), ink);
      case _Crest.antenna:
        canvas.drawLine(const Offset(50, 20), const Offset(50, 10), ink);
        canvas.drawRect(const Rect.fromLTWH(47, 7, 6, 4), glow);
        canvas.drawRect(const Rect.fromLTWH(47, 7, 6, 4), ink);
      case _Crest.none:
        break;
    }
  }

  void _drawVisor(Canvas canvas, _CharSpec spec, Paint ink, Paint glow) {
    if (characterId == 'ark8_char_4') {
      final hex = Path()
        ..moveTo(38, 34)
        ..lineTo(62, 34)
        ..lineTo(66, 38.5)
        ..lineTo(62, 43)
        ..lineTo(38, 43)
        ..lineTo(34, 38.5)
        ..close();
      canvas.drawPath(hex, glow);
      canvas.drawPath(hex, ink);
    } else {
      final visor = RRect.fromRectAndRadius(const Rect.fromLTWH(35, 34, 30, 9), const Radius.circular(1.5));
      canvas.drawRRect(visor, glow);
      canvas.drawRRect(visor, ink);
    }
    final optic = Paint()
      ..color = spec.accent
      ..style = PaintingStyle.fill;
    canvas.drawRect(const Rect.fromLTWH(39, 37, 6, 3), optic);
    if (pose == CharacterPose.wink) {
      canvas.drawLine(const Offset(54, 38.5), const Offset(61, 38.5), ink);
    } else {
      canvas.drawRect(const Rect.fromLTWH(55, 37, 6, 3), optic);
    }
    if (pose == CharacterPose.shhh) {
      canvas.drawLine(const Offset(46, 50), const Offset(54, 50), ink);
    } else {
      canvas.drawLine(const Offset(45, 50), const Offset(55, 50), ink);
    }
  }

  void _drawArms(Canvas canvas, _CharSpec spec, Paint ink, Paint fill) {
    final limb = Paint()
      ..color = spec.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.square;
    final joint = Paint()..color = _joint;

    void articulated(Offset shoulder, Offset elbow, Offset wrist) {
      canvas.drawLine(shoulder, elbow, limb);
      canvas.drawLine(elbow, wrist, limb);
      canvas.drawCircle(shoulder, 2.4, joint);
      canvas.drawCircle(shoulder, 2.4, ink);
      canvas.drawCircle(elbow, 2.2, joint);
      canvas.drawCircle(elbow, 2.2, ink);
    }

    void hand(Offset wrist, {required bool open, required bool fist}) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: wrist, width: open ? 9 : 7, height: open ? 8 : 6), const Radius.circular(1)),
        fill,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: wrist, width: open ? 9 : 7, height: open ? 8 : 6), const Radius.circular(1)),
        ink,
      );
      if (open) {
        canvas.drawLine(Offset(wrist.dx - 3, wrist.dy - 5), Offset(wrist.dx - 3, wrist.dy - 9), limb);
        canvas.drawLine(Offset(wrist.dx, wrist.dy - 5), Offset(wrist.dx, wrist.dy - 10), limb);
        canvas.drawLine(Offset(wrist.dx + 3, wrist.dy - 5), Offset(wrist.dx + 3, wrist.dy - 9), limb);
      } else if (fist) {
        canvas.drawLine(Offset(wrist.dx - 2, wrist.dy - 3), Offset(wrist.dx + 2, wrist.dy - 3), limb);
      }
    }

    switch (pose) {
      case CharacterPose.idle:
      case CharacterPose.wink:
        articulated(const Offset(28, 76), const Offset(22, 86), const Offset(20, 94));
        articulated(const Offset(72, 76), const Offset(78, 86), const Offset(80, 94));
        hand(const Offset(20, 94), open: false, fist: false);
        hand(const Offset(80, 94), open: false, fist: false);
      case CharacterPose.kiss:
        articulated(const Offset(28, 76), const Offset(22, 86), const Offset(20, 94));
        articulated(const Offset(70, 74), const Offset(64, 62), const Offset(58, 50));
        hand(const Offset(20, 94), open: false, fist: false);
        hand(const Offset(58, 50), open: true, fist: false);
      case CharacterPose.toss:
        articulated(const Offset(28, 76), const Offset(22, 86), const Offset(20, 94));
        articulated(const Offset(70, 74), const Offset(80, 56), const Offset(86, 40));
        hand(const Offset(20, 94), open: false, fist: false);
        hand(const Offset(86, 40), open: true, fist: false);
      case CharacterPose.hug:
        articulated(const Offset(30, 74), const Offset(16, 64), const Offset(8, 56));
        articulated(const Offset(70, 74), const Offset(84, 64), const Offset(92, 56));
        hand(const Offset(8, 56), open: true, fist: false);
        hand(const Offset(92, 56), open: true, fist: false);
      case CharacterPose.knock:
        articulated(const Offset(28, 76), const Offset(32, 62), const Offset(36, 50));
        articulated(const Offset(72, 76), const Offset(68, 62), const Offset(64, 50));
        hand(const Offset(36, 50), open: false, fist: true);
        hand(const Offset(64, 50), open: false, fist: true);
      case CharacterPose.highFive:
        articulated(const Offset(28, 76), const Offset(22, 86), const Offset(20, 94));
        articulated(const Offset(70, 72), const Offset(76, 46), const Offset(80, 24));
        hand(const Offset(20, 94), open: false, fist: false);
        hand(const Offset(80, 24), open: true, fist: false);
      case CharacterPose.shhh:
        articulated(const Offset(28, 76), const Offset(22, 86), const Offset(20, 94));
        articulated(const Offset(70, 74), const Offset(62, 62), const Offset(54, 50));
        hand(const Offset(20, 94), open: false, fist: false);
        hand(const Offset(54, 50), open: false, fist: false);
        canvas.drawLine(const Offset(54, 46), const Offset(54, 40), limb);
      case CharacterPose.nudge:
        articulated(const Offset(28, 76), const Offset(18, 68), const Offset(14, 60));
        articulated(const Offset(72, 76), const Offset(82, 68), const Offset(86, 60));
        hand(const Offset(14, 60), open: false, fist: true);
        hand(const Offset(86, 60), open: false, fist: true);
    }
  }

  @override
  bool shouldRepaint(covariant Ark8CharacterPainter oldDelegate) =>
      oldDelegate.characterId != characterId || oldDelegate.pose != pose;
}

enum _Crest { none, fin, ridge, twin, antenna }

class _CharSpec {
  const _CharSpec({
    required this.accent,
    required this.crest,
    required this.feminine,
    required this.faceW,
    required this.faceH,
    required this.neckH,
    required this.shoulderY,
  });

  final Color accent;
  final _Crest crest;
  final bool feminine;
  final double faceW;
  final double faceH;
  final double neckH;
  final double shoulderY;
}

const _specs = <String, _CharSpec>{
  'ark8_char_1': _CharSpec(
    accent: Color(0xFF7CFF9A),
    crest: _Crest.ridge,
    feminine: false,
    faceW: 34,
    faceH: 36,
    neckH: 12,
    shoulderY: 70,
  ),
  'ark8_char_2': _CharSpec(
    accent: Color(0xFF5ED68A),
    crest: _Crest.none,
    feminine: false,
    faceW: 36,
    faceH: 34,
    neckH: 10,
    shoulderY: 72,
  ),
  'ark8_char_3': _CharSpec(
    accent: Color(0xFF9AFFB8),
    crest: _Crest.fin,
    feminine: false,
    faceW: 32,
    faceH: 38,
    neckH: 14,
    shoulderY: 72,
  ),
  'ark8_char_4': _CharSpec(
    accent: Color(0xFF6BCF8A),
    crest: _Crest.ridge,
    feminine: false,
    faceW: 34,
    faceH: 36,
    neckH: 12,
    shoulderY: 70,
  ),
  'ark8_char_5': _CharSpec(
    accent: Color(0xFF7CFF9A),
    crest: _Crest.twin,
    feminine: true,
    faceW: 32,
    faceH: 34,
    neckH: 11,
    shoulderY: 71,
  ),
  'ark8_char_6': _CharSpec(
    accent: Color(0xFF4FBF78),
    crest: _Crest.fin,
    feminine: true,
    faceW: 31,
    faceH: 36,
    neckH: 12,
    shoulderY: 72,
  ),
  'ark8_char_7': _CharSpec(
    accent: Color(0xFFB6FFC8),
    crest: _Crest.antenna,
    feminine: true,
    faceW: 32,
    faceH: 34,
    neckH: 12,
    shoulderY: 70,
  ),
  'ark8_char_8': _CharSpec(
    accent: Color(0xFF8AE8A4),
    crest: _Crest.twin,
    feminine: true,
    faceW: 32,
    faceH: 35,
    neckH: 11,
    shoulderY: 71,
  ),
};
