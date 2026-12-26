import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'crypto/bytes.dart';
import 'crypto/character.dart';
import 'theme.dart';

enum CharacterPose { idle, kiss, toss, hug, knock, highFive, shhh, wink, nudge }

/// Circular profile: custom photo when present, otherwise the robotic character.
class Ark8ProfileAvatar extends StatelessWidget {
  const Ark8ProfileAvatar({
    super.key,
    required this.characterId,
    this.photoB64,
    this.size = 40,
    this.glow = false,
  });

  final String characterId;
  final String? photoB64;
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final photo = photoB64;
    if (photo != null && photo.isNotEmpty) {
      try {
        final bytes = b64ToBytes(photo);
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: glow ? Ark8Theme.amber : Ark8Theme.line, width: glow ? 1.6 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true),
        );
      } catch (_) {}
    }
    return Ark8Avatar(characterId: characterId, size: size, glow: glow);
  }
}

/// Shaded full-body ARK8 robotic-human. Circular widgets crop a head-and-shoulders portrait.
class Ark8Avatar extends StatelessWidget {
  const Ark8Avatar({
    super.key,
    required this.characterId,
    this.size = 40,
    this.glow = false,
    this.pose = CharacterPose.idle,
    this.circular = true,
    this.fullBody = false,
    this.motion = 1,
  });

  final String characterId;
  final double size;
  final bool glow;
  final CharacterPose pose;
  final bool circular;
  final bool fullBody;
  final double motion;

  @override
  Widget build(BuildContext context) {
    final id = resolveCharacterId(characterId, 'ARK8');
    final portrait = circular && !fullBody;
    final width = size;
    final height = portrait ? size : size * 1.55;
    final figure = CustomPaint(
      size: Size(width, height),
      painter: Ark8CharacterPainter(
        characterId: id,
        pose: pose,
        portrait: portrait,
        motion: motion,
      ),
    );
    if (!circular) {
      return SizedBox(width: width, height: height, child: figure);
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          colors: [Color(0xFF4A5568), Color(0xFF1C2330)],
        ),
        border: Border.all(color: glow ? Ark8Theme.amber : Ark8Theme.line, width: glow ? 1.6 : 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: figure,
    );
  }
}

class Ark8CharacterPainter extends CustomPainter {
  Ark8CharacterPainter({
    required this.characterId,
    required this.pose,
    required this.portrait,
    this.motion = 1,
  });

  final String characterId;
  final CharacterPose pose;
  final bool portrait;
  final double motion;

  @override
  void paint(Canvas canvas, Size size) {
    final spec = _specs[characterId] ?? _specs['ark8_char_1']!;
    canvas.save();
    if (portrait) {
      final s = size.shortestSide;
      canvas.translate(size.width / 2, size.height / 2);
      canvas.scale(s / 46, s / 46);
      canvas.translate(-50, -34);
    } else {
      final sx = size.width / 100;
      final sy = size.height / 160;
      canvas.scale(sx, sy);
    }
    _paintFigure(canvas, spec);
    canvas.restore();
  }

  void _paintFigure(Canvas canvas, _CharSpec spec) {
    final rig = _Rig.fromPose(pose, spec, motion.clamp(0.0, 1.0));
    canvas.save();
    canvas.translate(rig.step, 0);
    canvas.translate(50, 78);
    canvas.rotate(rig.lean);
    canvas.scale(rig.bodyScale, rig.bodyScale);
    canvas.translate(-50, -78);

    _drawLeg(canvas, spec, rig.lHip, rig.lKnee, rig.lAnkle, rig.lFoot, left: true);
    _drawLeg(canvas, spec, rig.rHip, rig.rKnee, rig.rAnkle, rig.rFoot, left: false);
    _drawHips(canvas, spec, rig);
    _drawTorso(canvas, spec, rig);
    final leftFront = _armInFront(pose, rig.lShoulder, rig.lWrist);
    final rightFront = _armInFront(pose, rig.rShoulder, rig.rWrist);
    if (!leftFront) {
      _drawArm(canvas, spec, rig.lShoulder, rig.lElbow, rig.lWrist, rig.lHand, left: true);
    }
    if (!rightFront) {
      _drawArm(canvas, spec, rig.rShoulder, rig.rElbow, rig.rWrist, rig.rHand, left: false);
    }
    _drawNeck(canvas, spec, rig);
    canvas.save();
    canvas.translate(rig.head.dx, rig.head.dy);
    canvas.rotate(rig.headTilt);
    canvas.translate(-rig.head.dx, -rig.head.dy);
    _drawHead(canvas, spec, rig);
    canvas.restore();
    if (leftFront) {
      _drawArm(canvas, spec, rig.lShoulder, rig.lElbow, rig.lWrist, rig.lHand, left: true, front: true);
    }
    if (rightFront) {
      _drawArm(canvas, spec, rig.rShoulder, rig.rElbow, rig.rWrist, rig.rHand, left: false, front: true);
    }
    canvas.restore();
  }

  bool _armInFront(CharacterPose pose, Offset shoulder, Offset wrist) {
    if (pose != CharacterPose.idle) return true;
    return wrist.dy < shoulder.dy + 6;
  }

  void _drawLeg(
    Canvas canvas,
    _CharSpec spec,
    Offset hip,
    Offset knee,
    Offset ankle,
    Offset foot, {
    required bool left,
  }) {
    _capsule(canvas, hip, knee, spec.feminine ? 7.2 : 8.2, spec, shade: 0.0);
    _joint(canvas, knee, 3.1, spec);
    _capsule(canvas, knee, ankle, spec.feminine ? 6.2 : 7.0, spec, shade: 0.08);
    _joint(canvas, ankle, 2.6, spec);
    final shoe = RRect.fromRectAndRadius(
      Rect.fromCenter(center: foot, width: left ? 13 : 13, height: 5.2),
      const Radius.circular(2.2),
    );
    canvas.drawRRect(shoe, _metal(shoe.outerRect, spec, lift: 0.12));
    _rim(canvas, shoe.outerRect, spec);
  }

  void _drawHips(Canvas canvas, _CharSpec spec, _Rig rig) {
    final rect = Rect.fromCenter(
      center: rig.hip,
      width: spec.feminine ? 28 : 26,
      height: 12,
    );
    final r = RRect.fromRectAndRadius(rect, const Radius.circular(5));
    canvas.drawRRect(r, _metal(rect, spec, lift: -0.04));
    _rim(canvas, rect, spec);
    canvas.drawLine(
      Offset(rig.hip.dx - 8, rig.hip.dy),
      Offset(rig.hip.dx + 8, rig.hip.dy),
      Paint()
        ..color = spec.accent.withValues(alpha: 0.55)
        ..strokeWidth = 1.1,
    );
  }

  void _drawTorso(Canvas canvas, _CharSpec spec, _Rig rig) {
    final shoulderW = spec.feminine ? 32.0 : 44.0;
    final waistW = spec.feminine ? 20.0 : 28.0;
    final path = Path()
      ..moveTo(rig.chest.dx - shoulderW / 2, rig.chest.dy - 10)
      ..quadraticBezierTo(rig.chest.dx - shoulderW / 2 - 2, rig.chest.dy + 6, rig.hip.dx - waistW / 2, rig.hip.dy - 4)
      ..lineTo(rig.hip.dx + waistW / 2, rig.hip.dy - 4)
      ..quadraticBezierTo(rig.chest.dx + shoulderW / 2 + 2, rig.chest.dy + 6, rig.chest.dx + shoulderW / 2, rig.chest.dy - 10)
      ..close();
    final bounds = path.getBounds();
    canvas.drawPath(path, _metal(bounds, spec, lift: 0.06));
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = const Color(0xFF9AA6B8).withValues(alpha: 0.35),
    );
    final core = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(rig.chest.dx, rig.chest.dy + 8), width: 12, height: 16),
      const Radius.circular(3),
    );
    canvas.drawRRect(core, Paint()..color = const Color(0xFF2A3344));
    canvas.drawRRect(
      core,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(rig.chest.dx, rig.chest.dy + 8),
          10,
          [spec.accent.withValues(alpha: 0.55), spec.accent.withValues(alpha: 0.05)],
        ),
    );
    canvas.drawCircle(Offset(rig.chest.dx - shoulderW / 2 + 1, rig.chest.dy - 6), 5.2, _metal(Rect.fromCircle(center: rig.lShoulder, radius: 6), spec, lift: 0.1));
    canvas.drawCircle(Offset(rig.chest.dx + shoulderW / 2 - 1, rig.chest.dy - 6), 5.2, _metal(Rect.fromCircle(center: rig.rShoulder, radius: 6), spec, lift: 0.1));
  }

  void _drawArm(
    Canvas canvas,
    _CharSpec spec,
    Offset shoulder,
    Offset elbow,
    Offset wrist,
    _Hand hand, {
    required bool left,
    bool front = false,
  }) {
    if (front) {
      final shadow = Paint()
        ..color = const Color(0x66070A10)
        ..strokeWidth = (spec.feminine ? 7.4 : 8.2)
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4);
      canvas.drawLine(shoulder + const Offset(1.4, 1.8), elbow + const Offset(1.4, 1.8), shadow);
      canvas.drawLine(elbow + const Offset(1.4, 1.8), wrist + const Offset(1.4, 1.8), shadow);
      canvas.drawCircle(wrist + const Offset(1.2, 1.6), 5.2, shadow);
    }
    _capsule(canvas, shoulder, elbow, spec.feminine ? 6.0 : 6.8, spec, shade: 0.04);
    _joint(canvas, elbow, 2.8, spec);
    _capsule(canvas, elbow, wrist, spec.feminine ? 5.2 : 5.8, spec, shade: 0.1);
    _joint(canvas, wrist, 2.3, spec);
    _drawHand(canvas, spec, wrist, hand, left: left);
  }

  void _drawHand(Canvas canvas, _CharSpec spec, Offset wrist, _Hand hand, {required bool left}) {
    final dir = left ? -1.0 : 1.0;
    canvas.save();
    canvas.translate(wrist.dx, wrist.dy);
    canvas.rotate(hand.angle);
    final palm = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: hand.fist ? 7.2 : 8.4, height: hand.fist ? 6.4 : 7.2),
      const Radius.circular(2),
    );
    canvas.drawRRect(palm, _metal(palm.outerRect, spec, lift: 0.14));
    if (hand.grip) {
      for (var i = 0; i < 4; i++) {
        final y = -3.4 + i * 2.1;
        final finger = RRect.fromRectAndRadius(
          Rect.fromLTWH(dir > 0 ? 2.4 : -8.6, y, 6.2, 1.55),
          const Radius.circular(0.7),
        );
        canvas.drawRRect(finger, _metal(finger.outerRect, spec, lift: 0.2));
      }
      final thumb = RRect.fromRectAndRadius(
        Rect.fromLTWH(dir > 0 ? -1.2 : -3.4, 3.0, 4.6, 1.7),
        const Radius.circular(0.7),
      );
      canvas.drawRRect(thumb, _metal(thumb.outerRect, spec, lift: 0.18));
    } else if (hand.open) {
      for (var i = 0; i < 4; i++) {
        final x = -3.0 + i * 2.0;
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x, -9.2, 1.5, 5.4), const Radius.circular(0.7)),
          _metal(Rect.fromLTWH(x, -9.2, 1.5, 5.4), spec, lift: 0.18),
        );
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(dir * 3.6, -1.2, 3.4, 1.6), const Radius.circular(0.7)),
        _metal(Rect.fromLTWH(dir * 3.6, -1.2, 3.4, 1.6), spec, lift: 0.18),
      );
    } else if (hand.point) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(-0.7, -11.5, 1.6, 7.2), const Radius.circular(0.7)),
        _metal(const Rect.fromLTWH(-0.7, -11.5, 1.6, 7.2), spec, lift: 0.2),
      );
    } else if (hand.fist) {
      canvas.drawLine(
        const Offset(-2.2, -1.4),
        const Offset(2.2, -1.4),
        Paint()
          ..color = spec.accent.withValues(alpha: 0.7)
          ..strokeWidth = 1,
      );
    }
    canvas.restore();
  }

  void _drawNeck(Canvas canvas, _CharSpec spec, _Rig rig) {
    final rect = Rect.fromCenter(center: Offset(rig.head.dx, rig.head.dy + spec.faceH / 2 + 4), width: 8, height: spec.neckH);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(2)), _metal(rect, spec, lift: -0.02));
  }

  void _drawHair(Canvas canvas, _CharSpec spec, _Rig rig) {
    final paint = Paint()..color = spec.hair;
    switch (spec.hairStyle) {
      case _Hair.crop:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(rig.head.dx, rig.head.dy - spec.faceH / 2 + 4), width: spec.faceW + 2, height: 10),
            const Radius.circular(4),
          ),
          paint,
        );
      case _Hair.buzz:
        canvas.drawOval(
          Rect.fromCenter(center: Offset(rig.head.dx, rig.head.dy - 4), width: spec.faceW + 4, height: spec.faceH - 4),
          Paint()..color = spec.hair.withValues(alpha: 0.55),
        );
      case _Hair.swept:
        final sweep = Path()
          ..moveTo(rig.head.dx - spec.faceW / 2, rig.head.dy - 4)
          ..quadraticBezierTo(rig.head.dx - 4, rig.head.dy - spec.faceH / 2 - 8, rig.head.dx + spec.faceW / 2 + 4, rig.head.dy - 8)
          ..lineTo(rig.head.dx + spec.faceW / 2, rig.head.dy + 2)
          ..close();
        canvas.drawPath(sweep, paint);
      case _Hair.helm:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(rig.head.dx, rig.head.dy - 2), width: spec.faceW + 6, height: spec.faceH + 4),
            const Radius.circular(5),
          ),
          Paint()..color = spec.hair.withValues(alpha: 0.9),
        );
      case _Hair.buns:
        canvas.drawCircle(Offset(rig.head.dx - spec.faceW / 2 - 1, rig.head.dy - 8), 6.5, paint);
        canvas.drawCircle(Offset(rig.head.dx + spec.faceW / 2 + 1, rig.head.dy - 8), 6.5, paint);
      case _Hair.long:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(rig.head.dx - spec.faceW / 2 + 1, rig.head.dy + 8), width: 7, height: 28),
            const Radius.circular(4),
          ),
          paint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(rig.head.dx + spec.faceW / 2 - 1, rig.head.dy + 8), width: 7, height: 28),
            const Radius.circular(4),
          ),
          paint,
        );
      case _Hair.halo:
        canvas.drawCircle(
          Offset(rig.head.dx, rig.head.dy - 2),
          spec.faceW / 2 + 5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2
            ..color = spec.hair,
        );
      case _Hair.bob:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(rig.head.dx, rig.head.dy + 4), width: spec.faceW + 8, height: spec.faceH + 6),
            const Radius.circular(12),
          ),
          paint,
        );
    }
  }

  void _drawHead(Canvas canvas, _CharSpec spec, _Rig rig) {
    _drawHair(canvas, spec, rig);
    switch (spec.crest) {
      case _Crest.fin:
        final fin = Path()
          ..moveTo(rig.head.dx - 4, rig.head.dy - spec.faceH / 2 + 2)
          ..lineTo(rig.head.dx, rig.head.dy - spec.faceH / 2 - 14)
          ..lineTo(rig.head.dx + 4, rig.head.dy - spec.faceH / 2 + 2)
          ..close();
        canvas.drawPath(fin, Paint()..color = spec.accent);
      case _Crest.ridge:
        final ridge = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(rig.head.dx, rig.head.dy - spec.faceH / 2 + 1), width: 24, height: 6),
          const Radius.circular(2),
        );
        canvas.drawRRect(ridge, _metal(ridge.outerRect, spec, lift: 0.22));
        canvas.drawRRect(
          ridge,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1
            ..color = spec.accent,
        );
      case _Crest.twin:
        for (final dx in [-13.0, 13.0]) {
          canvas.drawCircle(Offset(rig.head.dx + dx, rig.head.dy - spec.faceH / 2 + 1), 5.4, Paint()..color = spec.hair);
          canvas.drawCircle(Offset(rig.head.dx + dx, rig.head.dy - spec.faceH / 2 + 1), 2.2, Paint()..color = spec.accent);
        }
      case _Crest.antenna:
        canvas.drawCircle(
          Offset(rig.head.dx, rig.head.dy - spec.faceH / 2 - 8),
          8,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = spec.accent.withValues(alpha: 0.85),
        );
        canvas.drawLine(
          Offset(rig.head.dx, rig.head.dy - spec.faceH / 2),
          Offset(rig.head.dx, rig.head.dy - spec.faceH / 2 - 12),
          Paint()
            ..color = const Color(0xFFE8EEF6)
            ..strokeWidth = 1.6,
        );
        canvas.drawCircle(Offset(rig.head.dx, rig.head.dy - spec.faceH / 2 - 14), 2.8, Paint()..color = spec.accent);
      case _Crest.none:
        final cap = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(rig.head.dx, rig.head.dy - spec.faceH / 2 + 3), width: spec.faceW - 2, height: 8),
          const Radius.circular(3),
        );
        canvas.drawRRect(cap, Paint()..color = spec.hair);
    }

    final helm = RRect.fromRectAndRadius(
      Rect.fromCenter(center: rig.head, width: spec.faceW, height: spec.faceH),
      Radius.circular(spec.feminine ? 14 : 6),
    );
    canvas.drawRRect(helm, _metal(helm.outerRect, spec, lift: 0.18));
    canvas.drawRRect(
      helm,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..shader = ui.Gradient.linear(
          helm.outerRect.topLeft,
          helm.outerRect.bottomRight,
          [const Color(0xFFFFFFFF).withValues(alpha: 0.85), spec.rim.withValues(alpha: 0.55)],
        ),
    );
    if (!spec.feminine) {
      final jaw = Path()
        ..moveTo(rig.head.dx - spec.faceW / 2 + 3, rig.head.dy + spec.faceH / 2 - 8)
        ..lineTo(rig.head.dx - spec.faceW / 2 + 1, rig.head.dy + spec.faceH / 2 - 1)
        ..lineTo(rig.head.dx + spec.faceW / 2 - 1, rig.head.dy + spec.faceH / 2 - 1)
        ..lineTo(rig.head.dx + spec.faceW / 2 - 3, rig.head.dy + spec.faceH / 2 - 8);
      canvas.drawPath(
        jaw,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = spec.rim.withValues(alpha: 0.7),
      );
    }

    final visorRect = spec.visor == _Visor.hex
        ? Rect.fromCenter(center: Offset(rig.head.dx, rig.head.dy - 1), width: spec.faceW - 7, height: 12)
        : Rect.fromCenter(center: Offset(rig.head.dx, rig.head.dy - 1), width: spec.faceW - 9, height: spec.visor == _Visor.slit ? 7 : 11);
    if (spec.visor == _Visor.hex) {
      final hex = Path()
        ..moveTo(visorRect.left + 4, visorRect.top)
        ..lineTo(visorRect.right - 4, visorRect.top)
        ..lineTo(visorRect.right, visorRect.center.dy)
        ..lineTo(visorRect.right - 4, visorRect.bottom)
        ..lineTo(visorRect.left + 4, visorRect.bottom)
        ..lineTo(visorRect.left, visorRect.center.dy)
        ..close();
      canvas.drawPath(hex, Paint()..color = const Color(0xFF1A2230));
      canvas.drawPath(
        hex,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = spec.accent,
      );
    } else if (spec.visor == _Visor.heart) {
      final heart = Path()
        ..moveTo(visorRect.center.dx, visorRect.bottom)
        ..cubicTo(visorRect.left - 1, visorRect.center.dy, visorRect.left + 2, visorRect.top, visorRect.center.dx, visorRect.top + 3)
        ..cubicTo(visorRect.right - 2, visorRect.top, visorRect.right + 1, visorRect.center.dy, visorRect.center.dx, visorRect.bottom);
      canvas.drawPath(heart, Paint()..color = const Color(0xFF1A2230));
      canvas.drawPath(
        heart,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..color = spec.accent,
      );
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(visorRect, Radius.circular(spec.visor == _Visor.slit ? 2 : 5)),
        Paint()..color = const Color(0xFF1B2433),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(visorRect, Radius.circular(spec.visor == _Visor.slit ? 2 : 5)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..color = spec.accent.withValues(alpha: 0.9),
      );
    }

    final eyeY = visorRect.center.dy;
    _eye(canvas, Offset(rig.head.dx - 6.2, eyeY), spec, mood: rig.eyeMood, closed: false);
    _eye(canvas, Offset(rig.head.dx + 6.2, eyeY), spec, mood: rig.eyeMood, closed: rig.wink);
    final mouthY = rig.head.dy + spec.faceH / 2 - (spec.feminine ? 7.0 : 8.5);
    if (rig.eyeMood == _EyeMood.happy) {
      final smile = Path()
        ..moveTo(rig.head.dx - 5.4, mouthY - 0.4)
        ..quadraticBezierTo(rig.head.dx, mouthY + 2.6, rig.head.dx + 5.4, mouthY - 0.4);
      canvas.drawPath(
        smile,
        Paint()
          ..color = spec.accent.withValues(alpha: 0.82)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..strokeCap = StrokeCap.round,
      );
    } else {
      canvas.drawLine(
        Offset(rig.head.dx - 5, mouthY),
        Offset(rig.head.dx + 5, mouthY),
        Paint()
          ..color = spec.accent.withValues(alpha: 0.45)
          ..strokeWidth = 1.1
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _eye(Canvas canvas, Offset c, _CharSpec spec, {required _EyeMood mood, required bool closed}) {
    if (closed || mood == _EyeMood.wink && closed) {
      canvas.drawLine(
        Offset(c.dx - 3.2, c.dy),
        Offset(c.dx + 3.2, c.dy),
        Paint()
          ..color = spec.accent
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round,
      );
      return;
    }
    if (mood == _EyeMood.happy) {
      final glow = Paint()
        ..color = spec.accent.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6);
      final arc = Path()
        ..moveTo(c.dx - 3.5, c.dy + 0.8)
        ..quadraticBezierTo(c.dx, c.dy - 2.8, c.dx + 3.5, c.dy + 0.8);
      canvas.drawPath(arc, glow);
      canvas.drawPath(
        arc,
        Paint()
          ..color = spec.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );
      return;
    }
    final width = mood == _EyeMood.focus ? 5.2 : 6.4;
    final height = mood == _EyeMood.focus ? 2.6 : (mood == _EyeMood.shy ? 2.4 : 3.6);
    canvas.drawOval(
      Rect.fromCenter(center: c, width: width, height: height),
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          4,
          [Colors.white, spec.accent, spec.accent.withValues(alpha: 0.2)],
          const [0.0, 0.45, 1.0],
        ),
    );
  }

  void _capsule(Canvas canvas, Offset a, Offset b, double width, _CharSpec spec, {required double shade}) {
    final path = Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy);
    final bounds = Rect.fromPoints(a, b).inflate(width);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(
          bounds.topLeft,
          bounds.bottomRight,
          [
            Color.lerp(const Color(0xFFFFFFFF), spec.plate, 0.18 + shade)!,
            spec.plate,
            Color.lerp(spec.plate, spec.rim, 0.35)!,
          ],
          const [0.0, 0.45, 1.0],
        ),
    );
  }

  void _joint(Canvas canvas, Offset c, double r, _CharSpec spec) {
    canvas.drawCircle(c, r, _metal(Rect.fromCircle(center: c, radius: r), spec, lift: 0.2));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = spec.accent.withValues(alpha: 0.45),
    );
  }

  Paint _metal(Rect rect, _CharSpec spec, {required double lift}) {
    return Paint()
      ..shader = ui.Gradient.linear(
        rect.topLeft,
        rect.bottomRight,
        [
          Color.lerp(const Color(0xFFFFFFFF), spec.plate, 0.22 - lift)!,
          spec.plate,
          Color.lerp(spec.plate, spec.rim, 0.42)!,
        ],
        const [0.0, 0.42, 1.0],
      );
  }

  void _rim(Canvas canvas, Rect rect, _CharSpec spec) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(4)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = spec.rim.withValues(alpha: 0.7),
    );
  }

  @override
  bool shouldRepaint(covariant Ark8CharacterPainter oldDelegate) =>
      oldDelegate.characterId != characterId ||
      oldDelegate.pose != pose ||
      oldDelegate.portrait != portrait ||
      oldDelegate.motion != motion;
}

class _Hand {
  const _Hand({this.open = false, this.fist = false, this.point = false, this.grip = false, this.angle = 0});
  final bool open;
  final bool fist;
  final bool point;
  final bool grip;
  final double angle;
}

class _Rig {
  const _Rig({
    required this.head,
    required this.headTilt,
    required this.chest,
    required this.hip,
    required this.lShoulder,
    required this.rShoulder,
    required this.lElbow,
    required this.rElbow,
    required this.lWrist,
    required this.rWrist,
    required this.lHand,
    required this.rHand,
    required this.lHip,
    required this.rHip,
    required this.lKnee,
    required this.rKnee,
    required this.lAnkle,
    required this.rAnkle,
    required this.lFoot,
    required this.rFoot,
    required this.wink,
    required this.eyeMood,
    required this.step,
    required this.bodyScale,
    required this.lean,
  });

  final Offset head;
  final double headTilt;
  final Offset chest;
  final Offset hip;
  final Offset lShoulder;
  final Offset rShoulder;
  final Offset lElbow;
  final Offset rElbow;
  final Offset lWrist;
  final Offset rWrist;
  final _Hand lHand;
  final _Hand rHand;
  final Offset lHip;
  final Offset rHip;
  final Offset lKnee;
  final Offset rKnee;
  final Offset lAnkle;
  final Offset rAnkle;
  final Offset lFoot;
  final Offset rFoot;
  final bool wink;
  final _EyeMood eyeMood;
  final double step;
  final double bodyScale;
  final double lean;

  factory _Rig.fromPose(CharacterPose pose, _CharSpec spec, double motion) {
    final shoulder = spec.feminine ? 15.0 : 21.0;
    final hipW = spec.feminine ? 10.0 : 8.0;
    const head = Offset(50, 28);
    const chest = Offset(50, 62);
    const hip = Offset(50, 96);
    final lShoulder = Offset(50 - shoulder, 56);
    final rShoulder = Offset(50 + shoulder, 56);
    final lHip = Offset(50 - hipW, 100);
    final rHip = Offset(50 + hipW, 100);

    Offset lElbow = const Offset(30, 78);
    Offset rElbow = const Offset(70, 78);
    Offset lWrist = const Offset(28, 96);
    Offset rWrist = const Offset(72, 96);
    var lHand = const _Hand();
    var rHand = const _Hand();
    var headTilt = 0.0;
    var wink = false;
    var eyeMood = _EyeMood.idle;
    var step = 0.0;
    var scale = 1.0;
    var lean = 0.0;
    var lKnee = const Offset(42, 122);
    var rKnee = const Offset(58, 122);
    var lAnkle = const Offset(41, 146);
    var rAnkle = const Offset(59, 146);

    switch (pose) {
      case CharacterPose.idle:
        break;
      case CharacterPose.kiss:
        final toMouth = Curves.easeOutCubic.transform((motion / 0.34).clamp(0.0, 1.0));
        final flourish = motion < 0.38
            ? 0.0
            : Curves.easeOutCubic.transform(((motion - 0.38) / 0.18).clamp(0.0, 1.0));
        rElbow = Offset.lerp(
          Offset.lerp(const Offset(70, 78), const Offset(58, 52), toMouth)!,
          const Offset(76, 40),
          flourish,
        )!;
        rWrist = Offset.lerp(
          Offset.lerp(const Offset(72, 96), const Offset(51, 37), toMouth)!,
          const Offset(80, 16),
          flourish,
        )!;
        rHand = _Hand(open: true, angle: 0.08 - 0.22 * toMouth + 1.05 * flourish);
        headTilt = -0.10 * toMouth + 0.06 * flourish;
        eyeMood = toMouth > 0.28 ? _EyeMood.happy : _EyeMood.idle;
        step = 5 * toMouth + 3 * flourish;
        scale = 1 + 0.08 * toMouth + 0.05 * flourish;
        lean = -0.05 * toMouth - 0.06 * flourish;
      case CharacterPose.toss:
        final wind = motion < 0.34
            ? Curves.easeInOut.transform((motion / 0.34).clamp(0.0, 1.0))
            : 1.0;
        final release = motion < 0.34
            ? 0.0
            : Curves.easeOutBack.transform(((motion - 0.34) / 0.22).clamp(0.0, 1.0));
        rElbow = Offset.lerp(
          Offset.lerp(const Offset(70, 78), const Offset(82, 70), wind)!,
          const Offset(74, 40),
          release,
        )!;
        rWrist = Offset.lerp(
          Offset.lerp(const Offset(72, 96), const Offset(88, 78), wind)!,
          const Offset(70, 18),
          release,
        )!;
        rHand = _Hand(open: release < 0.72, fist: release >= 0.72, angle: -0.9 + 0.7 * release);
        lean = -0.16 * wind + 0.22 * release;
        eyeMood = release > 0.2 ? _EyeMood.focus : _EyeMood.idle;
        step = -4 * wind + 8 * release;
        scale = 1 + 0.05 * release;
      case CharacterPose.hug:
        lElbow = Offset.lerp(const Offset(30, 78), const Offset(18, 58), motion)!;
        rElbow = Offset.lerp(const Offset(70, 78), const Offset(82, 58), motion)!;
        lWrist = Offset.lerp(const Offset(28, 96), const Offset(8, 50), motion)!;
        rWrist = Offset.lerp(const Offset(72, 96), const Offset(92, 50), motion)!;
        lHand = const _Hand(open: true, angle: 0.9);
        rHand = const _Hand(open: true, angle: -0.9);
        eyeMood = _EyeMood.happy;
        step = 6 * motion;
        scale = 1 + 0.08 * motion;
      case CharacterPose.knock:
        final raise = Curves.easeOutCubic.transform((motion / 0.18).clamp(0.0, 1.0));
        final punch = _knockPunch(motion);
        lElbow = Offset.lerp(const Offset(30, 78), const Offset(34, 58), raise)!;
        rElbow = Offset.lerp(const Offset(70, 78), Offset.lerp(const Offset(68, 42), const Offset(60, 22), punch)!, raise)!;
        lWrist = Offset.lerp(const Offset(28, 96), const Offset(38, 46), raise)!;
        rWrist = Offset.lerp(const Offset(72, 96), Offset.lerp(const Offset(64, 24), const Offset(56, 8), punch)!, raise)!;
        lHand = const _Hand(fist: true, angle: 0.15);
        rHand = const _Hand(fist: true, angle: -0.35);
        eyeMood = _EyeMood.focus;
        lean = -0.10 * raise + 0.08 * punch;
        step = 4 * raise + 3 * punch;
        scale = 1 + 0.06 * raise;
        headTilt = -0.06 * raise;
      case CharacterPose.highFive:
        rElbow = Offset.lerp(const Offset(70, 78), const Offset(74, 42), motion)!;
        rWrist = Offset.lerp(const Offset(72, 96), const Offset(78, 16), motion)!;
        rHand = const _Hand(open: true, angle: -0.15);
        eyeMood = _EyeMood.happy;
        step = 5 * motion;
      case CharacterPose.shhh:
        rElbow = Offset.lerp(const Offset(70, 78), const Offset(62, 50), motion)!;
        rWrist = Offset.lerp(const Offset(72, 96), const Offset(54, 34), motion)!;
        rHand = const _Hand(point: true, angle: -0.2);
        eyeMood = _EyeMood.shy;
      case CharacterPose.wink:
        headTilt = 0.18 * motion;
        wink = motion > 0.35;
        eyeMood = _EyeMood.happy;
      case CharacterPose.nudge:
        final reach = Curves.easeOutCubic.transform(motion.clamp(0.0, 1.0));
        lElbow = Offset.lerp(const Offset(30, 78), const Offset(12, 58), reach)!;
        rElbow = Offset.lerp(const Offset(70, 78), const Offset(88, 58), reach)!;
        lWrist = Offset.lerp(const Offset(28, 96), const Offset(1.5, 56), reach)!;
        rWrist = Offset.lerp(const Offset(72, 96), const Offset(98.5, 56), reach)!;
        lHand = _Hand(grip: reach > 0.55, open: reach <= 0.55, angle: 0.08);
        rHand = _Hand(grip: reach > 0.55, open: reach <= 0.55, angle: -0.08);
        eyeMood = _EyeMood.focus;
        step = 0;
        scale = 1 + 0.10 * reach;
        lean = 0.04 * reach;
        lKnee = Offset.lerp(const Offset(42, 122), const Offset(40, 124), reach)!;
        rKnee = Offset.lerp(const Offset(58, 122), const Offset(60, 124), reach)!;
    }

    return _Rig(
      head: head,
      headTilt: headTilt,
      chest: chest,
      hip: hip,
      lShoulder: lShoulder,
      rShoulder: rShoulder,
      lElbow: lElbow,
      rElbow: rElbow,
      lWrist: lWrist,
      rWrist: rWrist,
      lHand: lHand,
      rHand: rHand,
      lHip: lHip,
      rHip: rHip,
      lKnee: lKnee,
      rKnee: rKnee,
      lAnkle: lAnkle,
      rAnkle: rAnkle,
      lFoot: Offset(lAnkle.dx - 1, 152),
      rFoot: Offset(rAnkle.dx + 1, 152),
      wink: wink,
      eyeMood: eyeMood,
      step: step,
      bodyScale: scale,
      lean: lean,
    );
  }
}

double _knockPunch(double t) {
  double hit(double center, double width) {
    final d = (t - center).abs();
    if (d >= width) return 0;
    return math.sin((1 - d / width) * math.pi / 2);
  }

  return math.max(hit(0.24, 0.055), hit(0.44, 0.06));
}

enum _EyeMood { idle, happy, wink, focus, shy }

enum _Crest { none, fin, ridge, twin, antenna }

enum _Visor { band, slit, hex, heart }

enum _Hair { crop, buzz, swept, helm, buns, long, halo, bob }

class _CharSpec {
  const _CharSpec({
    required this.accent,
    required this.plate,
    required this.rim,
    required this.hair,
    required this.crest,
    required this.visor,
    required this.hairStyle,
    required this.feminine,
    required this.faceW,
    required this.faceH,
    required this.neckH,
  });

  final Color accent;
  final Color plate;
  final Color rim;
  final Color hair;
  final _Crest crest;
  final _Visor visor;
  final _Hair hairStyle;
  final bool feminine;
  final double faceW;
  final double faceH;
  final double neckH;
}

const _specs = <String, _CharSpec>{
  'ark8_char_1': _CharSpec(
    accent: Color(0xFFFFC14D),
    plate: Color(0xFFD7DEE8),
    rim: Color(0xFFFFB020),
    hair: Color(0xFF8A6230),
    crest: _Crest.ridge,
    visor: _Visor.band,
    hairStyle: _Hair.crop,
    feminine: false,
    faceW: 30,
    faceH: 32,
    neckH: 10,
  ),
  'ark8_char_2': _CharSpec(
    accent: Color(0xFF6EC8FF),
    plate: Color(0xFFC5D0DC),
    rim: Color(0xFF3D8DFF),
    hair: Color(0xFF2C3A4A),
    crest: _Crest.none,
    visor: _Visor.slit,
    hairStyle: _Hair.buzz,
    feminine: false,
    faceW: 32,
    faceH: 29,
    neckH: 9,
  ),
  'ark8_char_3': _CharSpec(
    accent: Color(0xFFF3E0B5),
    plate: Color(0xFFE4D7C3),
    rim: Color(0xFFD7B56A),
    hair: Color(0xFFC9B48A),
    crest: _Crest.fin,
    visor: _Visor.band,
    hairStyle: _Hair.swept,
    feminine: false,
    faceW: 28,
    faceH: 35,
    neckH: 11,
  ),
  'ark8_char_4': _CharSpec(
    accent: Color(0xFFC4A6FF),
    plate: Color(0xFFD5D0EA),
    rim: Color(0xFF8B6CFF),
    hair: Color(0xFF4A3F72),
    crest: _Crest.ridge,
    visor: _Visor.hex,
    hairStyle: _Hair.helm,
    feminine: false,
    faceW: 31,
    faceH: 32,
    neckH: 10,
  ),
  'ark8_char_5': _CharSpec(
    accent: Color(0xFFFFE08A),
    plate: Color(0xFFF3E6C8),
    rim: Color(0xFFE8C15A),
    hair: Color(0xFFE8C872),
    crest: _Crest.twin,
    visor: _Visor.band,
    hairStyle: _Hair.buns,
    feminine: true,
    faceW: 25,
    faceH: 30,
    neckH: 10,
  ),
  'ark8_char_6': _CharSpec(
    accent: Color(0xFF7AF0FF),
    plate: Color(0xFFD5EAF2),
    rim: Color(0xFF2EC4D6),
    hair: Color(0xFF1F6F86),
    crest: _Crest.fin,
    visor: _Visor.slit,
    hairStyle: _Hair.long,
    feminine: true,
    faceW: 24,
    faceH: 33,
    neckH: 10,
  ),
  'ark8_char_7': _CharSpec(
    accent: Color(0xFFFFB070),
    plate: Color(0xFFF0D8C4),
    rim: Color(0xFFFF8A3D),
    hair: Color(0xFFD4783A),
    crest: _Crest.antenna,
    visor: _Visor.band,
    hairStyle: _Hair.halo,
    feminine: true,
    faceW: 25,
    faceH: 30,
    neckH: 10,
  ),
  'ark8_char_8': _CharSpec(
    accent: Color(0xFFFFB7D5),
    plate: Color(0xFFF3DCE6),
    rim: Color(0xFFE089B0),
    hair: Color(0xFFC76A96),
    crest: _Crest.twin,
    visor: _Visor.heart,
    hairStyle: _Hair.bob,
    feminine: true,
    faceW: 25,
    faceH: 31,
    neckH: 10,
  ),
};
