import 'package:material_ui/material_ui.dart';

class AppColors {
  static const Color primaryColor = Color.fromRGBO(162, 29, 19, 1);
  static const Color primaryAccent = Color.fromRGBO(120, 14, 14, 1);
  static const Color successColor = Color.fromRGBO(9, 149, 110, 1);
  static const Color highlightColor = Color.fromRGBO(212, 172, 13, 1);
}

/// Colors that differ between light and dark mode.
class _Palette {
  const _Palette({
    required this.background,
    required this.surface,
    required this.title,
    required this.text,
  });

  final Color background;
  final Color surface;
  final Color title;
  final Color text;
}

const _dark = _Palette(
  background: Color.fromRGBO(35, 35, 35, 1),
  surface: Color.fromRGBO(45, 45, 45, 1),
  title: Color.fromRGBO(200, 200, 200, 1),
  text: Color.fromRGBO(150, 150, 150, 1),
);

const _light = _Palette(
  background: Color.fromRGBO(240, 240, 240, 1),
  surface: Color.fromRGBO(255, 255, 255, 1),
  title: Color.fromRGBO(40, 40, 40, 1),
  text: Color.fromRGBO(80, 80, 80, 1),
);

final ThemeData darkTheme = _buildTheme(Brightness.dark, _dark);
final ThemeData lightTheme = _buildTheme(Brightness.light, _light);

ThemeData _buildTheme(Brightness brightness, _Palette p) {
  final isDark = brightness == Brightness.dark;
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primaryColor,
      brightness: brightness,
    ),

    scaffoldBackgroundColor: p.background,

    appBarTheme: AppBarTheme(
      backgroundColor: p.surface,
      foregroundColor: p.text,
      surfaceTintColor: Colors.transparent,
      centerTitle: true,
    ),

    iconTheme: IconThemeData(color: p.text),

    textTheme: TextTheme(
      bodyMedium: TextStyle(
        color: p.text,
        fontSize: 16,
        letterSpacing: 1,
      ),
      headlineMedium: TextStyle(
        color: p.title,
        fontSize: 16,
        fontWeight: FontWeight.bold,
        letterSpacing: 1,
      ),
      titleMedium: TextStyle(
        color: p.title,
        fontSize: 18,
        fontWeight: FontWeight.bold,
        letterSpacing: 2,
      ),
    ),

    cardTheme: CardThemeData(
      color: isDark ? p.surface.withValues(alpha: 0.5) : p.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(),
      shadowColor: Colors.transparent,
      margin: const EdgeInsets.only(bottom: 16),
    ),
  );
}
