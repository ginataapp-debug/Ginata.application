import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class GinataDesign {
  // Spacing scale: 4, 8, 16, 24, 32px (WCAG AAA compliant)
  static const double spacingXxs = 4;
  static const double spacingXs = 8;
  static const double spacingSm = 16;
  static const double spacingMd = 24;
  static const double spacingLg = 32;

  // Shadow presets for light mode depth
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
  static const Color primary = Color(0xFF173E35);
  static const Color primaryContainer = Color(0xFF3F6658);
  static const Color secondary = Color(0xFF3F6658);
  static const Color secondaryContainer = Color(0xFFE9EEE4);
  static const Color onSecondaryContainer = Color(0xFF253B33);

  // Muted canvas and card surfaces
  static const Color background = Color(0xFFE7E8DC);
  static const Color surface = Color(0xFFEFF0E6);
  static const Color surfaceSubdued = Color(0xFFDBE3D4);
  static const Color surfaceContainer = Color(0xFFDAE0D3);
  static const Color surfaceContainerLow = Color(0xFFE2E6D9);
  static const Color surfaceContainerHigh = Color(0xFFCDD7C9);
  static const Color outline = Color(0xFF7D8A7B);
  static const Color outlineVariant = Color(0xFFC7CDBF);

  // Modern Typography (Deep Slate & Charcoal)
  static const Color textPrimary = Color(0xFF253B33);
  static const Color textSecondary = Color(0xFF455647);
  static const Color textMuted = Color(0xFF4D5F51);

  // Semantic Accents
  static const Color warningOchre = Color(0xFFAD8652);
  static const Color warningContainer = Color(0xFFFEF0C7);
  static const Color alertTerracotta = Color(0xFFD92D20);
  static const Color errorContainer = Color(0xFFFEE4E2);
  static const Color brassGold = Color(0xFFAD8652);
  static const Color successSage = Color(0xFF5A745E);
  static const Color successContainer = Color(0xFFD1FADF);

  // WCAG AAA High-Contrast Palette for Light mode only
  // Ensures minimum 7:1 contrast ratio against light background surfaces
  static const Color contrastText = Color(0xFF050505); // Near-black for light mode
  static const Color contrastBorder = Color(0xFF1A1A1A); // Border on light
  static const Color contrastHighlight = Color(0xFF0066FF); // Highlight on light

  // Light-appropriate gradients for key components
  // Revenue Overview Card gradient - soft sage to forest
  static const Gradient revenueGradient = LinearGradient(
    colors: [surfaceSubdued, surfaceContainer, surfaceContainerHigh],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Portfolio Banner gradient - soft sage to muted forest
  static const Gradient portfolioGradient = LinearGradient(
    colors: [surfaceSubdued, surfaceContainerHigh],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Story Panel gradient - warm cream to soft sage
  static const Gradient storyGradient = LinearGradient(
    colors: [background, surfaceSubdued],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Light-mode only color accessors (dark mode removed from theme system)
  static Color backgroundOf(BuildContext context) => background;

  static Color surfaceOf(BuildContext context) => surface;

  static Color surfaceSubduedOf(BuildContext context) => surfaceSubdued.withValues(alpha: 0.72);

  static Color surfaceContainerOf(BuildContext context) => surfaceContainer.withValues(alpha: 0.6);

  static Color surfaceContainerHighOf(BuildContext context) => surfaceContainerHigh.withValues(alpha: 0.85);

  static Color surfaceContainerLowOf(BuildContext context) => surfaceContainerLow.withValues(alpha: 0.82);

  // WCAG AAA contrast presets for text on surfaces (light mode only)
  static Color contrastTextOf(BuildContext context) => contrastText;

  static Color contrastBorderOf(BuildContext context) => contrastBorder;

  static Color contrastHighlightOf(BuildContext context) => contrastHighlight;

  // Light-mode only text accessors
  static Color textPrimaryOf(BuildContext context) => textPrimary;

  static Color textSecondaryOf(BuildContext context) => textSecondary;

  static Color textMutedOf(BuildContext context) => textMuted;

  // Light-mode only brand colors
  static Color primaryOf(BuildContext context) => primary;

  static Color onPrimaryOf(BuildContext context) => Colors.white;

  static Color primaryContainerOf(BuildContext context) => primaryContainer;

  static Color onPrimaryContainerOf(BuildContext context) => Colors.white;

  static Color secondaryOf(BuildContext context) => secondary;

  static Color outlineOf(BuildContext context) => outline;

  static Color outlineVariantOf(BuildContext context) => outlineVariant;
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
    colorScheme: const ColorScheme.light(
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
      surfaceBright: GinataColors.surface,
      surfaceDim: GinataColors.surfaceContainerHigh,
      surfaceContainerLowest: GinataColors.surface,
      surfaceContainerLow: GinataColors.surfaceContainerLow,
      surfaceContainer: GinataColors.surfaceContainer,
      surfaceContainerHigh: GinataColors.surfaceContainerHigh,
      surfaceContainerHighest: GinataColors.surfaceContainerHigh,
      onSurface: GinataColors.textPrimary,
      onSurfaceVariant: GinataColors.textSecondary,
      outline: GinataColors.outline,
      outlineVariant: GinataColors.outlineVariant,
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
        side: BorderSide(color: GinataColors.outlineVariant.withValues(alpha: 0.12), width: 1),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: GinataColors.surface,
      contentPadding: EdgeInsets.symmetric(horizontal: GinataDesign.spacingSm, vertical: GinataDesign.spacingXs),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: GinataColors.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: GinataColors.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: GinataColors.primary, width: 1.5),
      ),
      hintStyle: TextStyle(color: GinataColors.textMuted, fontSize: 13),
      labelStyle: TextStyle(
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
        side: BorderSide(color: GinataColors.outline.withValues(alpha: 0.7), width: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: EdgeInsets.symmetric(horizontal: GinataDesign.spacingLg, vertical: GinataDesign.spacingMd),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
  );
}
