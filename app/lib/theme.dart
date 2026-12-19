import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

class AppColors {
  static const navy = Color(0xFF0B1733);
  static const slate = Color(0xFF46556F);
}

/// Calm iOS-style colours, so that only danger stands out.
/// These are Apple's higher-contrast versions, readable in daylight.
class MapColors {
  static const blue = Color(0xFF0066E6);
  static const route = Color(0xFF2F8BFF);
  static const routeEdge = Color(0xFF0058C7);
  static const pin = Color(0xFFD70015);
  static const green = Color(0xFF248A3D);
  static const switchOn = Color(0xFF34C759);
  static const danger = Color(0xFFD70015);
  static const warning = Color(0xFFB25000);
  static const text = Color(0xFF000000);
  static const textMuted = Color(0xFF636368);

  /// Behind grouped white sections.
  static const grouped = Color(0xFFF2F2F7);

  /// For text fields and disabled buttons.
  static const fill = Color(0xFFEEEEF0);
  static const line = Color(0xFFD1D1D6);
}

/// Alert colours mean the same everywhere: pop-up, status card and map.
enum AlertLook {
  crash(Color(0xFFC40000), Colors.white),
  caution(Color(0xFFF2B705), Colors.black),
  headsUp(MapColors.blue, Colors.white),
  clear(Color(0xFF1F7A36), Colors.white),
  offline(AppColors.slate, Colors.white);

  const AlertLook(this.background, this.foreground);

  final Color background;
  final Color foreground;
}

/// For the app name only. Everything else uses Inter.
const brandFont = 'Unbounded';

const controlRadius = 14.0;
const cardRadius = 18.0;
const sheetShape = BorderRadius.vertical(top: Radius.circular(28));
const floatingShadow = Color(0x40000000);

/// Digits of equal width, so changing numbers do not jump about.
const evenDigits = [FontFeature.tabularFigures()];

ThemeData buildTheme() {
  return ThemeData(
    fontFamily: 'Inter',
    scaffoldBackgroundColor: MapColors.grouped,
    splashFactory: NoSplash.splashFactory,
    colorScheme: ColorScheme.fromSeed(
      seedColor: MapColors.blue,
      primary: MapColors.blue,
      onSurface: MapColors.text,
      onSurfaceVariant: MapColors.textMuted,
      surface: Colors.white,
      error: MapColors.danger,
    ),
    textTheme: const TextTheme(
      bodyLarge: TextStyle(fontSize: 17, letterSpacing: -0.2, height: 1.35),
      bodyMedium: TextStyle(fontSize: 16, letterSpacing: -0.2, height: 1.35),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: CupertinoPageTransitionsBuilder()},
    ),
    appBarTheme: const AppBarTheme(
      centerTitle: true,
      backgroundColor: MapColors.grouped,
      surfaceTintColor: Colors.transparent,
      foregroundColor: MapColors.blue,
      titleTextStyle: TextStyle(
        fontFamily: 'Inter',
        fontSize: 18,
        letterSpacing: -0.3,
        fontWeight: FontWeight.w600,
        color: MapColors.text,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(controlRadius)),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 17,
          letterSpacing: -0.3,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: Colors.white,
      foregroundColor: MapColors.blue,
      elevation: 3,
      extendedTextStyle: TextStyle(
        fontFamily: 'Inter',
        fontSize: 17,
        letterSpacing: -0.3,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
