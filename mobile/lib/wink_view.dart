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
        return const Duration(milliseconds: 3600);
      case 'water_balloon':
        return const Duration(milliseconds: 3800);
      case 'hug':
        return const Duration(milliseconds: 2700);
      case 'nudge':
        return const Duration(milliseconds: 2000);
      case 'knock':
        return const Duration(milliseconds: 2400);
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
                      painter: _FullScreenWinkPainter(winkId: widget.winkId, t: t, foreground: false),
                      child: const SizedBox.expand(),
                    ),
                    _avatarLayer(size, t),
                    CustomPaint(
                      painter: _FullScreenWinkPainter(winkId: widget.winkId, t: t, foreground: true),
                      child: const SizedBox.expand(),
                    ),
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
            motion: _motionFor(widget.winkId, t),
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

double _motionFor(String winkId, double t) {
  if (winkId == 'nudge') return nudgeReach(t);
  if (winkId == 'kiss') return t;
  if (winkId == 'hug' || winkId == 'high_five' || winkId == 'shhh' || winkId == 'wink') {
    return Curves.easeOutBack.transform((t / 0.42).clamp(0.0, 1.0)).clamp(0.0, 1.0);
  }
  return t;
}

CharacterPose _poseFor(String winkId, double t) {
  if (winkId == 'kiss' && t > 0.12) return CharacterPose.kiss;
  if (winkId == 'water_balloon' && t > 0.06) return CharacterPose.toss;
  if (winkId == 'hug' && t > 0.12) return CharacterPose.hug;
  if (winkId == 'knock' && t > 0.08) return CharacterPose.knock;
  if (winkId == 'high_five' && t > 0.10) return CharacterPose.highFive;
  if (winkId == 'shhh' && t > 0.12) return CharacterPose.shhh;
  if (winkId == 'wink' && t > 0.22 && t < 0.82) return CharacterPose.wink;
  if (winkId == 'nudge') return CharacterPose.nudge;
  return CharacterPose.idle;
}

_AvatarPose _avatarPose(String winkId, Size size, double t) {
  final linger = winkId == 'kiss' || winkId == 'water_balloon';
  final fade = t < 0.10 ? 0.35 + 0.65 * (t / 0.10) : (t > (linger ? 0.78 : 0.86) ? (1 - t) / (linger ? 0.22 : 0.14) : 1.0);
  if (winkId == 'kiss') {
    final approach = Curves.easeOutBack.transform((t / 0.28).clamp(0.0, 1.0)).clamp(0.0, 1.12);
    final settle = t > 0.62 ? (1 - ((t - 0.62) / 0.20).clamp(0.0, 1.0)) : 1.0;
    return _AvatarPose(
      center: Offset(size.width / 2, size.height * (0.80 - 0.18 * approach)),
      size: 176,
      scale: 0.70 + 0.42 * approach,
      opacity: fade * settle,
    );
  }
  if (winkId == 'hug' || winkId == 'high_five' || winkId == 'wink') {
    final approach = Curves.easeOutBack.transform((t / 0.38).clamp(0.0, 1.0)).clamp(0.0, 1.1);
    final settle = t > 0.76 ? (1 - ((t - 0.76) / 0.24).clamp(0.0, 1.0)) : 1.0;
    return _AvatarPose(
      center: Offset(size.width / 2, size.height * (0.78 - 0.18 * approach)),
      size: 158,
      scale: 0.68 + 0.42 * approach,
      opacity: fade * settle,
    );
  }
  if (winkId == 'knock') {
    final appear = Curves.easeOutCubic.transform((t / 0.16).clamp(0.0, 1.0));
    final tap = 1 + 0.035 * _knockTap(t);
    return _AvatarPose(
      center: Offset(size.width / 2, size.height * (0.70 - 0.08 * appear)),
      size: 196,
      scale: (0.86 + 0.18 * appear) * tap,
      opacity: fade * (t < 0.84 ? 1 : (1 - ((t - 0.84) / 0.16).clamp(0.0, 1.0))),
    );
  }
  if (winkId == 'water_balloon') {
    final wind = Curves.easeInOut.transform((t / 0.18).clamp(0.0, 1.0));
    final throwU = t < 0.18 ? 0.0 : Curves.easeOutCubic.transform(((t - 0.18) / 0.14).clamp(0.0, 1.0));
    return _AvatarPose(
      center: Offset(size.width * (0.50 - 0.04 * wind + 0.03 * throwU), size.height * (0.84 - 0.04 * throwU)),
      size: 156,
      scale: 0.90 + 0.08 * wind,
      opacity: fade * (t < 0.58 ? 1 : (1 - ((t - 0.58) / 0.16).clamp(0.0, 1.0))),
    );
  }
  if (winkId == 'shhh') {
    final appear = Curves.easeOutCubic.transform((t / 0.18).clamp(0.0, 1.0));
    return _AvatarPose(
      center: Offset(size.width / 2, size.height * 0.80),
      size: 148,
      scale: 0.88 + 0.12 * appear,
      opacity: fade * (t < 0.80 ? 1 : (1 - ((t - 0.80) / 0.20).clamp(0.0, 1.0))),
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
  _FullScreenWinkPainter({required this.winkId, required this.t, required this.foreground});
  final String winkId;
  final double t;
  final bool foreground;

  @override
  void paint(Canvas canvas, Size size) {
    final linger = winkId == 'kiss' || winkId == 'water_balloon';
    final fade = t < 0.08 ? t / 0.08 : (t > (linger ? 0.92 : 0.86) ? (1 - t) / (linger ? 0.08 : 0.14) : 1.0);
    if (!foreground) {
      _paintGlassVignette(canvas, size, fade);
      if (winkId == 'shhh') _paintShhh(canvas, size, fade);
      return;
    }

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
    } else if (winkId == 'wink') {
      _paintWink(canvas, size, fade);
    } else if (winkId == 'nudge') {
      _paintNudge(canvas, size, fade);
    }
  }

  void _paintGlassVignette(Canvas canvas, Size size, double fade) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: Alignment.center,
          radius: 1.05,
          colors: [
            const Color(0x00000000),
            const Color(0xFF0B0D11).withValues(alpha: 0.10 * fade),
            const Color(0xFF0B0D11).withValues(alpha: 0.28 * fade),
          ],
          stops: const [0.42, 0.78, 1.0],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0x66F3F5F8).withValues(alpha: 0.10 * fade),
            const Color(0x00FFFFFF),
            const Color(0x33E2A23B).withValues(alpha: 0.05 * fade),
          ],
        ).createShader(rect),
    );
  }

  void _paintKiss(Canvas canvas, Size size, double fade) {
    final pose = _avatarPose('kiss', size, t);
    final hand = Offset(pose.center.dx + pose.size * 0.16, pose.center.dy - pose.size * 0.22);
    const crimson = Color(0xFFE11D48);
    const pink = Color(0xFFFF2E55);

    if (t > 0.28 && t < 0.52) {
      final fly = Curves.easeOutCubic.transform(((t - 0.28) / 0.22).clamp(0.0, 1.0));
      final end = Offset(size.width / 2, size.height * 0.30);
      final pos = Offset.lerp(hand, end, fly)!;
      final scale = 0.38 + 1.45 * fly;
      _paintKissMark(canvas, pos, 18 * scale, fade * (0.55 + 0.45 * fly), glow: fly > 0.65);
      for (var i = 0; i < 8; i++) {
        final spark = Offset(
          pos.dx + math.sin(t * 18 + i) * (10 + i * 3),
          pos.dy + math.cos(t * 14 + i * 1.3) * (8 + i * 2) - fly * 12,
        );
        canvas.drawCircle(
          spark,
          1.3 + (i % 3) * 0.4,
          Paint()..color = (i.isEven ? crimson : pink).withValues(alpha: 0.62 * fade * fly),
        );
      }
    }

    if (t >= 0.48) {
      final land = Curves.easeOutBack.transform(((t - 0.48) / 0.10).clamp(0.0, 1.0)).clamp(0.0, 1.15);
      final hold = t > 0.92 ? (1 - ((t - 0.92) / 0.08).clamp(0.0, 1.0)) : 1.0;
      final glass = Offset(size.width / 2, size.height * 0.30);
      final squash = 1.0 + 0.16 * math.sin(land.clamp(0.0, 1.0) * math.pi);
      canvas.drawCircle(
        glass,
        64 * squash,
        Paint()
          ..color = crimson.withValues(alpha: 0.18 * fade * hold)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      );
      _paintKissMark(canvas, glass, 60 * squash, fade * hold, glow: true);
      canvas.drawOval(
        Rect.fromCenter(center: glass, width: 156, height: 96),
        Paint()
          ..color = const Color(0xFFFFD6DE).withValues(alpha: 0.12 * fade * hold)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
      );
      for (var i = 0; i < 14; i++) {
        final a = i * math.pi / 7 + t;
        final mist = Offset(glass.dx + math.cos(a) * (22 + i * 3.6), glass.dy + math.sin(a) * (14 + i * 2.6));
        canvas.drawCircle(
          mist,
          8 + (i % 3) * 2.4,
          Paint()
            ..color = const Color(0xFFFFC1CC).withValues(alpha: 0.16 * fade * hold)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
        );
      }
      for (var i = 0; i < 12; i++) {
        final drift = ((t - 0.48) * 28 + i * 7) % 36;
        final spark = Offset(
          glass.dx + math.sin(i * 1.7) * (22 + i * 2.4),
          glass.dy - 8 - drift + math.cos(i) * 6,
        );
        canvas.drawCircle(
          spark,
          1.2 + (i % 2) * 0.5,
          Paint()..color = (i.isEven ? crimson : pink).withValues(alpha: 0.70 * fade * hold),
        );
      }
    }
  }

  void _paintKissMark(Canvas canvas, Offset c, double r, double fade, {required bool glow}) {
    const crimson = Color(0xFFE11D48);
    const pink = Color(0xFFFF2E55);
    if (glow) {
      canvas.drawOval(
        Rect.fromCenter(center: c, width: r * 2.5, height: r * 1.7),
        Paint()
          ..color = crimson.withValues(alpha: 0.24 * fade)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      );
    }
    final fill = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [pink.withValues(alpha: 0.98 * fade), crimson.withValues(alpha: 0.98 * fade)],
      ).createShader(Rect.fromCenter(center: c, width: r * 2.2, height: r * 1.5));
    final upper = Path()
      ..moveTo(c.dx - r * 1.08, c.dy + r * 0.02)
      ..cubicTo(c.dx - r * 0.92, c.dy - r * 0.28, c.dx - r * 0.62, c.dy - r * 0.58, c.dx - r * 0.28, c.dy - r * 0.46)
      ..quadraticBezierTo(c.dx - r * 0.10, c.dy - r * 0.22, c.dx, c.dy - r * 0.16)
      ..quadraticBezierTo(c.dx + r * 0.10, c.dy - r * 0.22, c.dx + r * 0.28, c.dy - r * 0.46)
      ..cubicTo(c.dx + r * 0.62, c.dy - r * 0.58, c.dx + r * 0.92, c.dy - r * 0.28, c.dx + r * 1.08, c.dy + r * 0.02)
      ..quadraticBezierTo(c.dx + r * 0.46, c.dy + r * 0.08, c.dx, c.dy + r * 0.04)
      ..quadraticBezierTo(c.dx - r * 0.46, c.dy + r * 0.08, c.dx - r * 1.08, c.dy + r * 0.02)
      ..close();
    final lower = Path()
      ..moveTo(c.dx - r * 1.02, c.dy + r * 0.10)
      ..quadraticBezierTo(c.dx - r * 0.50, c.dy + r * 0.16, c.dx, c.dy + r * 0.14)
      ..quadraticBezierTo(c.dx + r * 0.50, c.dy + r * 0.16, c.dx + r * 1.02, c.dy + r * 0.10)
      ..cubicTo(c.dx + r * 0.78, c.dy + r * 0.58, c.dx + r * 0.34, c.dy + r * 0.70, c.dx, c.dy + r * 0.66)
      ..cubicTo(c.dx - r * 0.34, c.dy + r * 0.70, c.dx - r * 0.78, c.dy + r * 0.58, c.dx - r * 1.02, c.dy + r * 0.10)
      ..close();
    canvas.drawPath(upper, fill);
    canvas.drawPath(lower, fill);
    canvas.drawPath(
      upper,
      Paint()
        ..color = const Color(0xFFFF8AA0).withValues(alpha: 0.50 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15,
    );
    canvas.drawPath(
      lower,
      Paint()
        ..color = const Color(0xFF9F1239).withValues(alpha: 0.38 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.05,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(c.dx - r * 0.34, c.dy - r * 0.30), width: r * 0.42, height: r * 0.12),
      Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.42 * fade),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(c.dx + r * 0.08, c.dy + r * 0.40), width: r * 0.52, height: r * 0.12),
      Paint()..color = const Color(0xFFFFB3C1).withValues(alpha: 0.28 * fade),
    );
  }

  void _paintWater(Canvas canvas, Size size, double fade) {
    final pose = _avatarPose('water_balloon', size, t);
    final hand = Offset(pose.center.dx + pose.size * 0.22, pose.center.dy - pose.size * 0.42);
    final impact = Offset(size.width / 2, size.height * 0.38);
    const water = Color(0xFF7DD3FC);

    if (t < 0.36) {
      final hold = t < 0.18;
      final u = hold ? 0.0 : Curves.easeInCubic.transform(((t - 0.18) / 0.16).clamp(0.0, 1.0));
      final start = hold ? hand : Offset(pose.center.dx + 18, pose.center.dy - pose.size * 0.55);
      final control = Offset(size.width * 0.58, size.height * 0.16);
      final pos = hold ? hand : _quad(start, control, impact, u);
      final scale = hold ? 0.78 : 0.78 + 1.62 * u;
      final squash = t > 0.32 ? 1.0 + 0.28 * ((t - 0.32) / 0.04).clamp(0.0, 1.0) : 1.0;
      _paintBalloon(canvas, pos, scale, fade, squash: squash, slosh: t);
    }

    if (t >= 0.34) {
      final splash = ((t - 0.34) / 0.12).clamp(0.0, 1.0);
      final settle = t > 0.92 ? (1 - ((t - 0.92) / 0.08).clamp(0.0, 1.0)) : 1.0;
      canvas.drawCircle(
        impact,
        12 + splash * size.shortestSide * 0.42,
        Paint()
          ..color = water.withValues(alpha: (1 - splash) * 0.62 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
      canvas.drawCircle(
        impact,
        8 + splash * 28,
        Paint()..color = water.withValues(alpha: (1 - splash) * 0.20 * fade),
      );
      for (var i = 0; i < 16; i++) {
        final a = i * math.pi / 8;
        final dist = 10 + splash * (36 + (i % 4) * 10);
        final p = Offset(impact.dx + math.cos(a) * dist, impact.dy + math.sin(a) * dist * 0.72);
        canvas.drawCircle(p, 1.6 + (i % 3) * 0.5, Paint()..color = water.withValues(alpha: (1 - splash) * 0.85 * fade));
      }
      if (splash < 0.92) {
        _paintLatexScraps(canvas, impact, splash, fade);
      }

      for (var i = 0; i < 16; i++) {
        final delay = 0.36 + (i % 6) * 0.012;
        final slideT = ((t - delay) / 0.56).clamp(0.0, 1.0);
        if (slideT <= 0) continue;
        final seed = i * 1.91;
        final x = impact.dx + math.sin(seed) * size.width * 0.40 + math.sin(slideT * 4 + i) * 4;
        final gravity = slideT * slideT;
        final y = impact.dy + 4 + slideT * 18 + gravity * (size.height * 0.70 + (i % 5) * 34);
        if (y > size.height + 18) continue;
        final w = 9.5 + (i % 4) * 2.2;
        final h = 13.5 + (i % 3) * 2.6 + slideT * 6;
        final dropRect = Rect.fromCenter(center: Offset(x, y), width: w, height: h);
        canvas.drawOval(
          dropRect.shift(const Offset(1.2, 1.6)),
          Paint()..color = const Color(0x6608141C).withValues(alpha: 0.22 * fade * settle),
        );
        canvas.drawOval(
          dropRect,
          Paint()
            ..shader = RadialGradient(
              center: const Alignment(-0.35, -0.45),
              colors: [
                const Color(0xFFFFFFFF).withValues(alpha: 0.94 * fade * settle),
                water.withValues(alpha: 0.38 * fade * settle),
                const Color(0xFFBAE6FD).withValues(alpha: 0.16 * fade * settle),
              ],
            ).createShader(dropRect),
        );
        canvas.drawOval(
          dropRect,
          Paint()
            ..color = const Color(0xFFD7F7FF).withValues(alpha: 0.55 * fade * settle)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1,
        );
        canvas.drawCircle(
          Offset(x - w * 0.18, y - h * 0.22),
          2.1,
          Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.86 * fade * settle),
        );
        canvas.drawLine(
          Offset(x, y - h * 0.55),
          Offset(x + math.sin(i.toDouble()) * 1.4, y - h * 1.35 - slideT * 16),
          Paint()
            ..color = water.withValues(alpha: 0.28 * fade * settle)
            ..strokeWidth = 1.4
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  void _paintBalloon(Canvas canvas, Offset c, double scale, double fade, {double squash = 1, double slosh = 0}) {
    const latex = Color(0xFFFF4D6D);
    const latexDeep = Color(0xFFC9184A);
    const water = Color(0xFF7DD3FC);
    final rect = Rect.fromCenter(center: c, width: 52 * scale * squash, height: 58 * scale / squash);
    canvas.drawOval(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.28, -0.36),
          colors: [
            const Color(0xFFFF8FA3).withValues(alpha: 0.88 * fade),
            latex.withValues(alpha: 0.82 * fade),
            latexDeep.withValues(alpha: 0.78 * fade),
          ],
        ).createShader(rect),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(rect.deflate(2.4 * scale)));
    final level = rect.top + rect.height * (0.40 + 0.05 * math.sin(slosh * math.pi * 6));
    final waterPath = Path()
      ..moveTo(rect.left, level)
      ..quadraticBezierTo(rect.center.dx, level + 6 * scale * math.sin(slosh * 14), rect.right, level)
      ..lineTo(rect.right, rect.bottom)
      ..lineTo(rect.left, rect.bottom)
      ..close();
    canvas.drawPath(
      waterPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            water.withValues(alpha: 0.72 * fade),
            const Color(0xFF38BDF8).withValues(alpha: 0.58 * fade),
          ],
        ).createShader(rect),
    );
    canvas.drawLine(
      Offset(rect.left + 4 * scale, level),
      Offset(rect.right - 4 * scale, level + 1.2 * scale * math.sin(slosh * 14)),
      Paint()
        ..color = const Color(0xFFE0F2FE).withValues(alpha: 0.70 * fade)
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
    canvas.drawOval(
      rect,
      Paint()
        ..color = const Color(0xFFFFD0D8).withValues(alpha: 0.70 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(c.dx - 9 * scale, c.dy - 13 * scale), width: 12 * scale, height: 7 * scale),
      Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.55 * fade),
    );
    final knotY = c.dy + 29 * scale / squash;
    final knot = Path()
      ..moveTo(c.dx - 4.2 * scale, knotY)
      ..lineTo(c.dx + 4.2 * scale, knotY)
      ..lineTo(c.dx + 2.2 * scale, knotY + 6.5 * scale)
      ..lineTo(c.dx - 2.2 * scale, knotY + 6.5 * scale)
      ..close();
    canvas.drawPath(knot, Paint()..color = latexDeep.withValues(alpha: 0.95 * fade));
    canvas.drawLine(
      Offset(c.dx, knotY + 6.5 * scale),
      Offset(c.dx, knotY + 16 * scale),
      Paint()
        ..color = latex.withValues(alpha: 0.85 * fade)
        ..strokeWidth = 1.5,
    );
  }

  void _paintLatexScraps(Canvas canvas, Offset impact, double splash, double fade) {
    const scraps = [
      Color(0xFFFF4D6D),
      Color(0xFFFF7A59),
      Color(0xFFE11D48),
      Color(0xFFFF4D6D),
      Color(0xFFFB7185),
      Color(0xFFFF6B81),
      Color(0xFFC9184A),
    ];
    for (var i = 0; i < scraps.length; i++) {
      final a = -1.15 + i * 0.88;
      final dist = 22 + splash * (52 + i * 11);
      final p = Offset(
        impact.dx + math.cos(a) * dist,
        impact.dy + math.sin(a) * dist * 0.78 + splash * splash * 28,
      );
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(a + splash * 3.4 + i * 0.35);
      final scrap = Path()
        ..moveTo(-9.0, -1.6)
        ..quadraticBezierTo(-2.2, -9.4, 10.4, -2.0)
        ..quadraticBezierTo(4.8, 8.6, -7.2, 5.2)
        ..close();
      canvas.drawPath(scrap, Paint()..color = scraps[i].withValues(alpha: (1 - splash * 0.55) * 0.96 * fade));
      canvas.drawPath(
        scrap,
        Paint()
          ..color = const Color(0xFFFFD0D8).withValues(alpha: (1 - splash * 0.55) * 0.50 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
      canvas.restore();
    }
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
      Paint()..color = Ark8Theme.amber.withValues(alpha: 0.04 * wrap * fade),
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
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0x22F3F5F8).withValues(alpha: 0.10 * fade),
            const Color(0x00000000),
          ],
        ).createShader(Offset.zero & size),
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
      Paint()..color = Ark8Theme.canvas.withValues(alpha: 0.16 * dim * (1 - release) * fade),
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
      oldDelegate.t != t || oldDelegate.winkId != winkId || oldDelegate.foreground != foreground;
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
    final first = _ease((t - 0.22) / 0.12);
    final second = _ease((t - 0.42) / 0.14);
    if (first <= 0 && second <= 0) return;

    final heal = t < 0.76 ? 1.0 : (1 - ((t - 0.76) / 0.22).clamp(0.0, 1.0));
    final fade = t < 0.10 ? t / 0.10 : (t > 0.90 ? (1 - t) / 0.10 : 1.0);
    final alpha = (0.35 + 0.65 * math.max(first, second)) * heal * fade;
    if (alpha <= 0.01) return;

    final origin = Offset(size.width / 2, size.height * 0.38);
    final reach = size.longestSide * 0.62;
    final grow = second > 0 ? second : first * 0.22;
    final length = grow * (0.28 + 0.72 * heal);

    _impact(canvas, origin, first, second, alpha);
    if (first > 0 && second <= 0.02) _hairlineStar(canvas, origin, first, alpha);
    _web(canvas, origin, reach, length, alpha, second);
    if (second > 0.08) _sparkles(canvas, origin, reach, second, alpha, heal);

    final hair = Paint()
      ..color = const Color(0xFFF4F7FB).withValues(alpha: 0.86 * alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final glow = Paint()
      ..color = const Color(0xFFD5DEE8).withValues(alpha: 0.38 * alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4);
    final specular = Paint()
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.55 * alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..strokeCap = StrokeCap.round;

    if (second > 0.02) {
      for (final crack in _cracks) {
        _stroke(canvas, origin, reach, crack, length, glow);
        _stroke(canvas, origin, reach, crack, length, hair);
        _stroke(canvas, origin, reach, crack, length, specular);
      }
    }
    if (second > 0.15) {
      for (final branch in _branches) {
        _stroke(canvas, origin, reach, branch, length, glow);
        _stroke(canvas, origin, reach, branch, length, hair);
        _stroke(canvas, origin, reach, branch, length, specular);
      }
    }

    _shards(canvas, origin, reach, length, alpha, second);
  }

  void _hairlineStar(Canvas canvas, Offset origin, double first, double alpha) {
    final hair = Paint()
      ..color = const Color(0xFFF4F7FB).withValues(alpha: 0.78 * first * alpha)
      ..strokeWidth = 1.05
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + 0.18;
      final len = 16 + first * (22 + (i % 3) * 8);
      canvas.drawLine(
        origin,
        Offset(origin.dx + math.cos(a) * len, origin.dy + math.sin(a) * len),
        hair,
      );
    }
  }

  void _sparkles(Canvas canvas, Offset origin, double reach, double second, double alpha, double heal) {
    final fly = Curves.easeOutCubic.transform(second);
    for (var i = 0; i < 18; i++) {
      final a = i * 0.72 + 0.3;
      final dist = 10 + fly * (28 + (i % 5) * 14);
      final p = Offset(
        origin.dx + math.cos(a) * dist,
        origin.dy + math.sin(a) * dist * 0.86 + fly * fly * (8 + i % 4),
      );
      canvas.drawCircle(
        p,
        1.1 + (i % 3) * 0.45,
        Paint()..color = const Color(0xFFF8FBFF).withValues(alpha: (1 - fly * 0.55) * 0.8 * alpha * heal),
      );
    }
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

double _knockTap(double t) {
  double hit(double center, double width) {
    final d = (t - center).abs();
    if (d >= width) return 0;
    return math.sin((1 - d / width) * math.pi / 2);
  }

  return math.max(hit(0.24, 0.055), hit(0.44, 0.06));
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
