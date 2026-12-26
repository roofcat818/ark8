import 'package:material_ui/material_ui.dart';

class ChatLook {
  const ChatLook({
    required this.id,
    required this.accent,
    required this.canvas,
    required this.bubbleOut,
    required this.bubbleIn,
    required this.glow,
  });

  final String id;
  final Color accent;
  final Color canvas;
  final Color bubbleOut;
  final Color bubbleIn;
  final Color glow;
}

const chatLooks = <String, ChatLook>{
  'amber': ChatLook(
    id: 'amber',
    accent: Color(0xFFE2A23B),
    canvas: Color(0xFF0B0D11),
    bubbleOut: Color(0xFF1C1812),
    bubbleIn: Color(0xFF141820),
    glow: Color(0x33E2A23B),
  ),
  'sapphire': ChatLook(
    id: 'sapphire',
    accent: Color(0xFF6F8FBF),
    canvas: Color(0xFF070B14),
    bubbleOut: Color(0xFF152033),
    bubbleIn: Color(0xFF10182A),
    glow: Color(0x336F8FBF),
  ),
  'emerald': ChatLook(
    id: 'emerald',
    accent: Color(0xFF6FAF8E),
    canvas: Color(0xFF0A0E0D),
    bubbleOut: Color(0xFF15211C),
    bubbleIn: Color(0xFF121816),
    glow: Color(0x336FAF8E),
  ),
  'burgundy': ChatLook(
    id: 'burgundy',
    accent: Color(0xFFB56B78),
    canvas: Color(0xFF100C0E),
    bubbleOut: Color(0xFF24181C),
    bubbleIn: Color(0xFF1A1417),
    glow: Color(0x33B56B78),
  ),
  'oled': ChatLook(
    id: 'oled',
    accent: Color(0xFFD7D2C8),
    canvas: Color(0xFF000000),
    bubbleOut: Color(0xFF161616),
    bubbleIn: Color(0xFF0E0E0E),
    glow: Color(0x33D7D2C8),
  ),
};

ChatLook resolveChatLook(String? id) => chatLooks[id] ?? chatLooks['amber']!;

class ChatThemeBackdrop extends StatelessWidget {
  const ChatThemeBackdrop({super.key, required this.look, required this.child});
  final ChatLook look;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            look.canvas,
            Color.lerp(look.canvas, look.accent, 0.08)!,
            look.canvas,
          ],
        ),
      ),
      child: CustomPaint(
        painter: _ChatPatternPainter(look),
        child: child,
      ),
    );
  }
}

class _ChatPatternPainter extends CustomPainter {
  _ChatPatternPainter(this.look);
  final ChatLook look;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = look.accent.withValues(alpha: 0.045)
      ..strokeWidth = 1;
    const step = 28.0;
    for (var x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x + size.height, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ChatPatternPainter oldDelegate) => oldDelegate.look.id != look.id;
}
