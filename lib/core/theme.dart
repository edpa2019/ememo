import 'package:flutter/material.dart';

const Color kAccent = Color(0xFF2564CF);
const Color kAccentDark = Color(0xFF1F4FA8);
const Color kSidebarBackground = Color(0xFFF3F2F1);
const Color kPageBackground = Color(0xFFF7F8FA);
const Color kCardBorder = Color(0xFFE4E6EA);
const Color kMutedText = Color(0xFF5F6672);
const Color kDanger = Color(0xFFC42B1C);
const Color kSuccess = Color(0xFF0F7B0F);
const Color kWarning = Color(0xFF9D5D00);

Color listColor(int value) => Color(value);

ThemeData buildEMemoTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: kAccent,
        brightness: Brightness.light,
      ).copyWith(
        primary: kAccent,
        onPrimary: Colors.white,
        surface: Colors.white,
        onSurface: const Color(0xFF1B1F24),
        error: kDanger,
      );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: kPageBackground,
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: const Color(0xFF1B1F24),
      displayColor: const Color(0xFF1B1F24),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
    ),
    dividerTheme: const DividerThemeData(
      color: kCardBorder,
      thickness: 1,
      space: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      hintStyle: const TextStyle(color: Color(0xFF858B95)),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: kCardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: kCardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: kAccent, width: 1.6),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kAccent,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: kAccent,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        side: const BorderSide(color: kCardBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: kAccent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    tooltipTheme: const TooltipThemeData(
      waitDuration: Duration(milliseconds: 500),
    ),
  );
}
