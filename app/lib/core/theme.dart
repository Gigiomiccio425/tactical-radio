import 'package:flutter/material.dart';

class TacColors {
  static const bg = Color(0xFF060A07);
  static const bgDeep = Color(0xFF030604);
  static const surface = Color(0xFF0D1410);
  static const surface2 = Color(0xFF131E17);
  static const line = Color(0xFF24332A);
  static const lineHot = Color(0xFF3A5A46);
  static const primary = Color(0xFF7CF2A1);
  static const primaryDim = Color(0xFF3E8A56);
  static const amber = Color(0xFFFFB454);
  static const red = Color(0xFFFF5A5A);
  static const blue = Color(0xFF65C7FF);
  static const text = Color(0xFFE8F2EA);
  static const muted = Color(0xFF7E9987);
  static const dim = Color(0xFF4C6153);
  static const black = Color(0xFF04140A);
}

class TacType {
  static TextStyle display({
    double size = 28,
    FontWeight weight = FontWeight.w700,
    Color color = TacColors.text,
    double letterSpacing = 1.2,
    double height = 1.0,
  }) {
    return TextStyle(
      fontFamily: 'BarlowCondensed',
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  static TextStyle mono({
    double size = 12,
    FontWeight weight = FontWeight.w500,
    Color color = TacColors.text,
    double letterSpacing = 0.3,
    double height = 1.3,
  }) {
    return TextStyle(
      fontFamily: 'JetBrainsMono',
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  static TextStyle label({
    Color color = TacColors.muted,
    double size = 9.5,
    double letterSpacing = 1.8,
  }) {
    return mono(size: size, weight: FontWeight.w500, color: color, letterSpacing: letterSpacing);
  }

  static TextStyle body({
    double size = 14.5,
    Color color = TacColors.text,
    FontWeight weight = FontWeight.w400,
    double height = 1.45,
  }) {
    return TextStyle(fontSize: size, color: color, fontWeight: weight, height: height);
  }
}

class TacTheme {
  static ThemeData dark() {
    final base = ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      fontFamily: 'Roboto',
    );
    return base.copyWith(
      scaffoldBackgroundColor: TacColors.bg,
      colorScheme: const ColorScheme.dark(
        primary: TacColors.primary,
        onPrimary: TacColors.black,
        secondary: TacColors.amber,
        onSecondary: TacColors.black,
        surface: TacColors.surface,
        onSurface: TacColors.text,
        error: TacColors.red,
        onError: Colors.black,
      ),
      textTheme: base.textTheme.copyWith(
        displayLarge: TacType.display(size: 62),
        displayMedium: TacType.display(size: 44),
        displaySmall: TacType.display(size: 34),
        headlineMedium: TacType.display(size: 28),
        headlineSmall: TacType.display(size: 24),
        titleLarge: TacType.display(size: 21),
        titleMedium: TacType.display(size: 18, letterSpacing: 0.8),
        bodyLarge: TacType.body(),
        bodyMedium: TacType.body(size: 13.5),
        labelLarge: TacType.mono(size: 11, letterSpacing: 1.1),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      dividerColor: TacColors.line,
      splashColor: TacColors.primary.withValues(alpha: 0.08),
      highlightColor: TacColors.primary.withValues(alpha: 0.04),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF080E0A),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        hintStyle: TacType.mono(size: 12, color: TacColors.dim),
        labelStyle: TacType.label(),
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: TacColors.line),
        ),
        enabledBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: TacColors.line),
        ),
        focusedBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: TacColors.primaryDim),
        ),
        errorBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: TacColors.red),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: TacColors.surface2,
        contentTextStyle: TacType.body(size: 13),
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(
          side: BorderSide(color: TacColors.line),
          borderRadius: BorderRadius.zero,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: TacColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        showDragHandle: true,
        dragHandleColor: TacColors.lineHot,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: TacColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          side: BorderSide(color: TacColors.line),
          borderRadius: BorderRadius.zero,
        ),
        titleTextStyle: TacType.display(size: 22),
        contentTextStyle: TacType.body(size: 14),
      ),
    );
  }
}
