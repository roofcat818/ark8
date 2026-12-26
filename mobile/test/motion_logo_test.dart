import 'package:ark8/ark8_motion_logo.dart';
import 'package:ark8/chat_theme.dart';
import 'package:ark8/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('motion logo paints ark and 8 across the 0.9s reveal', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: Ark8Theme.dark(),
        home: const Ark8MotionReveal(
          playOnResume: false,
          child: SizedBox.expand(),
        ),
      ),
    );
    expect(find.byType(Ark8MotionLogo), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.byType(Ark8MotionLogo), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.byType(Ark8MotionLogo), findsNothing);
  });

  test('chat looks stay matte and distinct', () {
    expect(chatLooks.keys, containsAll(['amber', 'sapphire', 'emerald', 'burgundy', 'oled']));
    expect(resolveChatLook('sapphire').canvas.toARGB32(), 0xFF06101F);
    expect(resolveChatLook('emerald').canvas.toARGB32(), isNot(resolveChatLook('amber').canvas.toARGB32()));
    expect(resolveChatLook('burgundy').bubbleOut.toARGB32(), isNot(resolveChatLook('oled').bubbleOut.toARGB32()));
    expect(resolveChatLook(null).id, 'amber');
  });
}
