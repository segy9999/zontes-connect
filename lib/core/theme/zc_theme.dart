import 'package:flutter/material.dart';

abstract final class ZcColors {
  static const bg = Color(0xFF090B0E);
  static const card = Color(0xFF14181E);
  static const card2 = Color(0xFF1C222B);
  static const line = Color(0xFF2C3440);
  static const red = Color(0xFFFF2D2D);
  static const redDeep = Color(0xFFB11212);
  static const gold = Color(0xFFF5C451);
  static const text = Color(0xFFF4F6F8);
  static const sub = Color(0xFF9AA3B2);
  static const ok = Color(0xFF3DDC97);
}

ThemeData zcTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: ZcColors.bg,
    fontFamily: 'Segoe UI',
  );
  return base.copyWith(
    colorScheme: const ColorScheme.dark(
      primary: ZcColors.red,
      secondary: ZcColors.gold,
      surface: ZcColors.card,
      onSurface: ZcColors.text,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: ZcColors.text,
      elevation: 0,
      centerTitle: false,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: ZcColors.card2,
      contentTextStyle: const TextStyle(color: ZcColors.text),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ZcColors.card2,
      labelStyle: const TextStyle(color: ZcColors.sub),
      helperStyle: const TextStyle(color: ZcColors.sub),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: ZcColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: ZcColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: ZcColors.red),
      ),
    ),
  );
}
