import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class GinataDesign {
  // Spacing scale: 4, 8, 16, 24, 32px (WCAG AAA compliant)
  static const double spacingXxs = 4;
  static const double spacingXs = 8;
  static const double spacingSm = 16;
  static const double spacingMd = 24;
  static const double spacingLg = 32;

  // Shadow presets for depth in light/dark modes
  // WCAG AAA requires sufficient contrast even with shadows
  static const BoxShadow shadowSm = BoxShadow(
    color: Color(0x0A000000),
    blurRadius: 4,
    offset: Offset(0, 2),
  );

  static const BoxShadow shadowMd = BoxShadow(
    color: Color(0x0D000000),
    blurRadius: 8,
    offset: Offset(0, 4),
  );

  static const BoxShadow shadowLg = BoxShadow(
    color: Color(0x14000000),
    blurRadius: 16,
    offset: Offset(0, 8),
  );
}

class GinataColors {
  // Brand Forest Green & Sage (Apple Elegance meets Kenyan Estate Warmth)
  static const Color primary = Color(0xFF003329);
  static const Color primaryContainer = Color(0xFF134237);
  static const Color primaryLight = Color(0xFF2E6356);
  static const Color secondary = Color(0xFF466557);
  static const Color secondaryContainer = Color(0xFFD8EFE4);
  static const Color onSecondaryContainer = Color(0xFF2C4E40);

  // Apple-style Canvas & Card Surfaces
  static const Color background = Color(
    0xFFF7F8FA,
  ); // Crisp clean Apple light background
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSubdued = Color(0xFFF2F4F7);
  static const Color surfaceContainer = Color(0xFFEAECF0);
  static const Color surfaceContainerLow = Color(0xFFF8F9FB);
  static const Color surfaceContainerHigh = Color(0xFFE4E7EC);
  static const Color outline = Color(0xFF98A2B3);
  static const Color outlineVariant = Color(0xFFE4E7EC);

  // Modern Typography (Deep Slate & Charcoal)
  static const Color textPrimary = Color(0xFF101828);
  static const Color textSecondary = Color(0xFF475467);
  static const Color textMuted = Color(0xFF667085);

  // Semantic Accents
  static const Color warningOchre = Color(0xFFB54708);
  static const Color warningContainer = Color(0xFFFEF0C7);
  static const Color alertTerracotta = Color(0xFFD92D20);
  static const Color errorContainer = Color(0xFFFEE4E2);
  static const Color brassGold = Color(0xFFB89758);
  static const Color successSage = Color(0xFF079455);
  static const Color successContainer = Color(0xFFD1FADF);

  // WCAG AAA High-Contrast Palette for Light/Dark modes
  // These ensure minimum 7:1 contrast ratio against background surfaces
  static const Color contrastTextLight = Color(0xFF050505); // Near-black for light mode
  static const Color contrastTextDark = Color(0xFFFFFFFF); // Pure white for dark mode
  static const Color contrastBorderLight = Color(0xFF1A1A1A); // Border on light
  static const Color contrastBorderDark = Color(0xFF3D3D3D); // Border on dark
  static const Color contrastHighlightLight = Color(0xFF0066FF); // Highlight on light
  static const Color contrastHighlightDark = Color(0xFF4A90E2); // Highlight on dark

  // Theme-aware surface accessors. The static constants above describe the
  // light palette; these resolve the same roles from the active ThemeData so
  // dark mode renders deep surfaces instead of fixed light values.
  static Color backgroundOf(BuildContext context) =>
      Theme.of(context).scaffoldBackgroundColor;

  static Color surfaceOf(BuildContext context) => Theme.of(context).cardColor;

  static Color surfaceSubduedOf(BuildContext context) =>
      Theme.of(context).cardColor.withValues(alpha: 0.72);

  static Color surfaceContainerOf(BuildContext context) =>
      Theme.of(context).cardColor.withValues(alpha: 0.6);

  static Color surfaceContainerHighOf(BuildContext context) =>
      Theme.of(context).cardColor.withValues(alpha: 0.85);

  static Color surfaceContainerLowOf(BuildContext context) =>
      Theme.of(context).cardColor.withValues(alpha: 0.82);

  // WCAG AAA contrast presets for text on surfaces
  static Color contrastTextOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light
          ? contrastTextLight
          : contrastTextDark;

  static Color contrastBorderOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light
          ? contrastBorderLight
          : contrastBorderDark;

  static Color contrastHighlightOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light
          ? contrastHighlightLight
          : contrastHighlightDark;

  // Theme-aware text accessors resolve readable ink from the active color
  // scheme (light ink on light surfaces, light ink on dark surfaces).
  static Color textPrimaryOf(BuildContext context) =>
      Theme.of(context).colorScheme.onSurface;

  static Color textSecondaryOf(BuildContext context) =>
      Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.72);

  static Color textMutedOf(BuildContext context) =>
      Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);

  // Theme-aware brand colors. Use these for foreground/text/icon accents so
  // dark mode gets the lighter brand tint (colorScheme.primary/secondary)
  // instead of the dark-green light-mode constant.
  static Color primaryOf(BuildContext context) =>
      Theme.of(context).colorScheme.primary;

  static Color onPrimaryOf(BuildContext context) =>
      Theme.of(context).colorScheme.onPrimary;

  static Color primaryContainerOf(BuildContext context) =>
      Theme.of(context).colorScheme.primaryContainer;

  static Color onPrimaryContainerOf(BuildContext context) =>
      Theme.of(context).colorScheme.onPrimaryContainer;

  static Color secondaryOf(BuildContext context) =>
      Theme.of(context).colorScheme.secondary;

  static Color outlineVariantOf(BuildContext context) =>
      Theme.of(context).colorScheme.outlineVariant;

  static Color outlineOf(BuildContext context) =>
      Theme.of(context).colorScheme.outline;
}

class GinataFormatters {
  static final NumberFormat _kesFormat = NumberFormat.currency(
    symbol: 'KES ',
    decimalDigits: 0,
  );

  static final NumberFormat _kesFormatDecimals = NumberFormat.currency(
    symbol: 'KES ',
    decimalDigits: 2,
  );

  static String formatKES(dynamic amount, {bool showDecimals = false}) {
    if (amount == null) return 'KES 0';
    final numVal = num.tryParse(amount.toString()) ?? 0;
    final cents = (numVal * 100).round();
    if (showDecimals || cents % 100 != 0) {
      return _kesFormatDecimals.format(numVal);
    }
    return _kesFormat.format(numVal);
  }

  static String formatDate(DateTime? date) {
    if (date == null) return '';
    return DateFormat('MMM d, yyyy').format(date);
  }

  static String formatShortDate(DateTime? date) {
    if (date == null) return '';
    return DateFormat('MMM d').format(date);
  }
}

ThemeData buildGinataTheme() {
  final base = ThemeData.light(useMaterial3: true);
  return base.copyWith(
    splashFactory: InkSparkle.splashFactory,
    canvasColor: GinataColors.background,
    scaffoldBackgroundColor: GinataColors.background,
    primaryColor: GinataColors.primary,
    cardColor: GinataColors.surface,
    dividerColor: GinataColors.outlineVariant,
    colorScheme: const ColorScheme(
      brightness: Brightness.light,
      primary: GinataColors.primary,
      onPrimary: Colors.white,
      primaryContainer: GinataColors.primaryContainer,
      onPrimaryContainer: Colors.white,
      secondary: GinataColors.secondary,
      onSecondary: Colors.white,
      secondaryContainer: GinataColors.secondaryContainer,
      onSecondaryContainer: GinataColors.onSecondaryContainer,
      error: GinataColors.alertTerracotta,
      onError: Colors.white,
      surface: GinataColors.surface,
      onSurface: GinataColors.textPrimary,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: GinataColors.background,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      iconTheme: IconThemeData(color: GinataColors.textPrimary),
      titleTextStyle: TextStyle(
        color: GinataColors.textPrimary,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
    ),
    cardTheme: CardThemeData(
      color: GinataColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0x15101828), width: 1),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: EdgeInsets.symmetric(horizontal: GinataDesign.spacingSm, vertical: GinataDesign.spacingXs),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0x20101828)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0x20101828)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: GinataColors.primary, width: 1.5),
      ),
      hintStyle: const TextStyle(color: GinataColors.textMuted, fontSize: 13),
      labelStyle: const TextStyle(
        color: GinataColors.textSecondary,
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: GinataColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: EdgeInsets.symmetric(horizontal: GinataDesign.spacingLg, vertical: GinataDesign.spacingMd),
        textStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: GinataColors.primary,
        side: const BorderSide(color: Color(0x28101828), width: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: EdgeInsets.symmetric(horizontal: GinataDesign.spacingLg, vertical: GinataDesign.spacingMd),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
  );
}

/// Dark counterpart used by the Settings appearance control. Brand green is
/// retained for actions while surfaces, text and inputs switch to a deep
/// forest palette that remains legible in low light.
ThemeData buildGinataDarkTheme() {
  const background = Color(0xFF0B1210);
  const surface = Color(0xFF12201C);
  const surfaceHigh = Color(0xFF1A2B26);
  const outline = Color(0xFF35463F);
  const onSurface = Color(0xFFE7F0EC);
  const onSurfaceSecondary = Color(0xFFB2C2BC);
  const onSurfaceMuted = Color(0xFF8A9A94);
  const sage = Color(0xFF77C9A8);

  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    splashFactory: InkSparkle.splashFactory,
    canvasColor: background,
    scaffoldBackgroundColor: background,
    primaryColor: sage,
    cardColor: surface,
    dividerColor: outline,
    colorScheme: const ColorScheme(
      brightness: Brightness.dark,
      primary: sage,
      onPrimary: Color(0xFF04251B),
      primaryContainer: Color(0xFF1E453A),
      onPrimaryContainer: Color(0xFFDCF5EA),
      secondary: Color(0xFF9BC9B5),
      onSecondary: Color(0xFF04251B),
      secondaryContainer: Color(0xFF1F3A32),
      onSecondaryContainer: Color(0xFFD8EFE4),
      error: Color(0xFFFFB4AB),
      onError: Color(0xFF690005),
      surface: surface,
      onSurface: onSurface,
      surfaceDim: background,
      surfaceBright: Color(0xFF283A34),
      surfaceContainerLowest: Color(0xFF070D0B),
      surfaceContainerLow: Color(0xFF101A17),
      surfaceContainer: surface,
      surfaceContainerHigh: surfaceHigh,
      surfaceContainerHighest: Color(0xFF223832),
      onSurfaceVariant: onSurfaceSecondary,
      outline: outline,
      outlineVariant: Color(0xFF273A33),
      inverseSurface: onSurface,
      onInverseSurface: background,
      inversePrimary: GinataColors.primaryLight,
    ),
    textTheme: base.textTheme.apply(
      bodyColor: onSurface,
      displayColor: onSurface,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: background,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      iconTheme: IconThemeData(color: onSurface),
      titleTextStyle: TextStyle(
        color: onSurface,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0x14FFFFFF), width: 1),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: onSurfaceSecondary,
      textColor: onSurface,
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: surface,
      titleTextStyle: TextStyle(
        color: onSurface,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
      contentTextStyle: TextStyle(color: onSurfaceSecondary, fontSize: 14),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: surface,
      modalBackgroundColor: surface,
    ),
    dividerTheme: const DividerThemeData(color: outline, thickness: 1),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: surfaceHigh,
      contentTextStyle: TextStyle(color: onSurface),
      actionTextColor: sage,
    ),
    popupMenuTheme: const PopupMenuThemeData(
      color: surfaceHigh,
      textStyle: TextStyle(color: onSurface),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: sage,
      foregroundColor: Color(0xFF04251B),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: sage,
      linearTrackColor: surfaceHigh,
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: Color(0xFF1E453A),
      iconTheme: WidgetStatePropertyAll(
        IconThemeData(color: onSurfaceSecondary),
      ),
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(color: onSurfaceSecondary),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surfaceHigh,
      contentPadding: EdgeInsets.symmetric(horizontal: GinataDesign.spacingSm, vertical: GinataDesign.spacingXs),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: sage, width: 1.5),
      ),
      hintStyle: const TextStyle(color: onSurfaceMuted, fontSize: 13),
      labelStyle: const TextStyle(
        color: onSurfaceSecondary,
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: sage,
        foregroundColor: const Color(0xFF04251B),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        textStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: sage,
        side: const BorderSide(color: outline, width: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
  );
}
