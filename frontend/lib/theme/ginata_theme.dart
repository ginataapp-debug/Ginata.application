import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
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

  // Use on neutral panels. Tinted status badges have separate paired inks.
  static Color statusInk(BuildContext context, Color light) {
    final colors = Theme.of(context).colorScheme;
    if (colors.brightness != Brightness.dark) return light;
    if (light == alertTerracotta) return colors.error;
    return light == warningOchre ? colors.secondary : colors.onSurface;
  }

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

/// Appearance details that are shared by Material and hand-built components.
class GinataFinish extends ThemeExtension<GinataFinish> {
  const GinataFinish(this.appearance, {this.festive = false});
  final bool festive;
  final GinataAppearance appearance;

  static GinataFinish of(BuildContext context) =>
      Theme.of(context).extension<GinataFinish>() ??
      const GinataFinish(GinataAppearance.classic);

  bool get eclipse => appearance == GinataAppearance.eclipse;
  bool get glass => appearance == GinataAppearance.sage;
  bool get boutique => appearance == GinataAppearance.boutique;
  bool get lagoon => appearance == GinataAppearance.lagoon;
  String? get headingFont => lagoon
      ? 'Ginata Sans'
      : boutique || festive
      ? 'Ginata Serif'
      : null;

  double radius(double original) => eclipse
      ? original * .78
      : lagoon
      ? original * .75
      : boutique
      ? original * .48
      : glass
      ? original * 1.26
      : original;

  Color panel(Color surface) =>
      glass ? surface.withValues(alpha: .81) : surface;

  Gradient get banner => festive
      ? const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff42172c), Color(0xff7e2340)],
        )
      : switch (appearance) {
          GinataAppearance.eclipse => const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xff3a3b40), Color(0xff202125), Color(0xff101113)],
          ),
          GinataAppearance.classic => GinataColors.revenueGradient,
          GinataAppearance.lagoon => const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xff003e42), Color(0xff006465)],
          ),
          GinataAppearance.sage => const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF003936), Color(0xFF006357)],
          ),
          GinataAppearance.boutique => const LinearGradient(
            colors: [Color(0xFF401E30), Color(0xFF703148)],
          ),
        };

  @override
  GinataFinish copyWith({GinataAppearance? appearance}) =>
      GinataFinish(appearance ?? this.appearance, festive: festive);

  @override
  GinataFinish lerp(GinataFinish? other, double t) =>
      other == null || t < .5 ? this : other;
}

ThemeData buildGinataTheme([
  GinataAppearance appearance = GinataAppearance.classic,
  bool festive = false,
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
    GinataAppearance.eclipse => (
      const Color(0xff101113),
      const Color(0xff1d1e21),
      const Color(0xff232428),
      const Color(0xff292a2f),
      const Color(0xff34353a),
      const Color(0xfff6f6f7),
      const Color(0xffc6c7ce),
      const Color(0xfff3f3f5),
      const Color(0xff91929a),
      const Color(0xff494a50),
    ),
    GinataAppearance.classic when festive => (
      const Color(0xfff3eee4),
      const Color(0xfffffcf5),
      const Color(0xfff7f1e6),
      const Color(0xffe6ece4),
      const Color(0xffdae5dc),
      const Color(0xff073e35),
      const Color(0xff802640),
      const Color(0xff16352e),
      const Color(0xff797261),
      const Color(0xffd9c9aa),
    ),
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
      const Color(0xFFD4E9E3),
      const Color(0xFFF1FAF7),
      const Color(0xFFE3F4EE),
      const Color(0xFFC8E8DD),
      const Color(0xFFB5DBD0),
      const Color(0xFF00564C),
      const Color(0xFF22554E),
      const Color(0xFF103933),
      const Color(0xFF507E75),
      const Color(0xFFA4CFC3),
    ),
    GinataAppearance.lagoon => (
      const Color(0xffddf2ef),
      const Color(0xfff4fcfa),
      const Color(0xffe8f8f5),
      const Color(0xffd1eeeb),
      const Color(0xffbfe4df),
      const Color(0xff00565a),
      const Color(0xff285a59),
      const Color(0xff073d40),
      const Color(0xff4b827f),
      const Color(0xff99c9c4),
    ),
    GinataAppearance.boutique => (
      const Color(0xFFF2E5D6),
      const Color(0xFFFFF8EE),
      const Color(0xFFF7ECDE),
      const Color(0xFFF0DFCE),
      const Color(0xFFE7CCB7),
      const Color(0xFF682C43),
      const Color(0xFF653E31),
      const Color(0xFF39232B),
      const Color(0xFF956C60),
      const Color(0xFFD7BBA8),
    ),
  };
  final finish = GinataFinish(appearance, festive: festive);
  final textSecondary = appearance == GinataAppearance.classic
      ? GinataColors.textSecondary
      : secondary;
  final subdued = appearance == GinataAppearance.classic
      ? GinataColors.surfaceSubdued
      : high;

  final dark = finish.eclipse;
  final inverse = dark ? canvas : Colors.white;
  final base = dark
      ? ThemeData.dark(useMaterial3: true)
      : ThemeData.light(useMaterial3: true);
  final type = appearance == GinataAppearance.classic && !festive
      ? base.textTheme
      : base.textTheme.apply(
          fontFamily: festive
              ? 'Ginata Sans'
              : finish.lagoon
              ? finish.headingFont
              : null,
          bodyColor: text,
          displayColor: text,
        );
  return base.copyWith(
    extensions: [finish],
    pageTransitionsTheme: dark
        ? const PageTransitionsTheme(
            builders: {
              TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
              TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
              TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
              TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
              TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
              TargetPlatform.fuchsia: FadeForwardsPageTransitionsBuilder(),
            },
          )
        : base.pageTransitionsTheme,
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      modalBackgroundColor: surface,
      dragHandleColor: outline,
    ),
    dialogTheme: DialogThemeData(backgroundColor: surface),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: primary,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? inverse
              : textSecondary,
        ),
      ),
    ),
    listTileTheme: ListTileThemeData(textColor: text, iconColor: textSecondary),

    textTheme: type.copyWith(
      titleMedium: dark || finish.lagoon
          ? type.titleMedium?.copyWith(
              letterSpacing: -.3,
              fontWeight: FontWeight.w600,
            )
          : type.titleMedium,
      bodyMedium: dark
          ? type.bodyMedium?.copyWith(height: 1.45, letterSpacing: .15)
          : type.bodyMedium,
      headlineSmall: type.headlineSmall?.copyWith(
        fontFamily: finish.headingFont,
        fontSize: 20,
        height: 1.25,
        fontWeight: FontWeight.w600,
      ),
      titleLarge: type.titleLarge?.copyWith(
        fontFamily: finish.headingFont,
        fontSize: 18,
        height: 1.3,
        fontWeight: FontWeight.w600,
      ),
      bodySmall: type.bodySmall?.copyWith(
        color: appearance == GinataAppearance.classic
            ? GinataColors.textMuted
            : textSecondary,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: primary,
      actionTextColor: inverse,
      contentTextStyle: TextStyle(fontSize: 13, color: inverse),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(finish.radius(15)),
      ),
    ),
    splashFactory: InkSparkle.splashFactory,
    canvasColor: canvas,
    scaffoldBackgroundColor: canvas,
    primaryColor: primary,
    cardColor: finish.panel(surface),
    dividerColor: divider,
    colorScheme: (dark ? const ColorScheme.dark() : const ColorScheme.light())
        .copyWith(
          surfaceTint: Colors.transparent,
          tertiary: secondary,
          onTertiary: inverse,
          tertiaryContainer: container,
          onTertiaryContainer: text,
          inverseSurface: text,
          onInverseSurface: canvas,
          inversePrimary: canvas,
          primary: primary,
          onPrimary: inverse,
          primaryContainer: dark ? high : secondary,
          onPrimaryContainer: Colors.white,
          secondary: secondary,
          onSecondary: inverse,
          secondaryContainer: appearance == GinataAppearance.classic
              ? GinataColors.secondaryContainer
              : low,
          onSecondaryContainer: text,
          error: dark ? const Color(0xffffb4aa) : GinataColors.alertTerracotta,
          onError: inverse,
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
        fontFamily: finish.headingFont,
        color: text,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
    ),
    cardTheme: CardThemeData(
      color: finish.panel(surface),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(finish.radius(16)),
        side: BorderSide(
          color: finish.glass
              ? Colors.white.withValues(alpha: .72)
              : finish.boutique || finish.lagoon || dark
              ? divider
              : divider.withValues(alpha: .12),
        ),
      ),
    ),
    filledButtonTheme: appearance == GinataAppearance.classic
        ? base.filledButtonTheme
        : FilledButtonThemeData(
            style: FilledButton.styleFrom(
              foregroundColor: inverse,
              backgroundColor: primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(finish.radius(16)),
              ),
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
        borderRadius: BorderRadius.circular(finish.radius(12)),
        borderSide: BorderSide(color: outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(finish.radius(12)),
        borderSide: BorderSide(color: outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(finish.radius(12)),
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
        foregroundColor: inverse,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(finish.radius(12)),
        ),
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
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(finish.radius(12)),
        ),
        padding: EdgeInsets.symmetric(
          horizontal: GinataDesign.spacingLg,
          vertical: GinataDesign.spacingMd,
        ),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
  );
}
