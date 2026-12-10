import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

import 'assets_provider.dart';
import 'models/asset_filter.dart';
import 'widgets/asset_batch_banner.dart';
import 'widgets/asset_card.dart';
import 'widgets/asset_drop_zone.dart';
import 'widgets/asset_empty_view.dart';

/// Full-featured Asset Library view for Kadra.
///
/// Features:
/// - "Import" button using system file picker (`file_selector`).
/// - Drag-and-drop zone using `super_drag_and_drop` (`AssetDropZone`).
/// - Real-time file name and extension search.
/// - Media kind filter tabs (All, Images, Videos, Audio).
/// - Responsive grid of media assets with metadata, format badges, and size.
/// - Single-file and batch error handling with non-blocking resilience.
/// - Zero overflow on compact and mobile screens.
class AssetLibraryView extends ConsumerStatefulWidget {
  const AssetLibraryView({super.key});

  @override
  ConsumerState<AssetLibraryView> createState() => _AssetLibraryViewState();
}

class _AssetLibraryViewState extends ConsumerState<AssetLibraryView> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleFilePicker() async {
    final FilePickerCallback picker = ref.read(filePickerCallbackProvider);
    final List<String> paths = await picker();
    if (paths.isNotEmpty) {
      await ref.read(assetListProvider.notifier).importFiles(paths);
    }
  }

  Future<void> _handleDrop(List<String> paths) async {
    if (paths.isNotEmpty) {
      await ref.read(assetListProvider.notifier).importFiles(paths);
    }
  }

  Future<void> _handleDelete(String assetId) async {
    await ref.read(assetListProvider.notifier).removeAsset(assetId);
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;
    final AsyncValue<List<AssetRecord>> filteredAssetsAsync = ref.watch(
      filteredAssetsProvider,
    );
    final AssetBatchReport? report = ref.watch(assetBatchReportProvider);
    final bool isImporting = ref.watch(isImportingProvider);
    final AssetKindFilter activeKind = ref.watch(assetKindFilterProvider);
    final String searchQuery = ref.watch(assetSearchQueryProvider);

    return AssetDropZone(
      onFilesDropped: _handleDrop,
      child: Container(
        color: colors.background,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Top Bar: Title & Import Button
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    'Asset Library',
                    style: theme.typography.title.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  AppButton(
                    label: 'Import',
                    icon: AppIcons.import,
                    variant: AppButtonVariant.primary,
                    onPressed: _handleFilePicker,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),

              // Search & Filter Row
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final bool isNarrow = constraints.maxWidth < 600;
                  final Widget searchField = SizedBox(
                    width: isNarrow ? double.infinity : 280,
                    child: AppTextField(
                      controller: _searchController,
                      placeholder: 'Search media...',
                      prefix: AppIcon(
                        AppIcons.search,
                        size: AppIconSize.sm,
                        color: colors.textSecondary,
                      ),
                      suffix: _searchController.text.isNotEmpty
                          ? AppIconButton(
                              icon: AppIcons.close,
                              semanticLabel: 'Clear search',
                              onPressed: () {
                                _searchController.clear();
                                ref
                                    .read(assetSearchQueryProvider.notifier)
                                    .clear();
                                setState(() {});
                              },
                            )
                          : null,
                      onChanged: (String val) {
                        ref
                            .read(assetSearchQueryProvider.notifier)
                            .setQuery(val);
                        setState(() {});
                      },
                    ),
                  );

                  final Widget kindFilterPills = SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        for (final AssetKindFilter filter
                            in AssetKindFilter.values)
                          Padding(
                            padding: const EdgeInsets.only(
                              right: AppSpacing.sm,
                            ),
                            child: _FilterPill(
                              label: filter.label,
                              isSelected: activeKind == filter,
                              onTap: () {
                                ref
                                    .read(assetKindFilterProvider.notifier)
                                    .setFilter(filter);
                              },
                            ),
                          ),
                      ],
                    ),
                  );

                  if (isNarrow) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        searchField,
                        const SizedBox(height: AppSpacing.md),
                        kindFilterPills,
                      ],
                    );
                  }

                  return Row(
                    children: <Widget>[
                      searchField,
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(child: kindFilterPills),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.lg),

              // In-progress import banner
              if (isImporting)
                Container(
                  margin: const EdgeInsets.only(bottom: AppSpacing.lg),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.md,
                  ),
                  decoration: BoxDecoration(
                    color: colors.accent.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    border: Border.all(
                      color: colors.accent.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      AppIcon(
                        AppIcons.import,
                        size: AppIconSize.md,
                        color: colors.accent,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Text(
                        'Importing media files…',
                        style: theme.typography.bodyStrong.copyWith(
                          color: colors.accent,
                        ),
                      ),
                    ],
                  ),
                ),

              // Batch Report Banner (success / failure feedback)
              if (report != null)
                AssetBatchBanner(
                  report: report,
                  onDismiss: () {
                    ref.read(assetBatchReportProvider.notifier).dismiss();
                  },
                ),

              // Media Assets Grid or Empty/Loading States
              filteredAssetsAsync.when(
                loading: () => Container(
                  height: 180,
                  alignment: Alignment.center,
                  child: Text(
                    'Loading media assets…',
                    style: theme.typography.body.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                error: (Object error, StackTrace? _) => Container(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(AppRadii.lg),
                    border: Border.all(
                      color: colors.danger.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    children: <Widget>[
                      AppIcon(
                        AppIcons.error,
                        size: AppIconSize.xl,
                        color: colors.danger,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Failed to load media assets',
                        style: theme.typography.heading.copyWith(
                          color: colors.danger,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        error.toString(),
                        style: theme.typography.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      AppButton(
                        label: 'Retry',
                        variant: AppButtonVariant.secondary,
                        onPressed: () => ref.invalidate(assetListProvider),
                      ),
                    ],
                  ),
                ),
                data: (List<AssetRecord> assets) {
                  if (assets.isEmpty) {
                    final bool isFiltered =
                        searchQuery.isNotEmpty ||
                        activeKind != AssetKindFilter.all;
                    return AssetEmptyView(
                      onImport: _handleFilePicker,
                      isFiltered: isFiltered,
                    );
                  }

                  return Wrap(
                    spacing: AppSpacing.lg,
                    runSpacing: AppSpacing.lg,
                    children: <Widget>[
                      for (final AssetRecord asset in assets)
                        AssetCard(
                          key: ValueKey<String>('asset_card_${asset.id}'),
                          asset: asset,
                          onDelete: () => _handleDelete(asset.id),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    return AppPressable(
      onPressed: onTap,
      semanticLabel: 'Filter by $label',
      builder: (BuildContext context, Set<WidgetState> states) {
        final bool isHovered = states.contains(WidgetState.hovered);
        return Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: isSelected
                ? colors.accent
                : isHovered
                ? colors.surfaceHover
                : colors.surfaceSunken,
            borderRadius: BorderRadius.circular(AppRadii.pill),
          ),
          child: Text(
            label,
            style: theme.typography.label.copyWith(
              color: isSelected ? colors.textOnAccent : colors.textSecondary,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        );
      },
    );
  }
}
