// flutter/material.dart is deprecated since Flutter 3.47; material_ui would raise the >=3.44 floor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

const Color coral = Color(0xFFD97757);
const Color _charcoal = Color(0xFF181715);
const Color _cream = Color(0xFFFAF9F5);

/// Coral that is readable as text: deeper on cream, lighter on charcoal.
Color accentInk(BuildContext context) => isDark(context) ? const Color(0xFFE89377) : const Color(0xFF9C4126);

bool isDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

/// The app's colours and its one type scale. Sheet bodies read these too, so a
/// sheet opened with `dark: true` needs the dark variant around its body.
ThemeData exampleTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final ink = dark ? _cream : const Color(0xFF1F1D1A);
  final muted = dark ? const Color(0xFFB0ADA6) : const Color(0xFF625E57);
  final accent = dark ? const Color(0xFFE89377) : const Color(0xFF9C4126);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: coral,
    // White on coral is only 3:1.
    onPrimary: _charcoal,
    secondary: coral,
    onSecondary: _charcoal,
    error: dark ? const Color(0xFFF2B8B5) : const Color(0xFFB3261E),
    onError: dark ? const Color(0xFF601410) : Colors.white,
    surface: dark ? _charcoal : _cream,
    onSurface: ink,
    onSurfaceVariant: muted,
    surfaceContainerLow: dark ? const Color(0xFF1F1E1B) : const Color(0xFFFFFDF9),
    surfaceContainer: dark ? const Color(0xFF282623) : const Color(0xFFF0ECE3),
    outline: dark ? const Color(0xFF8F8B83) : const Color(0xFF807B72),
    outlineVariant: dark ? const Color(0xFF34312D) : const Color(0xFFE4DED3),
  );
  const buttonShape = StadiumBorder();
  const buttonSize = Size(64, 50);
  const buttonText = TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.2);
  return ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? const Color(0xFF100F0E) : const Color(0xFFF3F0E8),
    dividerColor: scheme.outlineVariant,
    splashFactory: NoSplash.splashFactory,
    textTheme: TextTheme(
      headlineLarge: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: ink),
      titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: ink),
      // List titles and text fields.
      bodyLarge: TextStyle(fontSize: 16, letterSpacing: -0.3, color: ink),
      bodyMedium: TextStyle(fontSize: 15, height: 1.35, letterSpacing: -0.2, color: ink),
      bodySmall: TextStyle(fontSize: 13, height: 1.3, letterSpacing: 0, color: muted),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      subtitleTextStyle: TextStyle(fontSize: 13, letterSpacing: 0, color: muted),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: InputBorder.none,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      labelStyle: TextStyle(letterSpacing: -0.3, color: muted),
      floatingLabelStyle: TextStyle(letterSpacing: -0.3, color: accent),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: buttonShape, minimumSize: buttonSize, textStyle: buttonText),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: buttonShape,
        minimumSize: buttonSize,
        textStyle: buttonText,
        foregroundColor: ink,
        side: BorderSide(color: scheme.outline),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: accent, minimumSize: const Size(64, 44), textStyle: buttonText),
    ),
  );
}
