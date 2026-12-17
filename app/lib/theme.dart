import 'package:flutter/material.dart';

/// The app's icy winter look. Alerts keep their own plain red and yellow.
class AppColors {
  static const navy = Color(0xFF0B1733);
  static const slate = Color(0xFF46556F);
  static const blue = Color(0xFF1D4FAE);
  static const ice = Color(0xFFA6D2F9);
  static const iceLight = Color(0xFFD7ECFF);
  static const panel = Color(0xFFF4FAFF);
  static const line = Color(0xFFC9DCF0);
}

/// For titles. Everything else uses Inter.
const headingFont = 'Unbounded';

ThemeData buildTheme() {
  const buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10)));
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
