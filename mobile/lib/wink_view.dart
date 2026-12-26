import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'avatar_view.dart';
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
    required this.characterId,
    required this.onDone,
    this.shakeSelf = true,
  });

  final String winkId;
  final String characterId;
  final VoidCallback onDone;
  final bool shakeSelf;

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
      case 'nudge':
        return const Duration(milliseconds: 2000);
      case 'knock':
        return const Duration(milliseconds: 2800);
      case 'high_five':
        return const Duration(milliseconds: 2300);
      case 'shhh':
        return const Duration(milliseconds: 2400);
      case 'wink':
        return const Duration(milliseconds: 2200);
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
  void didUpdateWidget(covariant WinkOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.winkId != widget.winkId || oldWidget.characterId != widget.characterId) {
      _controller
        ..duration = _duration
        ..forward(from: 0).whenComplete(widget.onDone);
    }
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
          final shake = widget.shakeSelf && widget.winkId == 'nudge' ? nudgeShakeOffset(t) : Offset.zero;
          return Transform.translate(
            offset: shake,
            child: LayoutBuilder(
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
                    if (widget.winkId == 'nudge')
                      CustomPaint(
                        key: const ValueKey('nudge-grip'),
                        painter: _NudgeGripPainter(t: t),
                        child: const SizedBox.expand(),
                      ),
                    if (widget.winkId == 'knock')
                      CustomPaint(
                        key: const ValueKey('knock-fracture'),
                        painter: _KnockFracturePainter(t: t),
                        child: const SizedBox.expand(),
                      ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _avatarLayer(Size size, double t) {
    final pose = _avatarPose(widget.winkId, size, t);
    if (pose.opacity <= 0.01) return const SizedBox.shrink();
    final height = pose.size * 1.55;
    return Positioned(
      left: pose.center.dx - pose.size / 2,
      top: pose.center.dy - height / 2,
      child: Opacity(
        opacity: pose.opacity,
        child: Transform.scale(
          scale: pose.scale,
          child: Ark8Avatar(
            characterId: widget.characterId,
            size: pose.size,
            glow: true,
            pose: _poseFor(widget.winkId, t),
            circular: false,
            fullBody: true,
            motion: widget.winkId == 'nudge' ? nudgeReach(t) : t,
          ),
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

CharacterPose _poseFor(String winkId, double t) {
  if (winkId == 'kiss' && t > 0.20 && t < 0.70) return CharacterPose.kiss;
  if (winkId == 'water_balloon' && t > 0.12 && t < 0.50) return CharacterPose.toss;
  if (winkId == 'hug' && t > 0.18) return CharacterPose.hug;
  if (winkId == 'knock' && t > 0.16) return CharacterPose.knock;
  if (winkId == 'high_five' && t > 0.14) return CharacterPose.highFive;
  if (winkId == 'shhh' && t > 0.18) return CharacterPose.shhh;
  if (winkId == 'wink' && t > 0.28 && t < 0.78) return CharacterPose.wink;
  if (winkId == 'nudge') return CharacterPose.nudge;
  return CharacterPose.idle;
}

_AvatarPose _avatarPose(String winkId, Size size, double t) {
  final fade = t < 0.10 ? 0.35 + 0.65 * (t / 0.10) : (t > 0.86 ? (1 - t) / 0.14 : 1.0);
  if (winkId == 'kiss' || winkId == 'hug' || winkId == 'high_five' || winkId == 'wink') {
    final approach = Curves.easeOutCubic.transform((t / 0.38).clamp(0.0, 1.0));
    final settle = t > 0.72 ? (1 - ((t - 0.72) / 0.28).clamp(0.0, 1.0)) : 1.0;
    return _AvatarPose(
      center: Offset(size.width / 2, size.height * (0.78 - 0.22 * approach)),
      size: 148,
      scale: 0.62 + 0.58 * approach,
      opacity: fade * settle,
    );
  }
  if (winkId == 'knock') {
    final appear = (t / 0.16).clamp(0.0, 1.0);
    final tap = t > 0.20 && t < 0.28
        ? 1 + 0.04 * math.sin(((t - 0.20) / 0.08) * math.pi)
        : (t > 0.40 && t < 0.48 ? 1 + 0.05 * math.sin(((t - 0.40) / 0.08) * math.pi) : 1.0);
    return _AvatarPose(
      center: Offset(size.width / 2, size.height * 0.70),
      size: 132,
      scale: (0.88 + 0.12 * appear) * tap,
      opacity: fade * (t < 0.82 ? 1 : (1 - ((t - 0.82) / 0.14).clamp(0.0, 1.0))),
    );
  }
  if (winkId == 'water_balloon' || winkId == 'shhh') {
    final appear = (t / 0.18).clamp(0.0, 1.0);
    return _AvatarPose(
      center: Offset(size.width / 2, size.height * 0.82),
      size: 120,
      scale: 0.85 + 0.1 * appear,
      opacity: fade * (t < 0.78 ? 1 : (1 - ((t - 0.78) / 0.16).clamp(0.0, 1.0))),
    );
  }
  if (winkId == 'nudge') {
    final reach = nudgeReach(t);
    final desiredW = size.width * (0.70 + 0.30 * reach);
    final maxW = size.height / 1.55 * 0.94;
    final avatarW = desiredW < maxW ? desiredW : maxW;
    final avatarH = avatarW * 1.55;
    final wristY = avatarH * (56 / 160);
    final targetWristY = size.height * 0.50;
    final maxTop = size.height - avatarH - 8;
    final top = maxTop < 18 ? (size.height - avatarH) / 2 : (targetWristY - wristY).clamp(18.0, maxTop);
    return _AvatarPose(
      center: Offset(size.width / 2, top + avatarH / 2),
      size: avatarW,
      scale: 0.96 + 0.08 * reach,
      opacity: fade,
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
      Paint()
        ..color = Ark8Theme.canvas.withValues(alpha: (winkId == 'nudge' ? 0.16 : 0.62) * fade),
    );

    if (winkId == 'kiss') {
      _paintKiss(canvas, size, fade);
    } else if (winkId == 'water_balloon') {
      _paintWater(canvas, size, fade);
    } else if (winkId == 'hug') {
      _paintHug(canvas, size, fade);
    } else if (winkId == 'knock') {
      _paintKnockGlass(canvas, size, fade);
    } else if (winkId == 'high_five') {
      _paintHighFive(canvas, size, fade);
    } else if (winkId == 'shhh') {
      _paintShhh(canvas, size, fade);
    } else if (winkId == 'wink') {
      _paintWink(canvas, size, fade);
    } else if (winkId == 'nudge') {
      _paintNudge(canvas, size, fade);
    }
  }

  void _paintKiss(Canvas canvas, Size size, double fade) {
    final pose = _avatarPose('kiss', size, t);
    final mouth = Offset(pose.center.dx + pose.size * 0.10, pose.center.dy - pose.size * 0.02);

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
      final start = Offset(cx + 28, size.height * 0.74);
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

  void _paintKnockGlass(Canvas canvas, Size size, double fade) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF0B1210).withValues(alpha: 0.18 * fade),
    );
  }

  void _paintHighFive(Canvas canvas, Size size, double fade) {
    if (t < 0.42) return;
    final impact = ((t - 0.42) / 0.40).clamp(0.0, 1.0);
    final origin = Offset(size.width / 2, size.height * 0.40);
    canvas.drawCircle(
      origin,
      18 + impact * size.shortestSide * 0.55,
      Paint()
        ..color = Ark8Theme.phosphor.withValues(alpha: (1 - impact) * 0.62 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    canvas.drawCircle(
      origin,
      8 + impact * 36,
      Paint()..color = Ark8Theme.phosphor.withValues(alpha: (1 - impact) * 0.18 * fade),
    );
    final ray = Paint()
      ..color = Ark8Theme.phosphor.withValues(alpha: (1 - impact) * 0.8 * fade)
      ..strokeWidth = 1.3;
    for (var i = 0; i < 10; i++) {
      final a = i * math.pi / 5;
      canvas.drawLine(
        Offset(origin.dx + math.cos(a) * 22, origin.dy + math.sin(a) * 22),
        Offset(origin.dx + math.cos(a) * (40 + 70 * impact), origin.dy + math.sin(a) * (40 + 70 * impact)),
        ray,
      );
    }
  }

  void _paintShhh(Canvas canvas, Size size, double fade) {
    final dim = Curves.easeInOut.transform(((t - 0.12) / 0.28).clamp(0.0, 1.0));
    final release = t > 0.78 ? ((t - 0.78) / 0.22).clamp(0.0, 1.0) : 0.0;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Ark8Theme.obsidian.withValues(alpha: 0.55 * dim * (1 - release) * fade),
    );
    final pulse = ((t - 0.40) / 0.30).clamp(0.0, 1.0);
    if (pulse > 0 && pulse < 1) {
      canvas.drawCircle(
        Offset(size.width / 2, size.height * 0.46),
        16 + pulse * 70,
        Paint()
          ..color = Ark8Theme.phosphor.withValues(alpha: (1 - pulse) * 0.28 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
    }
  }

  void _paintWink(Canvas canvas, Size size, double fade) {
    if (t < 0.34) return;
    final sweep = ((t - 0.34) / 0.42).clamp(0.0, 1.0);
    final x = -40 + sweep * (size.width + 80);
    final glint = Paint()
      ..shader = LinearGradient(
        colors: [
          Ark8Theme.phosphor.withValues(alpha: 0),
          Ark8Theme.phosphor.withValues(alpha: 0.85 * fade),
          Ark8Theme.phosphor.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromLTWH(x - 40, 0, 80, size.height));
    canvas.drawRect(Rect.fromLTWH(x - 40, 0, 80, size.height), glint);
  }

  void _paintNudge(Canvas canvas, Size size, double fade) {
    final pulse = nudgePulseStrength(t);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Ark8Theme.amber.withValues(alpha: 0.05 * fade * pulse),
    );
  }

  @override
  bool shouldRepaint(covariant _FullScreenWinkPainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.winkId != winkId;
}

/// Procedural cracked-glass overlay. Two knocks from behind the screen, then a clean heal.
class _KnockFracturePainter extends CustomPainter {
  _KnockFracturePainter({required this.t});
  final double t;

  static const _cracks = <List<Offset>>[
    [Offset(0.00, 0.00), Offset(0.08, -0.18), Offset(0.04, -0.42), Offset(-0.02, -0.78), Offset(0.06, -1.05)],
    [Offset(0.00, 0.00), Offset(0.22, -0.10), Offset(0.48, -0.16), Offset(0.78, -0.08), Offset(1.08, -0.18)],
    [Offset(0.00, 0.00), Offset(0.18, 0.12), Offset(0.40, 0.28), Offset(0.70, 0.36), Offset(1.02, 0.52)],
    [Offset(0.00, 0.00), Offset(0.06, 0.22), Offset(0.02, 0.50), Offset(0.10, 0.82), Offset(0.04, 1.10)],
    [Offset(0.00, 0.00), Offset(-0.16, 0.14), Offset(-0.38, 0.30), Offset(-0.68, 0.34), Offset(-1.00, 0.48)],
    [Offset(0.00, 0.00), Offset(-0.24, -0.06), Offset(-0.52, -0.14), Offset(-0.82, -0.06), Offset(-1.10, -0.16)],
    [Offset(0.00, 0.00), Offset(-0.10, -0.20), Offset(-0.06, -0.46), Offset(-0.14, -0.78), Offset(-0.08, -1.06)],
    [Offset(0.00, 0.00), Offset(0.14, -0.22), Offset(0.28, -0.48), Offset(0.22, -0.80), Offset(0.34, -1.04)],
    [Offset(0.00, 0.00), Offset(-0.20, -0.18), Offset(-0.36, -0.42), Offset(-0.30, -0.74), Offset(-0.42, -1.02)],
    [Offset(0.00, 0.00), Offset(0.26, 0.08), Offset(0.54, 0.04), Offset(0.86, 0.14), Offset(1.12, 0.06)],
    [Offset(0.00, 0.00), Offset(-0.28, 0.04), Offset(-0.56, 0.10), Offset(-0.88, 0.02), Offset(-1.14, 0.12)],
  ];

  static const _branches = <List<Offset>>[
    [Offset(0.22, -0.10), Offset(0.30, -0.28), Offset(0.26, -0.46)],
    [Offset(0.18, 0.12), Offset(0.34, 0.08), Offset(0.46, 0.18)],
    [Offset(-0.16, 0.14), Offset(-0.22, 0.32), Offset(-0.14, 0.48)],
    [Offset(-0.24, -0.06), Offset(-0.32, -0.24), Offset(-0.28, -0.42)],
    [Offset(0.06, 0.22), Offset(0.22, 0.30), Offset(0.28, 0.46)],
    [Offset(-0.10, -0.20), Offset(-0.26, -0.28), Offset(-0.34, -0.44)],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final first = _ease((t - 0.22) / 0.14);
    final second = _ease((t - 0.42) / 0.16);
    if (first <= 0 && second <= 0) return;

    final heal = t < 0.74 ? 1.0 : (1 - ((t - 0.74) / 0.24).clamp(0.0, 1.0));
    final fade = t < 0.10 ? t / 0.10 : (t > 0.90 ? (1 - t) / 0.10 : 1.0);
    final alpha = (0.35 + 0.65 * math.max(first, second)) * heal * fade;
    if (alpha <= 0.01) return;

    final origin = Offset(size.width / 2, size.height * 0.40);
    final reach = size.longestSide * 0.62;
    final grow = math.max(first * 0.42, second);
    final length = grow * (0.28 + 0.72 * heal);

    _impact(canvas, origin, first, second, alpha);
    _web(canvas, origin, reach, length, alpha, second);

    final hair = Paint()
      ..color = const Color(0xFFE8FFF0).withValues(alpha: 0.78 * alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final glow = Paint()
      ..color = const Color(0xFFE8EEF5).withValues(alpha: 0.34 * alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final crack in _cracks) {
      _stroke(canvas, origin, reach, crack, length, glow);
      _stroke(canvas, origin, reach, crack, length, hair);
    }
    if (second > 0.15) {
      for (final branch in _branches) {
        _stroke(canvas, origin, reach, branch, length, glow);
        _stroke(canvas, origin, reach, branch, length, hair);
      }
    }

    _shards(canvas, origin, reach, length, alpha, second);
  }

  void _impact(Canvas canvas, Offset origin, double first, double second, double alpha) {
    final pulse = math.max(first * (1 - first), second * (1 - second));
    if (pulse <= 0) return;
    canvas.drawCircle(
      origin,
      6 + 18 * pulse,
      Paint()..color = const Color(0xFFE8EEF5).withValues(alpha: 0.28 * pulse * alpha),
    );
    canvas.drawCircle(
      origin,
      3.2,
      Paint()
        ..color = const Color(0xFFE8FFF0).withValues(alpha: 0.9 * alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  void _web(Canvas canvas, Offset origin, double reach, double length, double alpha, double second) {
    final rings = second > 0.2 ? 4 : 2;
    for (var i = 1; i <= rings; i++) {
      final radius = reach * length * (0.10 + i * 0.09);
      final path = Path();
      const steps = 18;
      for (var s = 0; s <= steps; s++) {
        final a = (s / steps) * math.pi * 2;
        final wobble = 1 + 0.06 * math.sin(a * 5 + i);
        final p = Offset(origin.dx + math.cos(a) * radius * wobble, origin.dy + math.sin(a) * radius * wobble);
        if (s == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFFD5DEE8).withValues(alpha: 0.42 * alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
    }
  }

  void _stroke(Canvas canvas, Offset origin, double reach, List<Offset> pts, double length, Paint paint) {
    if (pts.length < 2 || length <= 0) return;
    final path = Path();
    var drawn = 0.0;
    final maxLen = length;
    path.moveTo(origin.dx + pts.first.dx * reach, origin.dy + pts.first.dy * reach);
    for (var i = 1; i < pts.length; i++) {
      final prev = pts[i - 1];
      final next = pts[i];
      final seg = (next - prev).distance;
      if (drawn + seg <= maxLen) {
        path.lineTo(origin.dx + next.dx * reach, origin.dy + next.dy * reach);
        drawn += seg;
      } else {
        final remain = ((maxLen - drawn) / seg).clamp(0.0, 1.0);
        final cut = Offset.lerp(prev, next, remain)!;
        path.lineTo(origin.dx + cut.dx * reach, origin.dy + cut.dy * reach);
        break;
      }
    }
    canvas.drawPath(path, paint);
  }

  void _shards(Canvas canvas, Offset origin, double reach, double length, double alpha, double second) {
    if (second <= 0.2) return;
    final fill = Paint()..color = const Color(0xFFE8EEF5).withValues(alpha: 0.08 * alpha * second);
    final edge = Paint()
      ..color = const Color(0xFFE8FFF0).withValues(alpha: 0.35 * alpha * second)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    final shards = <List<Offset>>[
      [Offset(0.04, -0.06), Offset(0.16, -0.02), Offset(0.10, 0.10)],
      [Offset(-0.05, 0.04), Offset(-0.18, 0.08), Offset(-0.08, 0.16)],
      [Offset(0.02, 0.08), Offset(0.12, 0.18), Offset(-0.02, 0.20)],
    ];
    for (final shard in shards) {
      final path = Path()
        ..moveTo(origin.dx + shard[0].dx * reach * length, origin.dy + shard[0].dy * reach * length)
        ..lineTo(origin.dx + shard[1].dx * reach * length, origin.dy + shard[1].dy * reach * length)
        ..lineTo(origin.dx + shard[2].dx * reach * length, origin.dy + shard[2].dy * reach * length)
        ..close();
      canvas.drawPath(path, fill);
      canvas.drawPath(path, edge);
    }
  }

  double _ease(double v) => Curves.easeOutCubic.transform(v.clamp(0.0, 1.0));

  @override
  bool shouldRepaint(covariant _KnockFracturePainter oldDelegate) => oldDelegate.t != t;
}

/// 0 until the character starts reaching, 1 once both hands lock onto the screen edges.
double nudgeReach(double t) {
  if (t <= 0.06) return 0;
  if (t >= 0.24) return t > 0.92 ? ((1 - t) / 0.08).clamp(0.0, 1.0) : 1.0;
  return Curves.easeOutCubic.transform(((t - 0.06) / 0.18).clamp(0.0, 1.0));
}

/// Pulse windows aligned with the native nudge waveform, then a matching second burst.
double nudgePulseStrength(double t) {
  final ms = (t.clamp(0.0, 1.0) * 2000).round();
  const pulses = <List<int>>[
    [80, 170],
    [210, 340],
    [380, 550],
    [600, 830],
    [910, 1020],
    [1060, 1210],
    [1250, 1440],
    [1490, 1740],
  ];
  for (final pulse in pulses) {
    if (ms >= pulse[0] && ms <= pulse[1]) {
      final u = (ms - pulse[0]) / (pulse[1] - pulse[0]);
      return math.sin(u * math.pi);
    }
  }
  return 0.08 * nudgeReach(t) * (1 - t);
}

Offset nudgeShakeOffset(double t) {
  final pulse = nudgePulseStrength(t);
  final grip = nudgeReach(t);
  final amp = 28 * pulse * grip;
  return Offset(
    math.sin(t * math.pi * 24) * amp,
    math.cos(t * math.pi * 18) * amp * 0.32,
  );
}

class _NudgeGripPainter extends CustomPainter {
  _NudgeGripPainter({required this.t});
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final grip = nudgeReach(t);
    if (grip <= 0.01) return;
    final pulse = nudgePulseStrength(t);
    final y = size.height * 0.50;
    _grip(canvas, Offset(8, y), 1, grip, pulse);
    _grip(canvas, Offset(size.width - 8, y), -1, grip, pulse);
    _motionLines(canvas, size, grip, pulse);
  }

  void _grip(Canvas canvas, Offset edge, double dir, double grip, double pulse) {
    final glow = Paint()
      ..color = Ark8Theme.amber.withValues(alpha: (0.22 + 0.34 * pulse) * grip)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: edge, width: 22, height: 108),
        const Radius.circular(10),
      ),
      glow,
    );
    final rim = Paint()
      ..color = const Color(0xFFF3F5F8).withValues(alpha: (0.42 + 0.28 * pulse) * grip)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(edge.dx + dir * 2, edge.dy), width: 12, height: 92),
        const Radius.circular(6),
      ),
      rim,
    );
    final palm = Paint()..color = const Color(0xFF9AA6B8).withValues(alpha: 0.92 * grip);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(edge.dx + dir * 10, edge.dy), width: 16, height: 28),
        const Radius.circular(5),
      ),
      palm,
    );
    final finger = Paint()
      ..color = const Color(0xFFD5DCE6).withValues(alpha: 0.94 * grip)
      ..strokeWidth = 3.6
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 4; i++) {
      final fy = edge.dy - 28 + i * 16;
      canvas.drawLine(
        Offset(edge.dx + dir * 6, fy),
        Offset(edge.dx - dir * 10, fy + 1.5),
        finger,
      );
    }
    canvas.drawLine(
      Offset(edge.dx + dir * 8, edge.dy + 22),
      Offset(edge.dx + dir * 20, edge.dy + 16),
      finger,
    );
  }

  void _motionLines(Canvas canvas, Size size, double grip, double pulse) {
    if (pulse < 0.12) return;
    final paint = Paint()
      ..color = const Color(0xFFF3F5F8).withValues(alpha: 0.34 * grip * pulse)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final sway = math.sin(t * math.pi * 24) * 6 * pulse;
    for (var i = 0; i < 6; i++) {
      final y = size.height * (0.16 + i * 0.13);
      canvas.drawLine(Offset(16, y), Offset(48 + sway.abs(), y - 5), paint);
      canvas.drawLine(Offset(size.width - 16, y), Offset(size.width - 48 - sway.abs(), y + 5), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _NudgeGripPainter oldDelegate) => oldDelegate.t != t;
}
