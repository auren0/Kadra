import 'package:flutter/widgets.dart';

import '../icons/app_icon.dart';
import '../icons/app_icons.dart';
import '../theme/app_theme.dart';
import '../tokens/app_colors.dart';
import '../tokens/design_tokens.dart';
import 'app_pressable.dart';

enum AppButtonVariant { primary, secondary, ghost, danger }

/// Text (+ optional icon) button of the design system.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = AppButtonVariant.secondary,
    this.autofocus = false,
    this.focusNode,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppIconGlyph? icon;
  final AppButtonVariant variant;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    return AppPressable(
      onPressed: onPressed,
      autofocus: autofocus,
      focusNode: focusNode,
      builder: (BuildContext context, Set<WidgetState> states) {
        final _ButtonColors c = _resolve(theme.colors, states);
        return AnimatedContainer(
          duration: AppMotion.resolve(context, AppMotion.fast),
          curve: AppMotion.standard,
          constraints: BoxConstraints(
            minHeight: theme.density.controlHeight,
            minWidth: theme.density.minHitTarget,
          ),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          decoration: BoxDecoration(
            color: c.background,
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(color: c.border),
            boxShadow: states.contains(WidgetState.focused)
                ? <BoxShadow>[
                    BoxShadow(color: theme.colors.focusRing, spreadRadius: 2),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                AppIcon(icon!, size: AppIconSize.md, color: c.foreground),
                const SizedBox(width: AppSpacing.sm),
              ],
              Text(
                label,
                style: theme.typography.label.copyWith(color: c.foreground),
              ),
            ],
          ),
        );
      },
    );
  }

  _ButtonColors _resolve(AppColors colors, Set<WidgetState> states) {
    final bool disabled = states.contains(WidgetState.disabled);
    final bool pressed = states.contains(WidgetState.pressed);
    final bool hovered = states.contains(WidgetState.hovered);
    const Color transparent = Color(0x00000000);
    if (disabled) {
      return _ButtonColors(
        background: variant == AppButtonVariant.ghost
            ? transparent
            : colors.surfaceSunken,
        foreground: colors.textDisabled,
        border: variant == AppButtonVariant.ghost ? transparent : colors.border,
      );
    }
    switch (variant) {
      case AppButtonVariant.primary:
        final Color bg = pressed
            ? colors.accentPressed
            : hovered
            ? colors.accentHover
            : colors.accent;
        return _ButtonColors(
          background: bg,
          foreground: colors.textOnAccent,
          border: bg,
        );
      case AppButtonVariant.danger:
        final Color bg = hovered || pressed
            ? colors.dangerHover
            : colors.danger;
        return _ButtonColors(
          background: bg,
          foreground: colors.textOnAccent,
          border: bg,
        );
      case AppButtonVariant.secondary:
        return _ButtonColors(
          background: pressed
              ? colors.surfacePressed
              : hovered
              ? colors.surfaceHover
              : colors.surface,
          foreground: colors.textPrimary,
          border: colors.borderStrong,
        );
      case AppButtonVariant.ghost:
        return _ButtonColors(
          background: pressed
              ? colors.surfacePressed
              : hovered
              ? colors.surfaceHover
              : transparent,
          foreground: colors.textPrimary,
          border: transparent,
        );
    }
  }
}

/// Square icon-only button. [semanticLabel] is mandatory for accessibility.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.selected = false,
  });

  final AppIconGlyph icon;
  final String semanticLabel;
  final VoidCallback? onPressed;

  /// Selected buttons show the Filled icon variant.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    return AppPressable(
      onPressed: onPressed,
      selected: selected,
      semanticLabel: semanticLabel,
      builder: (BuildContext context, Set<WidgetState> states) {
        final AppColors colors = theme.colors;
        final double side = theme.density.minHitTarget;
        final Color bg = states.contains(WidgetState.pressed)
            ? colors.surfacePressed
            : states.contains(WidgetState.hovered) || selected
            ? colors.surfaceHover
            : const Color(0x00000000);
        return AnimatedContainer(
          duration: AppMotion.resolve(context, AppMotion.fast),
          width: side,
          height: side,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadii.md),
            boxShadow: states.contains(WidgetState.focused)
                ? <BoxShadow>[
                    BoxShadow(color: colors.focusRing, spreadRadius: 2),
                  ]
                : null,
          ),
          child: AppIcon(
            icon,
            filled: selected,
            color: states.contains(WidgetState.disabled)
                ? colors.textDisabled
                : selected
                ? colors.accent
                : colors.textPrimary,
          ),
        );
      },
    );
  }
}

@immutable
class _ButtonColors {
  const _ButtonColors({
    required this.background,
    required this.foreground,
    required this.border,
  });

  final Color background;
  final Color foreground;
  final Color border;
}
