import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import '../tokens/app_colors.dart';
import '../tokens/design_tokens.dart';
import 'app_pressable.dart';

/// Interactive toggle switch of the Kadra design system.
///
/// Features smooth animated state transitions, focus ring highlight,
/// keyboard toggle (Space/Enter), and screen reader accessibility semantics.
class AppToggle extends StatelessWidget {
  const AppToggle({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.description,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
  });

  /// Current toggle state.
  final bool value;

  /// Callback when toggled. If null, the toggle is disabled.
  final ValueChanged<bool>? onChanged;

  /// Optional label displayed beside the toggle.
  final String? label;

  /// Optional sub-label or description.
  final String? description;

  /// Focus node for keyboard interactions.
  final FocusNode? focusNode;

  /// Whether to autofocus when the widget mounts.
  final bool autofocus;

  /// Accessibility semantic label.
  final String? semanticLabel;

  bool get _enabled => onChanged != null;

  void _handleTap() {
    if (_enabled) {
      onChanged?.call(!value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    final Widget toggleWidget = AppPressable(
      onPressed: _enabled ? _handleTap : null,
      focusNode: focusNode,
      autofocus: autofocus,
      selected: value,
      semanticLabel: semanticLabel ?? label,
      builder: (BuildContext context, Set<WidgetState> states) {
        final bool isFocused = states.contains(WidgetState.focused);
        final bool isHovered = states.contains(WidgetState.hovered);
        final bool isPressed = states.contains(WidgetState.pressed);

        const double trackWidth = 40.0;
        const double trackHeight = 22.0;
        const double thumbDiameter = 16.0;

        final Color trackColor;
        final Color borderColor;
        final Color thumbColor;

        if (!_enabled) {
          trackColor = colors.surfaceSunken;
          borderColor = colors.border;
          thumbColor = colors.textDisabled;
        } else if (value) {
          trackColor = isPressed
              ? colors.accentPressed
              : isHovered
              ? colors.accentHover
              : colors.accent;
          borderColor = trackColor;
          thumbColor = colors.textOnAccent;
        } else {
          trackColor = colors.surfaceSunken;
          borderColor = isHovered ? colors.borderStrong : colors.border;
          thumbColor = isHovered ? colors.textPrimary : colors.textSecondary;
        }

        return Container(
          constraints: BoxConstraints(
            minHeight: theme.density.minHitTarget,
            minWidth: theme.density.minHitTarget,
          ),
          alignment: Alignment.center,
          child: AnimatedContainer(
            duration: AppMotion.resolve(context, AppMotion.fast),
            curve: AppMotion.standard,
            width: trackWidth,
            height: trackHeight,
            padding: const EdgeInsets.all(2.0),
            decoration: BoxDecoration(
              color: trackColor,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: Border.all(color: borderColor),
              boxShadow: isFocused && _enabled
                  ? <BoxShadow>[
                      BoxShadow(
                        color: colors.focusRing.withValues(alpha: 0.45),
                        spreadRadius: 2.5,
                      ),
                    ]
                  : null,
            ),
            child: AnimatedAlign(
              duration: AppMotion.resolve(context, AppMotion.fast),
              curve: AppMotion.emphasized,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: thumbDiameter,
                height: thumbDiameter,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: thumbColor,
                  boxShadow: AppElevation.of(1, theme.brightness),
                ),
              ),
            ),
          ),
        );
      },
    );

    if (label == null && description == null) {
      return Semantics(
        toggled: value,
        enabled: _enabled,
        label: semanticLabel,
        child: toggleWidget,
      );
    }

    return Semantics(
      toggled: value,
      enabled: _enabled,
      label: semanticLabel ?? label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _enabled ? _handleTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              toggleWidget,
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (label != null)
                      Text(
                        label!,
                        style: theme.typography.body.copyWith(
                          color: _enabled
                              ? colors.textPrimary
                              : colors.textDisabled,
                        ),
                      ),
                    if (description != null) ...<Widget>[
                      const SizedBox(height: 2.0),
                      Text(
                        description!,
                        style: theme.typography.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
