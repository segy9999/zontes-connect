import 'package:flutter/material.dart';

abstract final class ZcColors {
  static const bg = Color(0xFF020814);
  static const card = Color(0xFF0A1730);
  static const card2 = Color(0xFF06101F);
  static const line = Color(0xFF163A66);
  static const red = Color(0xFFFF2D2D);
  static const redDeep = Color(0xFFB11212);
  static const gold = Color(0xFFF5C451);
  static const text = Color(0xFFFFFFFF);
  static const sub = Color(0xFF91A4C4);
  static const ok = Color(0xFF21E6A0);
  static const blue = Color(0xFF1C8CFF);
  static const cyan = Color(0xFF00C8FF);
  static const purple = Color(0xFF8B5CFF);
  static const orange = Color(0xFFFFB020);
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
      primary: ZcColors.blue,
      secondary: ZcColors.cyan,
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
        borderSide: const BorderSide(color: ZcColors.cyan),
      ),
    ),
  );
}
