import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';

import '../assets_provider.dart';

/// Feedback banner showing the outcome of a batch file import operation.
class AssetBatchBanner extends StatelessWidget {
  const AssetBatchBanner({
    super.key,
    required this.report,
    required this.onDismiss,
  });

  final AssetBatchReport report;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;
    final bool hasFailures = report.hasFailures;

    final Color bgColor = hasFailures
        ? colors.warning.withValues(alpha: 0.12)
        : colors.success.withValues(alpha: 0.12);

    final Color borderColor = hasFailures
        ? colors.warning.withValues(alpha: 0.4)
        : colors.success.withValues(alpha: 0.4);

    final String titleText = () {
      final List<String> parts = <String>[];
      if (report.importedCount > 0) {
        final String s = report.importedCount == 1 ? 'file' : 'files';
        parts.add('Imported ${report.importedCount} $s');
      }
      if (report.deduplicatedCount > 0) {
        final String s = report.deduplicatedCount == 1 ? 'file' : 'files';
        parts.add('${report.deduplicatedCount} duplicate $s skipped');
      }
      if (report.hasFailures) {
        final String s = report.failures.length == 1
            ? 'file failed'
            : 'files failed';
        parts.add('${report.failures.length} $s');
      }
      return parts.join(' · ');
    }();

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppIcon(
            hasFailures ? AppIcons.close : AppIcons.import,
            size: AppIconSize.md,
            color: hasFailures ? colors.warning : colors.success,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  titleText,
                  style: theme.typography.bodyStrong.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
                if (hasFailures) ...<Widget>[
                  const SizedBox(height: AppSpacing.xs),
                  for (final String failure in report.failures)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        '• $failure',
                        style: theme.typography.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          AppPressable(
            onPressed: onDismiss,
            semanticLabel: 'Dismiss import report',
            builder: (BuildContext context, Set<WidgetState> states) {
              return Padding(
                padding: const EdgeInsets.all(AppSpacing.xs),
                child: AppIcon(
                  AppIcons.close,
                  size: AppIconSize.sm,
                  color: colors.textSecondary,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
