import 'package:material_ui/material_ui.dart';

import 'crypto/character.dart';
import 'theme.dart';

enum CharacterPose { idle, kiss, toss, hug, knock, highFive, shhh, wink, nudge }

/// Original procedural ARK8 character. No bitmaps, no third-party art.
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
      ..strokeWidth = 2.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = spec.accent.withValues(alpha: 0.16);
    final skin = Paint()..color = const Color(0xFF1A221C);
    final hair = Paint()..color = spec.hair;

    _drawShoulders(canvas, spec, fill, ink);
    _drawNeck(canvas, spec, skin, ink);
    _drawHairBack(canvas, spec, hair, ink);
    canvas.drawOval(Rect.fromCenter(center: const Offset(50, 40), width: spec.faceW, height: spec.faceH), skin);
    canvas.drawOval(Rect.fromCenter(center: const Offset(50, 40), width: spec.faceW, height: spec.faceH), ink);
    _drawHairFront(canvas, spec, hair, ink);
    _drawFace(canvas, spec, ink, pose);
    _drawAccessory(canvas, spec, ink, fill);
    _drawArms(canvas, spec, ink, fill);
    canvas.restore();
  }

  void _drawShoulders(Canvas canvas, _CharSpec spec, Paint fill, Paint ink) {
    final path = Path()
      ..moveTo(18, 96)
      ..quadraticBezierTo(22, spec.shoulderY, 38, spec.shoulderY - 2)
      ..lineTo(62, spec.shoulderY - 2)
      ..quadraticBezierTo(78, spec.shoulderY, 82, 96)
      ..close();
    canvas.drawPath(path, fill);
    canvas.drawPath(path, ink);
    if (spec.collar == _Collar.high) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(40, 62, 20, 14), const Radius.circular(2)),
        ink,
      );
    } else if (spec.collar == _Collar.scarf) {
      final scarf = Path()
        ..moveTo(34, 66)
        ..quadraticBezierTo(50, 78, 66, 66)
        ..quadraticBezierTo(50, 72, 34, 66);
      canvas.drawPath(scarf, ink);
    } else if (spec.collar == _Collar.open) {
      canvas.drawLine(const Offset(42, 64), const Offset(50, 78), ink);
      canvas.drawLine(const Offset(58, 64), const Offset(50, 78), ink);
    }
  }

  void _drawNeck(Canvas canvas, _CharSpec spec, Paint skin, Paint ink) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(44, 54, 12, spec.neckH), const Radius.circular(3)),
      skin,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(44, 54, 12, spec.neckH), const Radius.circular(3)),
      ink,
    );
  }

  void _drawHairBack(Canvas canvas, _CharSpec spec, Paint hair, Paint ink) {
    switch (spec.hairStyle) {
      case _Hair.hood:
        final hood = Path()
          ..moveTo(24, 48)
          ..quadraticBezierTo(22, 16, 50, 12)
          ..quadraticBezierTo(78, 16, 76, 48)
          ..quadraticBezierTo(70, 30, 50, 28)
          ..quadraticBezierTo(30, 30, 24, 48);
        canvas.drawPath(hood, hair);
        canvas.drawPath(hood, ink);
      case _Hair.long:
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(28, 22, 44, 52), const Radius.circular(18)),
          hair,
        );
      case _Hair.pony:
        canvas.drawOval(const Rect.fromLTWH(62, 28, 16, 28), hair);
        canvas.drawOval(const Rect.fromLTWH(62, 28, 16, 28), ink);
      case _Hair.wave:
        canvas.drawOval(const Rect.fromLTWH(26, 24, 18, 36), hair);
        canvas.drawOval(const Rect.fromLTWH(56, 24, 18, 36), hair);
      default:
        break;
    }
  }

  void _drawHairFront(Canvas canvas, _CharSpec spec, Paint hair, Paint ink) {
    switch (spec.hairStyle) {
      case _Hair.crop:
        final crop = Path()
          ..moveTo(32, 36)
          ..quadraticBezierTo(34, 18, 50, 16)
          ..quadraticBezierTo(68, 18, 68, 34)
          ..lineTo(64, 30)
          ..quadraticBezierTo(50, 24, 36, 30)
          ..close();
        canvas.drawPath(crop, hair);
        canvas.drawPath(crop, ink);
      case _Hair.hood:
        break;
      case _Hair.sweep:
        final sweep = Path()
          ..moveTo(30, 38)
          ..quadraticBezierTo(28, 16, 54, 14)
          ..quadraticBezierTo(74, 18, 70, 36)
          ..quadraticBezierTo(58, 22, 40, 28)
          ..close();
        canvas.drawPath(sweep, hair);
        canvas.drawPath(sweep, ink);
      case _Hair.undercut:
        canvas.drawRect(const Rect.fromLTWH(34, 18, 32, 12), hair);
        canvas.drawLine(const Offset(34, 30), const Offset(66, 30), ink);
        canvas.drawLine(const Offset(32, 34), const Offset(32, 46), ink);
        canvas.drawLine(const Offset(68, 34), const Offset(68, 46), ink);
      case _Hair.bob:
        final bob = Path()
          ..moveTo(30, 42)
          ..quadraticBezierTo(28, 18, 50, 16)
          ..quadraticBezierTo(72, 18, 70, 42)
          ..lineTo(66, 48)
          ..quadraticBezierTo(50, 28, 34, 48)
          ..close();
        canvas.drawPath(bob, hair);
        canvas.drawPath(bob, ink);
      case _Hair.long:
        final bangs = Path()
          ..moveTo(32, 36)
          ..quadraticBezierTo(50, 18, 68, 36)
          ..quadraticBezierTo(50, 28, 32, 36);
        canvas.drawPath(bangs, hair);
        canvas.drawPath(bangs, ink);
      case _Hair.pony:
        final top = Path()
          ..moveTo(32, 36)
          ..quadraticBezierTo(36, 16, 52, 16)
          ..quadraticBezierTo(70, 18, 68, 34)
          ..quadraticBezierTo(50, 24, 32, 36);
        canvas.drawPath(top, hair);
        canvas.drawPath(top, ink);
      case _Hair.wave:
        final wave = Path()
          ..moveTo(30, 40)
          ..quadraticBezierTo(34, 16, 50, 15)
          ..quadraticBezierTo(68, 16, 70, 40)
          ..quadraticBezierTo(60, 26, 50, 30)
          ..quadraticBezierTo(40, 26, 30, 40);
        canvas.drawPath(wave, hair);
        canvas.drawPath(wave, ink);
    }
  }

  void _drawFace(Canvas canvas, _CharSpec spec, Paint ink, CharacterPose pose) {
    final eye = Paint()
      ..color = spec.accent
      ..style = PaintingStyle.fill;
    canvas.drawCircle(const Offset(42, 40), 1.7, eye);
    if (pose == CharacterPose.wink) {
      canvas.drawLine(const Offset(54, 40), const Offset(62, 40), ink);
    } else {
      canvas.drawCircle(const Offset(58, 40), 1.7, eye);
    }
    if (pose == CharacterPose.shhh) {
      canvas.drawLine(const Offset(47, 50), const Offset(53, 50), ink);
    } else {
      canvas.drawLine(const Offset(46, 50), const Offset(54, 50), ink);
    }
  }

  void _drawAccessory(Canvas canvas, _CharSpec spec, Paint ink, Paint fill) {
    switch (spec.accessory) {
      case _Accessory.visor:
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(34, 36, 32, 8), const Radius.circular(2)),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(34, 36, 32, 8), const Radius.circular(2)),
          ink,
        );
      case _Accessory.glasses:
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(35, 36, 12, 8), const Radius.circular(1.5)),
          ink,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(53, 36, 12, 8), const Radius.circular(1.5)),
          ink,
        );
        canvas.drawLine(const Offset(47, 40), const Offset(53, 40), ink);
      case _Accessory.round:
        canvas.drawCircle(const Offset(42, 40), 6, ink);
        canvas.drawCircle(const Offset(58, 40), 6, ink);
        canvas.drawLine(const Offset(48, 40), const Offset(52, 40), ink);
      case _Accessory.none:
        break;
    }
  }

  void _drawArms(Canvas canvas, _CharSpec spec, Paint ink, Paint fill) {
    final arm = Paint()
      ..color = spec.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    switch (pose) {
      case CharacterPose.idle:
        canvas.drawLine(const Offset(28, 78), const Offset(22, 94), arm);
        canvas.drawLine(const Offset(72, 78), const Offset(78, 94), arm);
      case CharacterPose.kiss:
        canvas.drawLine(const Offset(28, 78), const Offset(22, 94), arm);
        canvas.drawLine(const Offset(70, 76), const Offset(62, 52), arm);
        canvas.drawCircle(const Offset(60, 48), 4.2, fill);
        canvas.drawCircle(const Offset(60, 48), 4.2, ink);
      case CharacterPose.toss:
        canvas.drawLine(const Offset(28, 78), const Offset(22, 94), arm);
        canvas.drawLine(const Offset(70, 74), const Offset(84, 42), arm);
        canvas.drawCircle(const Offset(86, 38), 4.0, fill);
        canvas.drawCircle(const Offset(86, 38), 4.0, ink);
      case CharacterPose.hug:
        canvas.drawLine(const Offset(30, 74), const Offset(8, 58), arm);
        canvas.drawLine(const Offset(70, 74), const Offset(92, 58), arm);
        canvas.drawCircle(const Offset(8, 56), 4.0, fill);
        canvas.drawCircle(const Offset(92, 56), 4.0, fill);
        canvas.drawCircle(const Offset(8, 56), 4.0, ink);
        canvas.drawCircle(const Offset(92, 56), 4.0, ink);
      case CharacterPose.knock:
        canvas.drawLine(const Offset(28, 78), const Offset(36, 52), arm);
        canvas.drawLine(const Offset(72, 78), const Offset(64, 52), arm);
        canvas.drawCircle(const Offset(36, 50), 4.0, fill);
        canvas.drawCircle(const Offset(64, 50), 4.0, fill);
        canvas.drawCircle(const Offset(36, 50), 4.0, ink);
        canvas.drawCircle(const Offset(64, 50), 4.0, ink);
      case CharacterPose.highFive:
        canvas.drawLine(const Offset(28, 78), const Offset(22, 94), arm);
        canvas.drawLine(const Offset(70, 74), const Offset(78, 28), arm);
        canvas.drawOval(const Rect.fromLTWH(70, 12, 18, 22), fill);
        canvas.drawOval(const Rect.fromLTWH(70, 12, 18, 22), ink);
      case CharacterPose.shhh:
        canvas.drawLine(const Offset(28, 78), const Offset(22, 94), arm);
        canvas.drawLine(const Offset(70, 76), const Offset(54, 50), arm);
        canvas.drawCircle(const Offset(52, 48), 3.4, fill);
        canvas.drawCircle(const Offset(52, 48), 3.4, ink);
      case CharacterPose.wink:
        canvas.drawLine(const Offset(28, 78), const Offset(22, 94), arm);
        canvas.drawLine(const Offset(72, 78), const Offset(78, 94), arm);
      case CharacterPose.nudge:
        canvas.drawLine(const Offset(28, 76), const Offset(16, 62), arm);
        canvas.drawLine(const Offset(72, 76), const Offset(84, 62), arm);
        canvas.drawCircle(const Offset(16, 60), 3.6, fill);
        canvas.drawCircle(const Offset(84, 60), 3.6, fill);
        canvas.drawCircle(const Offset(16, 60), 3.6, ink);
        canvas.drawCircle(const Offset(84, 60), 3.6, ink);
    }
  }

  @override
  bool shouldRepaint(covariant Ark8CharacterPainter oldDelegate) =>
      oldDelegate.characterId != characterId || oldDelegate.pose != pose;
}

enum _Hair { crop, hood, sweep, undercut, bob, long, pony, wave }

enum _Collar { high, open, scarf, jacket }

enum _Accessory { none, visor, glasses, round }

class _CharSpec {
  const _CharSpec({
    required this.accent,
    required this.hair,
    required this.hairStyle,
    required this.collar,
    required this.accessory,
    required this.faceW,
    required this.faceH,
    required this.neckH,
    required this.shoulderY,
  });

  final Color accent;
  final Color hair;
  final _Hair hairStyle;
  final _Collar collar;
  final _Accessory accessory;
  final double faceW;
  final double faceH;
  final double neckH;
  final double shoulderY;
}

const _specs = <String, _CharSpec>{
  'ark8_char_1': _CharSpec(
    accent: Color(0xFF7CFF9A),
    hair: Color(0xFF243028),
    hairStyle: _Hair.crop,
    collar: _Collar.high,
    accessory: _Accessory.visor,
    faceW: 34,
    faceH: 38,
    neckH: 12,
    shoulderY: 70,
  ),
  'ark8_char_2': _CharSpec(
    accent: Color(0xFF5ED68A),
    hair: Color(0xFF1B2420),
    hairStyle: _Hair.hood,
    collar: _Collar.jacket,
    accessory: _Accessory.none,
    faceW: 32,
    faceH: 36,
    neckH: 10,
    shoulderY: 72,
  ),
  'ark8_char_3': _CharSpec(
    accent: Color(0xFF9AFFB8),
    hair: Color(0xFF2A332C),
    hairStyle: _Hair.sweep,
    collar: _Collar.high,
    accessory: _Accessory.none,
    faceW: 33,
    faceH: 40,
    neckH: 14,
    shoulderY: 72,
  ),
  'ark8_char_4': _CharSpec(
    accent: Color(0xFF6BCF8A),
    hair: Color(0xFF202822),
    hairStyle: _Hair.undercut,
    collar: _Collar.open,
    accessory: _Accessory.glasses,
    faceW: 34,
    faceH: 37,
    neckH: 12,
    shoulderY: 70,
  ),
  'ark8_char_5': _CharSpec(
    accent: Color(0xFF7CFF9A),
    hair: Color(0xFF2C2624),
    hairStyle: _Hair.bob,
    collar: _Collar.open,
    accessory: _Accessory.round,
    faceW: 32,
    faceH: 36,
    neckH: 11,
    shoulderY: 71,
  ),
  'ark8_char_6': _CharSpec(
    accent: Color(0xFF4FBF78),
    hair: Color(0xFF1A1E1C),
    hairStyle: _Hair.long,
    collar: _Collar.jacket,
    accessory: _Accessory.none,
    faceW: 31,
    faceH: 37,
    neckH: 12,
    shoulderY: 72,
  ),
  'ark8_char_7': _CharSpec(
    accent: Color(0xFFB6FFC8),
    hair: Color(0xFF2A3028),
    hairStyle: _Hair.pony,
    collar: _Collar.open,
    accessory: _Accessory.none,
    faceW: 32,
    faceH: 36,
    neckH: 12,
    shoulderY: 70,
  ),
  'ark8_char_8': _CharSpec(
    accent: Color(0xFF8AE8A4),
    hair: Color(0xFF262C28),
    hairStyle: _Hair.wave,
    collar: _Collar.scarf,
    accessory: _Accessory.none,
    faceW: 32,
    faceH: 36,
    neckH: 11,
    shoulderY: 71,
  ),
};
