import 'package:flutter/material.dart';

/// The app's icy winter look. Alerts keep their own plain red and yellow.
class AppColors {
  static const navy = Color(0xFF0B1733);
  static const slate = Color(0xFF46556F);
  static const blue = Color(0xFF1A73E8);
  static const ice = Color(0xFFA6D2F9);
  static const iceLight = Color(0xFFD7ECFF);
  static const panel = Color(0xFFF4FAFF);
  static const line = Color(0xFFC9DCF0);
}

/// The map screen follows the look of everyday maps apps, so it feels familiar.
class MapColors {
  static const blue = Color(0xFF1A73E8);
  static const route = Color(0xFF4285F4);
  static const routeEdge = Color(0xFF1967D2);
  static const pin = Color(0xFFEA4335);
  static const green = Color(0xFF188038);
  static const danger = Color(0xFFD93025);
  static const warning = Color(0xFFB06000);
  static const text = Color(0xFF202124);
  static const textMuted = Color(0xFF5F6368);
  static const line = Color(0xFFDADCE0);
}

/// Alert colours mean the same everywhere: pop-up, status card and map.
enum AlertLook {
  crash(Color(0xFFC40000), Colors.white),
  caution(Color(0xFFF2B705), Colors.black),
  headsUp(AppColors.blue, Colors.white),
  clear(Color(0xFF14803A), Colors.white),
  offline(AppColors.slate, Colors.white);

  const AlertLook(this.background, this.foreground);

  final Color background;
  final Color foreground;
}

/// For titles. Everything else uses Inter.
const headingFont = 'Unbounded';

ThemeData buildTheme() {
  const buttonShape = StadiumBorder();
  const buttonText = TextStyle(fontFamily: 'Inter', fontSize: 18, fontWeight: FontWeight.w600);
  return ThemeData(
    fontFamily: 'Inter',
    scaffoldBackgroundColor: AppColors.panel,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.blue,
      primary: AppColors.blue,
      onSurface: AppColors.navy,
      onSurfaceVariant: AppColors.slate,
      surface: AppColors.panel,
    ),
    appBarTheme: const AppBarTheme(
      foregroundColor: AppColors.navy,
      titleTextStyle: TextStyle(
        fontFamily: headingFont,
        fontSize: 22,
        fontWeight: FontWeight.w800,
        color: AppColors.navy,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: buttonShape, textStyle: buttonText),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: buttonShape,
        textStyle: buttonText,
        foregroundColor: AppColors.navy,
        backgroundColor: Colors.white,
        side: const BorderSide(color: AppColors.line),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: Colors.white,
      foregroundColor: AppColors.blue,
    ),
  );
}
