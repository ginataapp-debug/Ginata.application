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
    final (bg, fg) = switch (tone) {
      GStatusTone.success => (GinataColors.successContainer, GinataColors.successSage),
      GStatusTone.warning => (GinataColors.warningContainer, GinataColors.warningOchre),
      GStatusTone.danger => (GinataColors.errorContainer, GinataColors.alertTerracotta),
      GStatusTone.info => (Theme.of(context).colorScheme.secondaryContainer, GinataColors.primaryOf(context)),
      GStatusTone.neutral => (GinataColors.surfaceSubduedOf(context), GinataColors.textSecondaryOf(context)),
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

    if (disabled) {
      return Colors.grey.shade300;
    }

    if (tone != null) {
      final (bg, fg) = switch (tone!) {
        GStatusTone.success => (GinataColors.successContainer, GinataColors.successSage),
        GStatusTone.warning => (GinataColors.warningContainer, GinataColors.warningOchre),
        GStatusTone.danger => (GinataColors.errorContainer, GinataColors.alertTerracotta),
        GStatusTone.info => (Theme.of(context).colorScheme.secondaryContainer, GinataColors.primaryOf(context)),
        GStatusTone.neutral => (GinataColors.surfaceSubduedOf(context), GinataColors.textSecondaryOf(context)),
      };
      return bg;
    }

    if (outlined) {
      if (elevated) {
        // Outlined with elevated feel
        return Colors.white;
      }
      // Standard outlined
      return Colors.white;
    }

    // Elevated button
    if (elevated) {
      return GinataColors.primaryOf(context);
    }

    // Default/transparent
    return GinataColors.backgroundOf(context);
  }

  Color _getTextColor(BuildContext context) {
    if (disabled) {
      return Colors.grey.shade600;
    }

    if (tone != null) {
      final (_, fg) = switch (tone!) {
        GStatusTone.success => (GinataColors.successContainer, GinataColors.successSage),
        GStatusTone.warning => (GinataColors.warningContainer, GinataColors.warningOchre),
        GStatusTone.danger => (GinataColors.errorContainer, GinataColors.alertTerracotta),
        GStatusTone.info => (Theme.of(context).colorScheme.secondaryContainer, GinataColors.primaryOf(context)),
        GStatusTone.neutral => (GinataColors.surfaceSubduedOf(context), GinataColors.textSecondaryOf(context)),
      };
      return fg;
    }

    if (outlined) {
      return Theme.of(context).colorScheme.primary;
    }

    if (elevated) {
      return Colors.white;
    }

    return GinataColors.primaryOf(context);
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
        style: TextStyle(color: GinataColors.textPrimaryOf(context)),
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
              ? Colors.white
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
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: GinataFinish.of(context).panel(Theme.of(context).colorScheme.surface),
        borderRadius: BorderRadius.circular(GinataFinish.of(context).radius(GSpace.radiusLg)),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        boxShadow: const [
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
    final colors = Theme.of(context).colorScheme;
    final offline = RegExp(
      r'socketexception|failed host lookup|network is unreachable|failed to fetch|no internet|clientexception|connection refused',
      caseSensitive: false,
    ).hasMatch(message);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(offline ? Icons.cloud_off_rounded : Icons.info_outline,
                  color: colors.onSurfaceVariant, size: 22),
              const SizedBox(width: 10),
              Expanded(child: Text(
                offline ? 'Check your connection and try again.' : message,
                style: TextStyle(color: colors.onSurface, height: 1.4),
              )),
            ],
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
              style: FilledButton.styleFrom(minimumSize: const Size(108, 46)),
            ),
          ],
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
