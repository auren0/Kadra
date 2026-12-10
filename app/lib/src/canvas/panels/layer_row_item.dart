import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';

import '../models/canvas_document_models.dart';

/// Interactive row representing a single layer in the [LayerTreePanel].
class LayerRowItem extends StatelessWidget {
  const LayerRowItem({
    super.key,
    required this.node,
    required this.isSelected,
    this.isPrimary = false,
    this.depth = 0,
    this.isEffectivelyLocked,
    required this.onTap,
    this.onShiftTap,
    required this.onToggleVisibility,
    required this.onToggleLock,
    this.isDragTarget = false,
    this.isDragAbove = false,
  });

  /// Snapshot of the scene element.
  final NodeSnapshot node;

  /// Whether this layer is part of the current selection.
  final bool isSelected;

  /// Whether this layer is the primary selection.
  final bool isPrimary;

  /// Indentation depth for nested groups (0 = root level).
  final int depth;

  /// Optional effective lock override accounting for ancestor groups.
  final bool? isEffectivelyLocked;

  /// Resolved effective lock state accounting for ancestor groups.
  bool get effectiveLocked => isEffectivelyLocked ?? node.isLocked;

  /// True when the layer is locked solely via an ancestor group.
  bool get isLockedByAncestor => effectiveLocked && !node.isLocked;

  /// Callback when row is clicked.
  final VoidCallback onTap;

  /// Callback when row is Shift/Ctrl clicked (multi-selection toggle).
  final VoidCallback? onShiftTap;

  /// Callback to toggle visibility.
  final VoidCallback onToggleVisibility;

  /// Callback to toggle lock status.
  final VoidCallback onToggleLock;

  /// Whether this row is currently the drop target during a reorder gesture.
  final bool isDragTarget;

  /// Whether the insertion line should be drawn above (true) or below (false).
  final bool isDragAbove;

  AppIconGlyph _getNodeIcon(NodeKindSnapshot kind) {
    switch (kind) {
      case TextNodeSnapshot():
        return AppIcons.text;
      case ShapeNodeSnapshot():
        return AppIcons.shapes;
      case ImageNodeSnapshot():
        return AppIcons.image;
      case VideoNodeSnapshot():
        return AppIcons.videoClip;
      case GroupNodeSnapshot():
        return AppIcons.layers;
      case UnknownNodeSnapshot():
        return AppIcons.shapes;
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    final Color bgColor = isSelected
        ? colors.selection.withValues(alpha: isPrimary ? 0.22 : 0.14)
        : colors.surface;

    final double minHeight = theme.density.minHitTarget;

    return Semantics(
      label: 'Layer ${node.name}',
      selected: isSelected,
      button: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          AppPressable(
            onPressed: () {
              final bool isModifierPressed =
                  HardwareKeyboard.instance.isShiftPressed ||
                  HardwareKeyboard.instance.isControlPressed ||
                  HardwareKeyboard.instance.isMetaPressed;
              if (isModifierPressed && onShiftTap != null) {
                onShiftTap!();
              } else {
                onTap();
              }
            },
            builder: (BuildContext context, Set<WidgetState> states) {
              final bool isHovered = states.contains(WidgetState.hovered);
              return Container(
                height: minHeight.clamp(36.0, 48.0),
                decoration: BoxDecoration(
                  color: isHovered
                      ? (isSelected
                            ? colors.selection.withValues(alpha: 0.28)
                            : colors.surfaceHover)
                      : bgColor,
                  border: Border(
                    bottom: BorderSide(
                      color: colors.border.withValues(alpha: 0.5),
                    ),
                  ),
                ),
                padding: EdgeInsets.only(
                  left: AppSpacing.sm + (depth * 16.0),
                  right: AppSpacing.xs,
                ),
                child: Row(
                  children: <Widget>[
                    // Node Type Icon
                    AppIcon(
                      _getNodeIcon(node.kind),
                      size: AppIconSize.sm,
                      color: isSelected ? colors.accent : colors.textSecondary,
                    ),
                    const SizedBox(width: AppSpacing.sm),

                    // Node Name
                    Expanded(
                      child: Text(
                        node.name,
                        style: theme.typography.body.copyWith(
                          color: node.isVisible
                              ? colors.textPrimary
                              : colors.textDisabled,
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),

                    // Inherited Lock Indicator (when locked by an ancestor group)
                    if (isLockedByAncestor)
                      Semantics(
                        label: 'Inherited lock on layer ${node.name}',
                        child: Container(
                          key: ValueKey<String>(
                            'layer-inherited-lock-${node.id}',
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xxs,
                            vertical: 2,
                          ),
                          child: AppIcon(
                            AppIcons.locked,
                            size: AppIconSize.sm,
                            color: colors.warning.withValues(alpha: 0.65),
                          ),
                        ),
                      ),

                    // Lock Toggle Button (controls this node's own isLocked flag)
                    AppPressable(
                      onPressed: onToggleLock,
                      semanticLabel: node.isLocked
                          ? 'Unlock layer ${node.name}'
                          : 'Lock layer ${node.name}',
                      builder: (BuildContext context, Set<WidgetState> states) {
                        return Container(
                          padding: const EdgeInsets.all(AppSpacing.xs),
                          child: AppIcon(
                            node.isLocked ? AppIcons.locked : AppIcons.unlocked,
                            size: AppIconSize.sm,
                            color: node.isLocked
                                ? colors.warning
                                : colors.textDisabled,
                          ),
                        );
                      },
                    ),

                    // Visibility Toggle Button
                    AppPressable(
                      onPressed: onToggleVisibility,
                      semanticLabel: node.isVisible
                          ? 'Hide layer ${node.name}'
                          : 'Show layer ${node.name}',
                      builder: (BuildContext context, Set<WidgetState> states) {
                        return Container(
                          padding: const EdgeInsets.all(AppSpacing.xs),
                          child: AppIcon(
                            node.isVisible ? AppIcons.visible : AppIcons.hidden,
                            size: AppIconSize.sm,
                            color: node.isVisible
                                ? colors.textSecondary
                                : colors.textDisabled,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              );
            },
          ),

          // Reorder Drop Indicator Line
          if (isDragTarget)
            Positioned(
              left: 0,
              right: 0,
              top: isDragAbove ? -1.5 : null,
              bottom: isDragAbove ? null : -1.5,
              child: Container(
                height: 3,
                decoration: BoxDecoration(
                  color: colors.accent,
                  borderRadius: BorderRadius.circular(1.5),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: colors.accent.withValues(alpha: 0.5),
                      blurRadius: 4,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
