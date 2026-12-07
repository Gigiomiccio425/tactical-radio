import 'package:material_ui/material_ui.dart';

/// Palette tattica espressa con i ruoli Material 3: surface scure, menta come
/// primary, ambra come secondary, allerta come error. I nomi storici restano
/// disponibili perché tutte le schermate li usano già.
class TacColors {
  static const bg = Color(0xFF0B0F0C);
  static const bgDeep = Color(0xFF060907);
  static const surface = Color(0xFF131A15);
  static const surface2 = Color(0xFF1A231D);
  static const line = Color(0xFF26332C);
  static const lineHot = Color(0xFF3C4B42);
  static const primary = Color(0xFF8BFFC0);
  static const primaryDim = Color(0xFF4F8F6C);
  static const amber = Color(0xFFFFB25C);
  static const red = Color(0xFFFFB4AB);
  static const blue = Color(0xFF9BD4FF);
  static const text = Color(0xFFE3EDE6);
  static const muted = Color(0xFFA7BBB0);
  static const dim = Color(0xFF6E8377);
  static const black = Color(0xFF04130B);
  static const steel = Color(0xFF9FB2A6);
  static const backplate = Color(0xFF060907);

  static const onPrimary = Color(0xFF00391D);
  static const primaryContainer = Color(0xFF005232);
  static const onPrimaryContainer = Color(0xFFA6FFC6);
  static const onSecondary = Color(0xFF472A00);
  static const secondaryContainer = Color(0xFF5E3C00);
  static const onSecondaryContainer = Color(0xFFFFDDB6);
  static const errorContainer = Color(0xFF93000A);
  static const onErrorContainer = Color(0xFFFFDAD6);
  static const outline = Color(0xFF3C4B42);
  static const outlineVariant = Color(0xFF26332C);
  static const surfaceContainerLowest = Color(0xFF060907);
  static const surfaceContainerLow = Color(0xFF0F1511);
  static const surfaceContainer = Color(0xFF131A15);
  static const surfaceContainerHigh = Color(0xFF1A231D);
  static const surfaceContainerHighest = Color(0xFF222D26);
}

class TacType {
  static TextStyle display({
    double size = 28,
    FontWeight weight = FontWeight.w500,
    Color color = TacColors.text,
    double letterSpacing = 0.2,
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
  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: TacColors.primary,
      onPrimary: TacColors.onPrimary,
      primaryContainer: TacColors.primaryContainer,
      onPrimaryContainer: TacColors.onPrimaryContainer,
      secondary: TacColors.amber,
      onSecondary: TacColors.onSecondary,
      secondaryContainer: TacColors.secondaryContainer,
      onSecondaryContainer: TacColors.onSecondaryContainer,
      tertiary: TacColors.blue,
      onTertiary: Color(0xFF00344D),
      tertiaryContainer: Color(0xFF004C6C),
      onTertiaryContainer: Color(0xFFC9E8FF),
      error: TacColors.red,
      onError: Color(0xFF690005),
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
      inversePrimary: TacColors.primaryDim,
      shadow: Colors.black,
      scrim: Colors.black,
    );

    final base = ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'Roboto',
    );

    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      canvasColor: scheme.surface,
      colorScheme: scheme,
      textTheme: base.textTheme.copyWith(
        displayLarge: TacType.display(size: 57, weight: FontWeight.w400),
        displayMedium: TacType.display(size: 45, weight: FontWeight.w400),
        displaySmall: TacType.display(size: 36, weight: FontWeight.w400),
        headlineLarge: TacType.display(size: 32, weight: FontWeight.w400),
        headlineMedium: TacType.display(size: 28, weight: FontWeight.w400),
        headlineSmall: TacType.display(size: 24, weight: FontWeight.w400),
        titleLarge: TacType.display(size: 22, weight: FontWeight.w400),
        titleMedium: TacType.display(size: 16, weight: FontWeight.w500),
        titleSmall: TacType.display(size: 14, weight: FontWeight.w500),
        bodyLarge: TacType.body(size: 16),
        bodyMedium: TacType.body(size: 14),
        bodySmall: TacType.body(size: 12, color: TacColors.muted),
        labelLarge: TacType.body(
          size: 14,
          weight: FontWeight.w500,
          color: TacColors.text,
        ),
        labelMedium: TacType.body(
          size: 12,
          weight: FontWeight.w500,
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
        titleTextStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 22,
          fontWeight: FontWeight.w400,
          color: TacColors.text,
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: TacColors.bg,
        elevation: 0,
        indicatorColor: TacColors.primaryContainer,
        useIndicator: true,
        minWidth: 80,
        selectedIconTheme: const IconThemeData(
          color: TacColors.onPrimaryContainer,
          size: 24,
        ),
        unselectedIconTheme: const IconThemeData(
          color: TacColors.muted,
          size: 24,
        ),
        selectedLabelTextStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: TacColors.primary,
        ),
        unselectedLabelTextStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: TacColors.muted,
        ),
      ),
      cardTheme: CardThemeData(
        color: TacColors.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: TacColors.primary,
          foregroundColor: TacColors.onPrimary,
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: TacColors.primary,
        inactiveTrackColor: TacColors.surfaceContainerHighest,
        thumbColor: TacColors.primary,
        overlayColor: Color(0x1F8BFFC0),
        trackHeight: 4,
        thumbShape: RoundSliderThumbShape(enabledThumbRadius: 10),
        overlayShape: RoundSliderOverlayShape(overlayRadius: 20),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.transparent,
        selectedColor: TacColors.primaryContainer,
        disabledColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        side: const BorderSide(color: TacColors.outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        labelStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: TacColors.muted,
        ),
        secondaryLabelStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: TacColors.onPrimaryContainer,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: TacColors.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: TacColors.outlineVariant,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: TacColors.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        titleTextStyle: TacType.display(size: 22),
        contentTextStyle: TacType.body(size: 14, color: TacColors.muted),
      ),
      dividerTheme: const DividerThemeData(
        color: TacColors.outlineVariant,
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: TacColors.primaryContainer,
        foregroundColor: TacColors.onPrimaryContainer,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: TacColors.surfaceContainerHighest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: TacType.body(size: 13, color: TacColors.dim),
        labelStyle: TacType.body(size: 12, color: TacColors.muted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: TacColors.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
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
}
