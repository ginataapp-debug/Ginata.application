import 'package:flutter/material.dart';
import 'ginata_theme.dart';

class GSpace {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
  static const double radiusSm = 10;
  static const double radiusMd = 14;
  static const double radiusLg = 18;
}

class GText {
  static const TextStyle title = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w700,
    height: 1.25,
  );
  static const TextStyle cardTitle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    height: 1.3,
  );
  static const TextStyle body = TextStyle(fontSize: 13, height: 1.4);
  static const TextStyle caption = TextStyle(fontSize: 12, height: 1.4);
  static const TextStyle label = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.2,
  );
}

enum GStatusTone { success, warning, danger, info, neutral }

class GStatusChip extends StatelessWidget {
  final String label;
  final GStatusTone tone;
  final IconData? icon;

  const GStatusChip({
    super.key,
    required this.label,
    this.tone = GStatusTone.neutral,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (bg, fg) = switch (tone) {
      GStatusTone.success =>
        isDark
            ? (const Color(0xFF163D2E), const Color(0xFF7ED6A7))
            : (GinataColors.successContainer, GinataColors.successSage),
      GStatusTone.warning =>
        isDark
            ? (const Color(0xFF493A16), const Color(0xFFFFC767))
            : (GinataColors.warningContainer, GinataColors.warningOchre),
      GStatusTone.danger =>
        isDark
            ? (const Color(0xFF4A2421), const Color(0xFFFFB4AB))
            : (GinataColors.errorContainer, GinataColors.alertTerracotta),
      GStatusTone.info =>
        isDark
            ? (const Color(0xFF1F3A32), const Color(0xFFB2DCC8))
            : (GinataColors.secondaryContainer, GinataColors.primary),
      GStatusTone.neutral =>
        isDark
            ? (const Color(0xFF1A2B26), const Color(0xFFB2C2BC))
            : (GinataColors.surfaceSubdued, GinataColors.textSecondary),
    };
    return Semantics(
      label: 'Status: $label',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: fg),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                label.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: fg,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class GinataButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool elevated;
  final bool outlined;
  final bool disabled;
  final GStatusTone? tone;
  final double height;
  final double borderRadius;
  final TextStyle? style;

  const GinataButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.elevated = true,
    this.outlined = false,
    this.disabled = false,
    this.tone,
    this.height = 48,
    this.borderRadius = 8,
    this.style,
  });

  Color _getButtonColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    if (disabled) {
      if (isDark) {
        return const Color(0xFF2A2A2A);
      }
      return Colors.grey.shade300;
    }

    if (tone != null) {
      final (bg, fg) = switch (tone!) {
        GStatusTone.success => isDark
            ? (const Color(0xFF163D2E), const Color(0xFF7ED6A7))
            : (GinataColors.successContainer, GinataColors.successSage),
        GStatusTone.warning => isDark
            ? (const Color(0xFF493A16), const Color(0xFFFFC767))
            : (GinataColors.warningContainer, GinataColors.warningOchre),
        GStatusTone.danger => isDark
            ? (const Color(0xFF4A2421), const Color(0xFFFFB4AB))
            : (GinataColors.errorContainer, GinataColors.alertTerracotta),
        GStatusTone.info => isDark
            ? (const Color(0xFF1F3A32), const Color(0xFFB2DCC8))
            : (GinataColors.secondaryContainer, GinataColors.primary),
        GStatusTone.neutral => isDark
            ? (const Color(0xFF1A2B26), const Color(0xFFB2C2BC))
            : (GinataColors.surfaceSubdued, GinataColors.textSecondary),
      };
      return bg;
    }

    if (outlined) {
      if (elevated) {
        // Outlined with elevated feel
        if (isDark) {
          return scheme.surface;
        }
        return Colors.white;
      }
      // Standard outlined
      if (isDark) {
        return scheme.surface;
      }
      return Colors.white;
    }

    // Elevated button
    if (elevated) {
      if (isDark) {
        return const Color(0xFF1A1A1A);
      }
      return GinataColors.primary;
    }

    // Default/transparent
    if (isDark) {
      return const Color(0xFF1A1A1A);
    }
    return GinataColors.background;
  }

  Color _getTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    if (disabled) {
      if (isDark) {
        return Colors.grey.shade400;
      }
      return Colors.grey.shade600;
    }

    if (tone != null) {
      final (_, fg) = switch (tone!) {
        GStatusTone.success => isDark
            ? (const Color(0xFF163D2E), const Color(0xFF7ED6A7))
            : (GinataColors.successContainer, GinataColors.successSage),
        GStatusTone.warning => isDark
            ? (const Color(0xFF493A16), const Color(0xFFFFC767))
            : (GinataColors.warningContainer, GinataColors.warningOchre),
        GStatusTone.danger => isDark
            ? (const Color(0xFF4A2421), const Color(0xFFFFB4AB))
            : (GinataColors.errorContainer, GinataColors.alertTerracotta),
        GStatusTone.info => isDark
            ? (const Color(0xFF1F3A32), const Color(0xFFB2DCC8))
            : (GinataColors.secondaryContainer, GinataColors.primary),
        GStatusTone.neutral => isDark
            ? (const Color(0xFF1A2B26), const Color(0xFFB2C2BC))
            : (GinataColors.surfaceSubdued, GinataColors.textSecondary),
      };
      return fg;
    }

    if (outlined) {
      if (isDark) {
        return scheme.onSurface;
      }
      return scheme.primary;
    }

    if (elevated) {
      if (isDark) {
        return Colors.white;
      }
      return Colors.white;
    }

    if (isDark) {
      return Colors.white;
    }
    return GinataColors.primary;
  }

  @override
  Widget build(BuildContext context) {
    final color = _getButtonColor(context);
    final textColor = _getTextColor(context);

    return ElevatedButton(
      onPressed: disabled ? null : onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: textColor,
        elevation: elevated ? 2 : 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        minimumSize: Size(double.infinity, height),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        textStyle: style ??
            const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
            ),
      ),
      child: Text(label),
    );
  }
}

class GinataInput extends StatelessWidget {
  final String label;
  final TextEditingController? controller;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final String? hintText;
  final bool enabled;
  final bool obscureText;
  final Widget? suffixIcon;
  final double borderRadius;
  final EdgeInsetsGeometry? contentPadding;
  final FormFieldSetter<String>? onSaved;

  const GinataInput({
    super.key,
    required this.label,
    this.controller,
    this.validator,
    this.keyboardType,
    this.hintText,
    this.enabled = true,
    this.obscureText = false,
    this.suffixIcon,
    this.borderRadius = 8,
    this.contentPadding,
    this.onSaved,
  });

  OutlineInputBorder _getBorder(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(borderRadius),
      borderSide: BorderSide(
        color: enabled
            ? (scheme.outline)
            : scheme.outline.withValues(alpha: 0.3),
        width: enabled ? 1 : 0.5,
      ),
    );
  }

  OutlineInputBorder _getFocusedBorder(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(borderRadius),
      borderSide: BorderSide(
        color: enabled ? GinataColors.primary : scheme.outline.withValues(alpha: 0.3),
        width: 1.5,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final border = _getBorder(context);
    final focusedBorder = _getFocusedBorder(context);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.fromBorderSide(border.borderSide),
      ),
      child: TextFormField(
        enabled: enabled,
        controller: controller,
        validator: validator,
        keyboardType: keyboardType,
        obscureText: obscureText,
        style: const TextStyle(color: GinataColors.textPrimary),
        decoration: InputDecoration(
          labelText: label,
          hintText: hintText,
          isDense: true,
          contentPadding: contentPadding ??
              EdgeInsets.symmetric(
                horizontal: GinataDesign.spacingSm,
                vertical: GinataDesign.spacingXs,
              ),
          border: border,
          focusedBorder: focusedBorder,
          enabledBorder: border,
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(borderRadius),
            borderSide: const BorderSide(color: GinataColors.alertTerracotta, width: 1),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(borderRadius),
            borderSide: const BorderSide(color: GinataColors.alertTerracotta, width: 1.5),
          ),
          filled: true,
          fillColor: enabled
              ? (Theme.of(context).brightness == Brightness.light
                  ? Colors.white
                  : const Color(0xFF16201C))
              : Colors.grey.shade200,
          suffixIcon: suffixIcon,
        ),
      ),
    );
  }
}

class GSectionCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;

  const GSectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(GSpace.md),
    this.margin = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF12201C) : GinataColors.surface;
    final border = isDark ? const Color(0xFF35463F) : const Color(0x14174A3F);
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(GSpace.radiusLg),
        border: Border.all(color: border),
        boxShadow: isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x08000000),
                  blurRadius: 12,
                  offset: Offset(0, 3),
                ),
              ],
      ),
      child: child,
    );
  }
}

class GSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const GSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(header: true, child: Text(title, style: GText.title)),
              if (subtitle != null) ...[
                const SizedBox(height: GSpace.xxs),
                Text(subtitle!, style: GText.caption),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: GSpace.xs), trailing!],
      ],
    );
  }
}

class GEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const GEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GSectionCard(
      padding: const EdgeInsets.symmetric(
        horizontal: GSpace.lg,
        vertical: GSpace.xxl,
      ),
      child: Column(
        children: [
          Icon(icon, size: 42, color: scheme.outline),
          const SizedBox(height: GSpace.sm),
          Text(title, style: GText.cardTitle, textAlign: TextAlign.center),
          const SizedBox(height: GSpace.xxs),
          Text(message, style: GText.caption, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: GSpace.md), action!],
        ],
      ),
    );
  }
}

class GErrorState extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const GErrorState({super.key, required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final errorColor = isDark
        ? const Color(0xFFFFB4AB)
        : GinataColors.alertTerracotta;
    return Container(
      padding: const EdgeInsets.all(GSpace.sm),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF4A2421) : GinataColors.errorContainer,
        borderRadius: BorderRadius.circular(GSpace.radiusMd),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: errorColor, size: 20),
          const SizedBox(width: GSpace.xs),
          Expanded(
            child: Text(message, style: GText.body.copyWith(color: errorColor)),
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class GLoadingState extends StatelessWidget {
  final String? message;

  const GLoadingState({super.key, this.message});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(GSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: scheme.primary),
            if (message != null) ...[
              const SizedBox(height: GSpace.sm),
              Text(message!, style: GText.caption, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
  }
}

class GInfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const GInfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: scheme.secondary),
          const SizedBox(width: GSpace.xs),
          SizedBox(width: 92, child: Text(label, style: GText.label)),
          Expanded(child: Text(value, style: GText.body, softWrap: true)),
        ],
      ),
    );
  }
}
