import 'package:flutter/material.dart';

/// Unified scientific product design tokens for SMITH CHART.IO 3.0.
/// Uses a clean Navy / Neutral / Teal / Blue / Amber palette with accessible
/// contrast in both light and dark themes and colorblind-safe chart traces.
class AppTheme {
  // Brand & primary scientific accents
  static const Color navyDeep = Color(0xFF0B132B);
  static const Color navySurface = Color(0xFF141E38);
  static const Color navyElevated = Color(0xFF1E2B4D);

  static const Color lightBackground = Color(0xFFF4F7FA);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceAlt = Color(0xFFE9EFF6);

  static const Color tealPrimaryLight = Color(0xFF007EA7);
  static const Color tealPrimaryDark = Color(0xFF2EC4B6);
  static const Color engineeringBlue = Color(0xFF2563EB);
  static const Color amberWarning = Color(0xFFD97706);
  static const Color amberWarningDark = Color(0xFFF59E0B);

  // Legacy-compatible accent constants updated to refined scientific tones.
  static const Color primaryCyan = Color(0xFF0EA5E9);
  static const Color primaryPink = Color(0xFFD97706);

  static Color primary(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? tealPrimaryDark
        : tealPrimaryLight;
  }

  static Color accentBlue(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF60A5FA)
        : engineeringBlue;
  }

  static Color warning(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? amberWarningDark
        : amberWarning;
  }

  static Color background(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? navyDeep
        : lightBackground;
  }

  static Color surface(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? navySurface
        : lightSurface;
  }

  static Color surfaceVariant(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? navyElevated
        : lightSurfaceAlt;
  }

  static Color textPrimary(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFF1F5F9)
        : const Color(0xFF0F172A);
  }

  static Color textSecondary(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF475569);
  }

  static Color textMuted(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);
  }

  static Color border(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF334155)
        : const Color(0xFFCBD5E1);
  }

  static Color borderSubtle(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF1E293B)
        : const Color(0xFFE2E8F0);
  }

  static Color danger(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFF87171)
        : const Color(0xFFDC2626);
  }

  static Color success(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF10B981)
        : const Color(0xFF059669);
  }

  /// Colorblind-safe Okabe-Ito inspired scientific chart trace palette.
  static List<Color> chartTraces({bool colorblindSafe = false}) {
    if (colorblindSafe) {
      return const [
        Color(0xFF0072B2), // Blue
        Color(0xFFE69F00), // Orange
        Color(0xFF009E73), // Bluish green
        Color(0xFFCC79A7), // Reddish purple
        Color(0xFFD55E00), // Vermilion
      ];
    }
    return const [
      Color(0xFF0284C7), // Teal-blue
      Color(0xFFD97706), // Amber
      Color(0xFF059669), // Emerald
      Color(0xFF7C3AED), // Indigo
      Color(0xFFE11D48), // Rose
    ];
  }

  static ThemeData lightTheme() {
    const scheme = ColorScheme.light(
      primary: tealPrimaryLight,
      onPrimary: Colors.white,
      secondary: engineeringBlue,
      onSecondary: Colors.white,
      tertiary: amberWarning,
      surface: lightSurface,
      onSurface: Color(0xFF0F172A),
      error: Color(0xFFDC2626),
      outline: Color(0xFFCBD5E1),
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      fontFamilyFallback: const ['NotoSansMath', 'NotoSansTamil'],
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: lightBackground,
      cardTheme: CardThemeData(
        color: lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: navyDeep,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: tealPrimaryLight, width: 2),
        ),
      ),
    );
  }

  static ThemeData darkTheme() {
    const scheme = ColorScheme.dark(
      primary: tealPrimaryDark,
      onPrimary: navyDeep,
      secondary: Color(0xFF60A5FA),
      onSecondary: navyDeep,
      tertiary: amberWarningDark,
      surface: navySurface,
      onSurface: Color(0xFFF1F5F9),
      error: Color(0xFFF87171),
      outline: Color(0xFF334155),
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      fontFamilyFallback: const ['NotoSansMath', 'NotoSansTamil'],
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: navyDeep,
      cardTheme: CardThemeData(
        color: navySurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Color(0xFF334155)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF080F24),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFF334155)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: tealPrimaryDark, width: 2),
        ),
      ),
    );
  }
}
