import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';

/// Empty state placeholder shown when the library or filtered view contains no assets.
class AssetEmptyView extends StatelessWidget {
  const AssetEmptyView({
    super.key,
    required this.onImport,
    this.isFiltered = false,
  });

  final VoidCallback onImport;
  final bool isFiltered;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.xxxl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: colors.surfaceSunken,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: AppIcon(
                  AppIcons.folderOpen,
                  size: 36,
                  color: colors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              isFiltered ? 'No matching media assets' : 'No media assets yet',
              style: theme.typography.heading.copyWith(
                color: colors.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              isFiltered ? 'Try adjusting your search query or media filter.' : 'Drop images, videos, or audio files anywhere or click Import below.',
              style: theme.typography.body.copyWith(
                color: colors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xl),
            AppButton(
              label: 'Import Media',
              icon: AppIcons.import,
              variant: AppButtonVariant.primary,
              onPressed: onImport,
            ),
          ],
        ),
      ),
    );
  }
}
