import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Minimal dark Arcade-Noir: obsidian surfaces, 1px rules, one phosphor accent.
class Ark8Theme {
  static const obsidian = Color(0xFF070908);
  static const surface = Color(0xFF101412);
  static const surfaceAlt = Color(0xFF171C19);
  static const line = Color(0xFF2C3530);
  static const phosphor = Color(0xFF7CFF9A);
  static const phosphorDim = Color(0xFF3D8A52);
  static const green = phosphor;
  static const greenDim = phosphorDim;
  static const text = Color(0xFFE8EEE6);
  static const muted = Color(0xFF8B9588);
  static const danger = Color(0xFFD36A5C);
  static const bubbleOut = Color(0xFF142418);
  static const bubbleIn = Color(0xFF161B18);

  static const mono = TextStyle(
    fontFamily: 'monospace',
    fontFeatures: [FontFeature.tabularFigures()],
    letterSpacing: 0.6,
  );

  static ThemeData dark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: obsidian,
      colorScheme: const ColorScheme.dark(
        primary: phosphor,
        secondary: phosphor,
        surface: surface,
        error: danger,
        onPrimary: Color(0xFF07110A),
        onSurface: text,
      ),
    );
    const sharp = BorderRadius.all(Radius.circular(2));
    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: obsidian,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        shape: Border(bottom: BorderSide(color: line, width: 1)),
        titleTextStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: 3.0,
          color: text,
        ),
      ),
      dividerColor: line,
      dividerTheme: const DividerThemeData(color: line, thickness: 1, space: 1),
      cardTheme: const CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: sharp,
          side: BorderSide(color: line, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: phosphor,
          foregroundColor: const Color(0xFF07110A),
          shape: const RoundedRectangleBorder(borderRadius: sharp),
        ),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: surfaceAlt,
        hintStyle: TextStyle(color: muted),
        border: OutlineInputBorder(
          borderRadius: sharp,
          borderSide: BorderSide(color: line, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: sharp,
          borderSide: BorderSide(color: line, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: sharp,
          borderSide: BorderSide(color: phosphor, width: 1),
        ),
      ),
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
        fontWeight: FontWeight.w800,
        letterSpacing: 3.6,
        color: Ark8Theme.text,
      ),
    );
  }
}
