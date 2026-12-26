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

/// Matte charcoal luxury: deep canvas, slate surfaces, warm amber accent.
class Ark8Theme {
  static const canvas = Color(0xFF0B0D11);
  static const obsidian = canvas;
  static const surface = Color(0xFF141820);
  static const surfaceAlt = Color(0xFF1A1F29);
  static const line = Color(0xFF252C38);
  static const amber = Color(0xFFE2A23B);
  static const phosphor = amber;
  static const phosphorDim = Color(0xFF8A6A2A);
  static const green = amber;
  static const greenDim = phosphorDim;
  static const emerald = Color(0xFF4ADE80);
  static const text = Color(0xFFF3F5F8);
  static const muted = Color(0xFF8E97A6);
  static const timestamp = Color(0xFF616B7A);
  static const danger = Color(0xFFD36A5C);
  static const bubbleOut = Color(0xFF1A1F29);
  static const bubbleIn = Color(0xFF141820);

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
      colorScheme: const ColorScheme.dark(
        primary: amber,
        secondary: amber,
        surface: surface,
        error: danger,
        onPrimary: Color(0xFF1A1408),
        onSurface: text,
      ),
    );
    const card = BorderRadius.all(Radius.circular(18));
    const pill = BorderRadius.all(Radius.circular(24));
    return base.copyWith(
      appBarTheme: const AppBarTheme(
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
      dividerTheme: const DividerThemeData(color: line, thickness: 1, space: 1),
      cardTheme: const CardThemeData(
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
          foregroundColor: const Color(0xFF1A1408),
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
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: surfaceAlt,
        hintStyle: TextStyle(color: muted),
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
