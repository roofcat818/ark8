import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Signature ARK8 motion logo: ark prow settles upright while infinity rotates into 8.
class Ark8MotionLogo extends StatelessWidget {
  const Ark8MotionLogo({super.key, required this.progress, this.size = 196});

  final double progress;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _Ark8MotionPainter(progress.clamp(0.0, 1.0))),
    );
  }
}

class _Ark8MotionPainter extends CustomPainter {
  _Ark8MotionPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final settle = Curves.easeOutCubic.transform((t / 0.72).clamp(0.0, 1.0));
    final sheen = Curves.easeInOut.transform(((t - 0.42) / 0.38).clamp(0.0, 1.0));
    final gold = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: const [Color(0xFFFFE3A1), Color(0xFFE2A23B), Color(0xFFB07A22)],
      ).createShader(Offset.zero & size)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.055
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.save();
    canvas.translate(size.width * 0.34, size.height * 0.52);
    canvas.rotate((-0.55) * (1 - settle));
    final ark = Path()
      ..moveTo(-size.width * 0.16, size.height * 0.22)
      ..quadraticBezierTo(-size.width * 0.22, -size.height * 0.02, -size.width * 0.02, -size.height * 0.28)
      ..quadraticBezierTo(size.width * 0.02, -size.height * 0.08, -size.width * 0.02, size.height * 0.20)
      ..quadraticBezierTo(-size.width * 0.10, size.height * 0.26, -size.width * 0.16, size.height * 0.22);
    canvas.drawPath(ark, gold);
    canvas.restore();

    final glide = (1 - settle) * size.width * 0.16;
    canvas.save();
    canvas.translate(size.width * 0.64 + glide, size.height * 0.52);
    canvas.rotate((math.pi / 2) * (1 - settle));
    final eight = Path()
      ..addOval(Rect.fromCenter(center: Offset(0, -size.height * 0.11), width: size.width * 0.22, height: size.height * 0.20))
      ..addOval(Rect.fromCenter(center: Offset(0, size.height * 0.11), width: size.width * 0.24, height: size.height * 0.22));
    canvas.drawPath(eight, gold);
    canvas.restore();

    if (sheen > 0) {
      final shine = Paint()
        ..shader = LinearGradient(
          begin: Alignment(-1 + 2 * sheen, -1),
          end: Alignment(sheen, 1),
          colors: [
            const Color(0x00FFFFFF),
            const Color(0x66FFF4D2),
            const Color(0x00FFFFFF),
          ],
        ).createShader(Offset.zero & size)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.018
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(arkShifted(size, settle), shine);
    }
  }

  Path arkShifted(Size size, double settle) {
    final path = Path()
      ..moveTo(size.width * 0.18, size.height * 0.74)
      ..quadraticBezierTo(size.width * 0.12, size.height * 0.50, size.width * 0.32, size.height * 0.24);
    return path;
  }

  @override
  bool shouldRepaint(covariant _Ark8MotionPainter oldDelegate) => oldDelegate.t != t;
}

class Ark8MotionReveal extends StatefulWidget {
  const Ark8MotionReveal({super.key, required this.child, this.playOnResume = true});
  final Widget child;
  final bool playOnResume;

  @override
  State<Ark8MotionReveal> createState() => _Ark8MotionRevealState();
}

class _Ark8MotionRevealState extends State<Ark8MotionReveal> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
    _play();
  }

  void _play() {
    _visible = true;
    _controller.forward(from: 0).whenComplete(() {
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.playOnResume && state == AppLifecycleState.resumed) {
      setState(_play);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Ark8Theme.canvas,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (_visible)
            IgnorePointer(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final t = _controller.value;
                  final fade = t < 0.72 ? 1.0 : (1 - ((t - 0.72) / 0.28)).clamp(0.0, 1.0);
                  return Opacity(
                    opacity: fade,
                    child: ColoredBox(
                      color: const Color(0xFF0B0D11),
                      child: Center(
                        child: Ark8MotionLogo(progress: (t / 0.72).clamp(0.0, 1.0), size: 196),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
