import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';

import '../models/project_summary.dart';

/// Card component representing a single project in the Project Hub grid.
class ProjectCard extends StatelessWidget {
  const ProjectCard({
    super.key,
    required this.project,
    required this.onOpen,
    this.onDelete,
  });

  final ProjectSummary project;
  final ValueChanged<ProjectSummary> onOpen;
  final ValueChanged<ProjectSummary>? onDelete;

  String _formatTimestamp(DateTime dt) {
    final DateTime now = DateTime.now();
    final Duration diff = now.difference(dt);
    if (diff.inMinutes < 2) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    return AppPressable(
      onPressed: () => onOpen(project),
      semanticLabel:
          'Project ${project.title}, ${project.dimensionLabel}, modified ${_formatTimestamp(project.updatedAt)}',
      builder: (BuildContext context, Set<WidgetState> states) {
        final bool isHovered = states.contains(WidgetState.hovered);
        final bool isFocused = states.contains(WidgetState.focused);
        final bool isPressed = states.contains(WidgetState.pressed);

        final Color borderColor = isFocused
            ? colors.accent
            : isHovered
            ? colors.borderStrong
            : colors.border;

        final Color surfaceColor = isPressed
            ? colors.surfacePressed
            : isHovered
            ? colors.surfaceHover
            : colors.surface;

        return AnimatedContainer(
          duration: AppMotion.resolve(context, AppMotion.fast),
          decoration: BoxDecoration(
            color: surfaceColor,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(color: borderColor),
            boxShadow: isFocused
                ? <BoxShadow>[
                    BoxShadow(
                      color: colors.focusRing.withValues(alpha: 0.4),
                      spreadRadius: 2.0,
                    ),
                  ]
                : AppElevation.of(isHovered ? 2 : 1, theme.brightness),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Visual Canvas Placeholder Thumbnail
              Expanded(
                child: Container(
                  color: colors.canvasBackdrop,
                  child: Center(
                    child: Container(
                      width: 80,
                      height: (80 / project.aspectRatio).clamp(40.0, 110.0),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(color: colors.border),
                        boxShadow: AppElevation.of(1, theme.brightness),
                      ),
                      child: Center(
                        child: AppIcon(
                          project.mode == 'video'
                              ? AppIcons.videoClip
                              : AppIcons.design,
                          size: AppIconSize.md,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Card Details Header
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      project.title,
                      style: theme.typography.bodyStrong,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Row(
                      children: <Widget>[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                            vertical: 1.0,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceSunken,
                            borderRadius: BorderRadius.circular(AppRadii.sm),
                            border: Border.all(color: colors.border),
                          ),
                          child: Text(
                            project.dimensionLabel,
                            style: theme.typography.caption.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Text(
                          '·  ${_formatTimestamp(project.updatedAt)}',
                          style: theme.typography.caption.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
