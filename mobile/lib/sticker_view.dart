import 'package:material_ui/material_ui.dart';
import 'crypto/sticker.dart';
import 'theme.dart';

class Ark8Sticker extends StatelessWidget {
  const Ark8Sticker({super.key, required this.stickerId, this.size = 72});
  final String stickerId;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _StickerPainter(stickerId),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Text(
            stickerLabel(stickerId).toUpperCase(),
            style: Ark8Theme.mono.copyWith(color: Ark8Theme.phosphor, fontSize: 8, letterSpacing: 0.8),
          ),
        ),
      ),
    );
  }
}

class _StickerPainter extends CustomPainter {
  _StickerPainter(this.id);
  final String id;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = Ark8Theme.phosphor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final fill = Paint()..color = Ark8Theme.phosphor.withValues(alpha: 0.12);
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(2));
    canvas.drawRRect(r, fill);
    canvas.drawRRect(r, stroke..color = Ark8Theme.line);
    stroke.color = Ark8Theme.phosphor;

    final cx = size.width / 2;
    final cy = size.height / 2 - 4;
    switch (id) {
      case 'ark':
        final hull = Path()
          ..moveTo(cx - 22, cy + 6)
          ..lineTo(cx + 22, cy + 6)
          ..lineTo(cx + 14, cy + 16)
          ..lineTo(cx - 14, cy + 16)
          ..close();
        canvas.drawPath(hull, stroke);
        canvas.drawRect(Rect.fromCenter(center: Offset(cx, cy - 4), width: 18, height: 12), stroke);
        break;
      case 'eight':
        canvas.drawCircle(Offset(cx, cy - 8), 8, stroke);
        canvas.drawCircle(Offset(cx, cy + 8), 10, stroke);
        break;
      case 'phosphor':
        canvas.drawCircle(Offset(cx, cy), 12, stroke);
        canvas.drawCircle(Offset(cx, cy), 4, fill..color = Ark8Theme.phosphor);
        break;
      case 'pin':
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx, cy), width: 36, height: 16), const Radius.circular(2)),
          stroke,
        );
        break;
      case 'wipe':
        canvas.drawLine(Offset(cx - 14, cy - 10), Offset(cx + 14, cy + 10), stroke);
        canvas.drawLine(Offset(cx + 14, cy - 10), Offset(cx - 14, cy + 10), stroke);
        break;
      case 'relay':
        canvas.drawCircle(Offset(cx - 12, cy), 5, stroke);
        canvas.drawCircle(Offset(cx + 12, cy), 5, stroke);
        canvas.drawLine(Offset(cx - 7, cy), Offset(cx + 7, cy), stroke);
        break;
      case 'sanctuary':
        final roof = Path()
          ..moveTo(cx, cy - 16)
          ..lineTo(cx + 18, cy)
          ..lineTo(cx - 18, cy)
          ..close();
        canvas.drawPath(roof, stroke);
        canvas.drawRect(Rect.fromLTWH(cx - 12, cy, 24, 14), stroke);
        break;
      default:
        canvas.drawCircle(Offset(cx, cy), 14, stroke);
        canvas.drawLine(Offset(cx - 8, cy), Offset(cx + 8, cy), stroke);
    }
  }

  @override
  bool shouldRepaint(covariant _StickerPainter oldDelegate) => oldDelegate.id != id;
}
