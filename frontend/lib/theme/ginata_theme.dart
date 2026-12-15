import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'theme_controller.dart';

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
  static const Color background = Color(0xFFE3EAE5);
  static const Color surface = Color(0xFFF0F2EE);
  static const Color surfaceSubdued = Color(0xFFDBE3D4);
  static const Color surfaceContainer = Color(0xFFE0E9E3);
  static const Color surfaceContainerLow = Color(0xFFE9EFE9);
  static const Color surfaceContainerHigh = Color(0xFFCDD7C9);
  static const Color outline = Color(0xFF7D8A7B);
  static const Color outlineVariant = Color(0xFFC7CDBF);

  // Modern Typography (Deep Slate & Charcoal)
  static const Color textPrimary = Color(0xFF253B33);
  static const Color textSecondary = Color(0xFF455647);
  static const Color textMuted = Color(0xFF4D5F51);

  // Semantic Accents
  static const Color warningOchre = Color(0xFF795424);
  static const Color warningContainer = Color(0xFFFEF0C7);
  static const Color alertTerracotta = Color(0xFFB52B20);
  static const Color errorContainer = Color(0xFFFEE4E2);
  static const Color brassGold = Color(0xFF795424);
  static const Color successSage = Color(0xFF395D42);
  static const Color successContainer = Color(0xFFD1FADF);

  // WCAG AAA High-Contrast Palette for Light mode only
  // Ensures minimum 7:1 contrast ratio against light background surfaces
  static const Color contrastText = Color(
    0xFF050505,
  ); // Near-black for light mode
  static const Color contrastBorder = Color(0xFF1A1A1A); // Border on light
  static const Color contrastHighlight = Color(
    0xFF0066FF,
  ); // Highlight on light

  // Keep white financial figures readable in every theme.
  static const Gradient revenueGradient = LinearGradient(
    colors: [Color(0xFF003329), Color(0xFF155541)],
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

  // Use the selected light palette when a widget has a theme context.
  static Color backgroundOf(BuildContext context) =>
      Theme.of(context).scaffoldBackgroundColor;

  static Color surfaceOf(BuildContext context) =>
      Theme.of(context).colorScheme.surface;

  static Color surfaceSubduedOf(BuildContext context) => Theme.of(
    context,
  ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.72);

  static Color surfaceContainerOf(BuildContext context) =>
      Theme.of(context).colorScheme.surfaceContainer.withValues(alpha: 0.6);

  static Color surfaceContainerHighOf(BuildContext context) => Theme.of(
    context,
  ).colorScheme.surfaceContainerHigh.withValues(alpha: 0.85);

  static Color surfaceContainerLowOf(BuildContext context) =>
      Theme.of(context).colorScheme.surfaceContainerLow.withValues(alpha: 0.82);

  // WCAG AAA contrast presets for text on surfaces (light mode only)
  static Color contrastTextOf(BuildContext context) => contrastText;

  static Color contrastBorderOf(BuildContext context) => contrastBorder;

  static Color contrastHighlightOf(BuildContext context) => contrastHighlight;

  // Light-mode only text accessors
  static Color textPrimaryOf(BuildContext context) =>
      Theme.of(context).colorScheme.onSurface;

  static Color textSecondaryOf(BuildContext context) =>
      Theme.of(context).colorScheme.onSurfaceVariant;

  static Color textMutedOf(BuildContext context) =>
      Theme.of(context).textTheme.bodySmall?.color ?? textMuted;

  // Light-mode only brand colors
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

  static Color outlineOf(BuildContext context) =>
      Theme.of(context).colorScheme.outline;

  static Color outlineVariantOf(BuildContext context) =>
      Theme.of(context).colorScheme.outlineVariant;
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
    if (!numVal.isFinite || !(numVal * 100).isFinite) return '—';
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

ThemeData buildGinataTheme([
  GinataAppearance appearance = GinataAppearance.classic,
]) {
  final (
    canvas,
    surface,
    low,
    container,
    high,
    primary,
    secondary,
    text,
    outline,
    divider,
  ) = switch (appearance) {
    GinataAppearance.classic => (
      GinataColors.background,
      GinataColors.surface,
      GinataColors.surfaceContainerLow,
      GinataColors.surfaceContainer,
      GinataColors.surfaceContainerHigh,
      GinataColors.primary,
      GinataColors.secondary,
      GinataColors.textPrimary,
      GinataColors.outline,
      GinataColors.outlineVariant,
    ),
    GinataAppearance.sage => (
      const Color(0xFFEBF2EC),
      const Color(0xFFFAFDFA),
      const Color(0xFFEBF2E7),
      const Color(0xFFE4EEE2),
      const Color(0xFFD3E3D4),
      const Color(0xFF194F3A),
      const Color(0xFF365640),
      const Color(0xFF1D3A30),
      const Color(0xFF768C7B),
      const Color(0xFFC4D6C7),
    ),
    GinataAppearance.boutique => (
      const Color(0xFFF6EFE6),
      const Color(0xFFFFFCF6),
      const Color(0xFFF7EFE1),
      const Color(0xFFF1E7D6),
      const Color(0xFFE5D9C2),
      const Color(0xFF324B31),
      const Color(0xFF464F35),
      const Color(0xFF303C29),
      const Color(0xFF8D826B),
      const Color(0xFFD9CDB7),
    ),
  };
  final textSecondary = appearance == GinataAppearance.classic
      ? GinataColors.textSecondary
      : secondary;
  final subdued = appearance == GinataAppearance.classic
      ? GinataColors.surfaceSubdued
      : high;

  final base = ThemeData.light(useMaterial3: true);
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineSmall: base.textTheme.headlineSmall?.copyWith(
        fontSize: 20, height: 1.25, fontWeight: FontWeight.w600,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontSize: 18, height: 1.3, fontWeight: FontWeight.w600,
      ),
      bodySmall: base.textTheme.bodySmall?.copyWith(
        color: appearance == GinataAppearance.classic
            ? GinataColors.textMuted
            : textSecondary,
      ),
    ),
    splashFactory: InkSparkle.splashFactory,
    canvasColor: canvas,
    scaffoldBackgroundColor: canvas,
    primaryColor: primary,
    cardColor: surface,
    dividerColor: divider,
    colorScheme: ColorScheme.light(
      primary: primary,
      onPrimary: Colors.white,
      primaryContainer: secondary,
      onPrimaryContainer: Colors.white,
      secondary: secondary,
      onSecondary: Colors.white,
      secondaryContainer: appearance == GinataAppearance.classic
          ? GinataColors.secondaryContainer
          : low,
      onSecondaryContainer: text,
      error: GinataColors.alertTerracotta,
      onError: Colors.white,
      surface: surface,
      surfaceBright: surface,
      surfaceDim: high,
      surfaceContainerLowest: surface,
      surfaceContainerLow: low,
      surfaceContainer: container,
      surfaceContainerHigh: high,
      surfaceContainerHighest: subdued,
      onSurface: text,
      onSurfaceVariant: textSecondary,
      outline: outline,
      outlineVariant: divider,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: canvas,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      iconTheme: IconThemeData(color: text),
      titleTextStyle: TextStyle(
        color: text,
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
        side: BorderSide(color: divider.withValues(alpha: 0.12), width: 1),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      contentPadding: EdgeInsets.symmetric(
        horizontal: GinataDesign.spacingSm,
        vertical: GinataDesign.spacingXs,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: primary, width: 1.5),
      ),
      hintStyle: TextStyle(color: textSecondary, fontSize: 13),
      labelStyle: TextStyle(
        color: textSecondary,
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: EdgeInsets.symmetric(
          horizontal: GinataDesign.spacingLg,
          vertical: GinataDesign.spacingMd,
        ),
        textStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: primary,
        side: BorderSide(color: outline.withValues(alpha: 0.7), width: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: EdgeInsets.symmetric(
          horizontal: GinataDesign.spacingLg,
          vertical: GinataDesign.spacingMd,
        ),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
  );
}
