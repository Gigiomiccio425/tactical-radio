import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Tema FIELD: fondo carta chiaro, inchiostro verde scuro, arancione per le
/// azioni. I nomi storici restano disponibili perché tutte le schermate li
/// usano già; cambiano solo i valori.
class TacColors {
  static const bg = Color(0xFFF6F2E8);
  static const bgDeep = Color(0xFFEDE9DC);
  static const surface = Color(0xFFFFFFFF);
  static const surface2 = Color(0xFFFBF8F1);
  static const line = Color(0xFFE6E1D4);
  static const lineHot = Color(0xFFCFC8B6);
  static const primary = Color(0xFF1E6B54);
  static const primaryDim = Color(0xFF4F8F6C);
  static const amber = Color(0xFFD98A1F);
  static const red = Color(0xFFD5482F);
  static const blue = Color(0xFF357A8A);
  static const text = Color(0xFF17211C);
  static const muted = Color(0xFF6C7A71);
  static const dim = Color(0xFF94A097);
  static const black = Color(0xFF101713);
  static const action = Color(0xFFE4663A);
  static const onAction = Color(0xFFFFFFFF);
  static const steel = Color(0xFF6C7A71);
  static const backplate = Color(0xFFF6F2E8);

  static const onPrimary = Color(0xFFFFFFFF);
  static const primaryContainer = Color(0xFFDCEDE3);
  static const onPrimaryContainer = Color(0xFF103A2E);
  static const onSecondary = Color(0xFFFFFFFF);
  static const secondaryContainer = Color(0xFFFBE7DE);
  static const onSecondaryContainer = Color(0xFF6B2A16);
  static const errorContainer = Color(0xFFFAE0DB);
  static const onErrorContainer = Color(0xFF5B1B10);
  static const outline = Color(0xFFCFC8B6);
  static const outlineVariant = Color(0xFFE6E1D4);
  static const surfaceContainerLowest = Color(0xFFFFFFFF);
  static const surfaceContainerLow = Color(0xFFFFFFFF);
  static const surfaceContainer = Color(0xFFFFFFFF);
  static const surfaceContainerHigh = Color(0xFFFBF8F1);
  static const surfaceContainerHighest = Color(0xFFF0EBDF);
}

class TacType {
  static TextStyle display({
    double size = 28,
    FontWeight weight = FontWeight.w600,
    Color color = TacColors.text,
    double letterSpacing = -0.2,
    double height = 1.12,
  }) {
    return TextStyle(
      fontFamily: 'Roboto',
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
    double letterSpacing = 0.2,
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
    double size = 10,
    double letterSpacing = 0.8,
  }) {
    return mono(
      size: size,
      weight: FontWeight.w500,
      color: color,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle body({
    double size = 14,
    Color color = TacColors.text,
    FontWeight weight = FontWeight.w400,
    double height = 1.45,
  }) {
    return TextStyle(
      fontFamily: 'Roboto',
      fontSize: size,
      color: color,
      fontWeight: weight,
      height: height,
    );
  }
}

class TacTheme {
  static ThemeData field() {
    const scheme = ColorScheme.light(
      primary: TacColors.primary,
      onPrimary: TacColors.onPrimary,
      primaryContainer: TacColors.primaryContainer,
      onPrimaryContainer: TacColors.onPrimaryContainer,
      secondary: TacColors.action,
      onSecondary: TacColors.onAction,
      secondaryContainer: TacColors.secondaryContainer,
      onSecondaryContainer: TacColors.onSecondaryContainer,
      tertiary: TacColors.blue,
      onTertiary: Color(0xFFFFFFFF),
      tertiaryContainer: Color(0xFFD9EBEF),
      onTertiaryContainer: Color(0xFF13333A),
      error: TacColors.red,
      onError: Color(0xFFFFFFFF),
      errorContainer: TacColors.errorContainer,
      onErrorContainer: TacColors.onErrorContainer,
      surface: TacColors.bg,
      onSurface: TacColors.text,
      surfaceContainerLowest: TacColors.surfaceContainerLowest,
      surfaceContainerLow: TacColors.surfaceContainerLow,
      surfaceContainer: TacColors.surfaceContainer,
      surfaceContainerHigh: TacColors.surfaceContainerHigh,
      surfaceContainerHighest: TacColors.surfaceContainerHighest,
      onSurfaceVariant: TacColors.muted,
      outline: TacColors.outline,
      outlineVariant: TacColors.outlineVariant,
      inverseSurface: TacColors.text,
      onInverseSurface: TacColors.bg,
      inversePrimary: Color(0xFF8FD3B4),
      shadow: Color(0x1A17211C),
      scrim: Color(0x9917211C),
    );

    final base = ThemeData(
      brightness: Brightness.light,
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'Roboto',
    );

    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      canvasColor: scheme.surface,
      colorScheme: scheme,
      textTheme: base.textTheme.copyWith(
        displayLarge: TacType.display(size: 57, weight: FontWeight.w500),
        displayMedium: TacType.display(size: 45, weight: FontWeight.w500),
        displaySmall: TacType.display(size: 36, weight: FontWeight.w600),
        headlineLarge: TacType.display(size: 32),
        headlineMedium: TacType.display(size: 26),
        headlineSmall: TacType.display(size: 22),
        titleLarge: TacType.display(size: 20),
        titleMedium: TacType.display(size: 16),
        titleSmall: TacType.display(size: 14),
        bodyLarge: TacType.body(size: 16),
        bodyMedium: TacType.body(size: 14),
        bodySmall: TacType.body(size: 12, color: TacColors.muted),
        labelLarge: TacType.body(
          size: 14,
          weight: FontWeight.w600,
          color: TacColors.text,
        ),
        labelMedium: TacType.body(
          size: 12,
          weight: FontWeight.w600,
          color: TacColors.muted,
        ),
        labelSmall: TacType.body(
          size: 11,
          weight: FontWeight.w500,
          color: TacColors.muted,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: TacColors.bg,
        foregroundColor: TacColors.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        titleTextStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 21,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          color: TacColors.text,
        ),
      ),
      cardTheme: CardThemeData(
        color: TacColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: TacColors.line),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: TacColors.secondaryContainer,
          foregroundColor: TacColors.onSecondaryContainer,
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: TacColors.primary,
        inactiveTrackColor: TacColors.surfaceContainerHighest,
        thumbColor: TacColors.primary,
        overlayColor: Color(0x1A1E6B54),
        trackHeight: 4,
        thumbShape: RoundSliderThumbShape(enabledThumbRadius: 10),
        overlayShape: RoundSliderOverlayShape(overlayRadius: 20),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: TacColors.surface,
        selectedColor: TacColors.primaryContainer,
        disabledColor: TacColors.surfaceContainerHighest,
        surfaceTintColor: Colors.transparent,
        side: const BorderSide(color: TacColors.outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        labelStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: TacColors.muted,
        ),
        secondaryLabelStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: TacColors.onPrimaryContainer,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: TacColors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: TacColors.outline,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: TacColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: TacType.display(size: 21),
        contentTextStyle: TacType.body(size: 14, color: TacColors.muted),
      ),
      dividerTheme: const DividerThemeData(
        color: TacColors.line,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: TacColors.muted,
        textColor: TacColors.text,
        contentPadding: EdgeInsets.symmetric(horizontal: 16),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: TacColors.text,
        contentTextStyle: TacType.body(size: 13, color: TacColors.bg),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: TacColors.secondaryContainer,
        foregroundColor: TacColors.onSecondaryContainer,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(18)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: TacColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: TacType.body(size: 13, color: TacColors.dim),
        labelStyle: TacType.body(size: 12, color: TacColors.muted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: TacColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: TacColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: TacColors.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: TacColors.red),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: TacColors.muted,
          overlayColor: TacColors.primary.withValues(alpha: 0.08),
        ),
      ),
      splashColor: TacColors.primary.withValues(alpha: 0.08),
      highlightColor: TacColors.primary.withValues(alpha: 0.04),
    );
  }

  /// Alias mantenuto per i punti che chiamavano il vecchio tema scuro.
  static ThemeData dark() => field();
}
