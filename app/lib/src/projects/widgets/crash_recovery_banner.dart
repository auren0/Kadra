import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';

import '../models/project_summary.dart';

/// Banner displayed when an uncommitted crash recovery snapshot is detected.
class CrashRecoveryBanner extends StatelessWidget {
  const CrashRecoveryBanner({
    super.key,
    required this.project,
    required this.onRecover,
    required this.onDismiss,
  });

  /// The project snapshot detected for recovery.
  final ProjectSummary project;

  /// Callback to restore the project.
  final VoidCallback onRecover;

  /// Callback to dismiss and discard the recovery snapshot.
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    return Semantics(
      container: true,
      liveRegion: true,
      label: 'Crash recovery notification',
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.lg),
        child: AppSurface(
          level: AppSurfaceLevel.raised,
          elevation: 2,
          padding: const EdgeInsets.all(AppSpacing.md),
          radius: AppRadii.lg,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: colors.warning.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: AppIcon(
                    AppIcons.warning,
                    size: AppIconSize.md,
                    color: colors.warning,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      'Unsaved project session detected',
                      style: theme.typography.bodyStrong,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'An unexpected shutdown occurred while editing "${project.title}" (${project.dimensionLabel}). Would you like to restore it?',
                      style: theme.typography.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                children: <Widget>[
                  AppButton(
                    label: 'Dismiss',
                    variant: AppButtonVariant.ghost,
                    onPressed: onDismiss,
                  ),
                  AppButton(
                    label: 'Recover Project',
                    variant: AppButtonVariant.primary,
                    icon: AppIcons.checkmark,
                    onPressed: onRecover,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
