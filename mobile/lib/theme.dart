import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const double kWideBreakpoint = 760;
const double kSidebarWidth = 360;
const double kFormMaxWidth = 500;
const Color kSidebarDivider = Color(0xFF1C222D);

bool isWideLayout(BuildContext context) => MediaQuery.sizeOf(context).width >= kWideBreakpoint;

class Ark8FormFrame extends StatelessWidget {
  const Ark8FormFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!isWideLayout(context)) return child;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kFormMaxWidth),
        child: child,
      ),
    );
  }
}

class Ark8Palette {
  const Ark8Palette({
    required this.id,
    required this.canvas,
    required this.surface,
    required this.surfaceAlt,
    required this.line,
    required this.accent,
    required this.accentDim,
    required this.onAccent,
  });

  final String id;
  final Color canvas;
  final Color surface;
  final Color surfaceAlt;
  final Color line;
  final Color accent;
  final Color accentDim;
  final Color onAccent;
}

const ark8Palettes = <String, Ark8Palette>{
  'obsidian_amber': Ark8Palette(
    id: 'obsidian_amber',
    canvas: Color(0xFF0B0D11),
    surface: Color(0xFF141820),
    surfaceAlt: Color(0xFF1A1F29),
    line: Color(0xFF252C38),
    accent: Color(0xFFE2A23B),
    accentDim: Color(0xFF8A6A2A),
    onAccent: Color(0xFF1A1408),
  ),
  'night_sapphire': Ark8Palette(
    id: 'night_sapphire',
    canvas: Color(0xFF06101F),
    surface: Color(0xFF0E1C33),
    surfaceAlt: Color(0xFF163056),
    line: Color(0xFF2A4A78),
    accent: Color(0xFF7EB0FF),
    accentDim: Color(0xFF3A649E),
    onAccent: Color(0xFF041018),
  ),
  'emerald_dark': Ark8Palette(
    id: 'emerald_dark',
    canvas: Color(0xFF06140F),
    surface: Color(0xFF0E241C),
    surfaceAlt: Color(0xFF16382C),
    line: Color(0xFF2A5A46),
    accent: Color(0xFF5ED6A0),
    accentDim: Color(0xFF2F7A58),
    onAccent: Color(0xFF04110C),
  ),
  'burgundy_velvet': Ark8Palette(
    id: 'burgundy_velvet',
    canvas: Color(0xFF18080E),
    surface: Color(0xFF2A1018),
    surfaceAlt: Color(0xFF3C1824),
    line: Color(0xFF5A2A38),
    accent: Color(0xFFE08A98),
    accentDim: Color(0xFF8A4454),
    onAccent: Color(0xFF1A0C10),
  ),
  'oled_black': Ark8Palette(
    id: 'oled_black',
    canvas: Color(0xFF000000),
    surface: Color(0xFF0C0C0C),
    surfaceAlt: Color(0xFF141414),
    line: Color(0xFF242424),
    accent: Color(0xFFE2A23B),
    accentDim: Color(0xFF8A6A2A),
    onAccent: Color(0xFF1A1408),
  ),
};

/// Matte charcoal luxury: deep canvas, slate surfaces, warm amber accent.
class Ark8Theme {
  static Color canvas = const Color(0xFF0B0D11);
  static Color obsidian = canvas;
  static Color surface = const Color(0xFF141820);
  static Color surfaceAlt = const Color(0xFF1A1F29);
  static Color line = const Color(0xFF252C38);
  static Color amber = const Color(0xFFE2A23B);
  static Color phosphor = amber;
  static Color phosphorDim = const Color(0xFF8A6A2A);
  static Color green = amber;
  static Color greenDim = phosphorDim;
  static const emerald = Color(0xFF4ADE80);
  static const text = Color(0xFFF3F5F8);
  static const muted = Color(0xFF8E97A6);
  static const timestamp = Color(0xFF616B7A);
  static const delivered = Color(0xFF9AA6B8);
  static const notDelivered = Color(0xFFE06C75);
  static const danger = Color(0xFFD36A5C);
  static Color bubbleOut = const Color(0xFF1A1F29);
  static Color bubbleIn = const Color(0xFF141820);
  static Color onAccent = const Color(0xFF1A1408);
  static String paletteId = 'obsidian_amber';

  static void applyPalette(String id) {
    final palette = ark8Palettes[id] ?? ark8Palettes['obsidian_amber']!;
    paletteId = palette.id;
    canvas = palette.canvas;
    obsidian = palette.canvas;
    surface = palette.surface;
    surfaceAlt = palette.surfaceAlt;
    line = palette.line;
    amber = palette.accent;
    phosphor = palette.accent;
    phosphorDim = palette.accentDim;
    green = palette.accent;
    greenDim = palette.accentDim;
    bubbleOut = palette.surfaceAlt;
    bubbleIn = palette.surface;
    onAccent = palette.onAccent;
  }

  static const mono = TextStyle(
    fontFamily: 'Roboto',
    fontFeatures: [FontFeature.tabularFigures()],
    letterSpacing: 0.4,
  );

  static ThemeData dark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: 'Roboto',
      scaffoldBackgroundColor: canvas,
      colorScheme: ColorScheme.dark(
        primary: amber,
        secondary: amber,
        surface: surface,
        error: danger,
        onPrimary: onAccent,
        onSurface: text,
      ),
    );
    const card = BorderRadius.all(Radius.circular(18));
    const pill = BorderRadius.all(Radius.circular(24));
    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.4,
          color: text,
        ),
      ),
      dividerColor: line,
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: card,
          side: BorderSide(color: line, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: amber,
          foregroundColor: onAccent,
          shape: const RoundedRectangleBorder(borderRadius: pill),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: Ark8FadeSlideTransitionsBuilder(),
          TargetPlatform.android: Ark8FadeSlideTransitionsBuilder(),
          TargetPlatform.macOS: Ark8FadeSlideTransitionsBuilder(),
          TargetPlatform.windows: Ark8FadeSlideTransitionsBuilder(),
          TargetPlatform.linux: Ark8FadeSlideTransitionsBuilder(),
        },
      ),
      canvasColor: canvas,
      scaffoldBackgroundColor: canvas,
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: amber.withValues(alpha: 0.22),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? amber : muted);
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceAlt,
        hintStyle: const TextStyle(color: muted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: pill,
          borderSide: BorderSide(color: line, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: pill,
          borderSide: BorderSide(color: line, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: pill,
          borderSide: BorderSide(color: amber, width: 1),
        ),
      ),
    );
  }
}

class Ark8FadeSlideTransitionsBuilder extends PageTransitionsBuilder {
  const Ark8FadeSlideTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return ColoredBox(
      color: Ark8Theme.canvas,
      child: FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0.035, 0), end: Offset.zero).animate(curved),
          child: child,
        ),
      ),
    );
  }
}

class Ark8Emblem extends StatelessWidget {
  const Ark8Emblem({super.key, this.size = 168});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/icon/ark8_icon.png',
      width: size,
      height: size,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
    );
  }
}

class Ark8Wordmark extends StatelessWidget {
  const Ark8Wordmark({super.key, this.size = 22});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Text(
      'ARK8',
      style: TextStyle(
        fontFamily: 'Roboto',
        fontSize: size,
        fontWeight: FontWeight.w700,
        letterSpacing: 2.4,
        color: Ark8Theme.text,
      ),
    );
  }
}
