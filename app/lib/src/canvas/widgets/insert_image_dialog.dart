import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

import '../../assets/assets_provider.dart';

/// Opens a dialog allowing the user to insert a PNG/JPEG image from the
/// project's content-addressed asset library onto the active canvas.
///
/// On Web, displays an honest capability notice instead of calling native code.
Future<void> showInsertImageDialog(
  BuildContext context, {
  required Future<void> Function(AssetRecord asset) onSelectAsset,
  bool isWebOverride = kIsWeb,
}) {
  return showAppDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) => AppDialog(
      title: const Text('Insert Image'),
      content: _InsertImageDialogBody(
        onSelectAsset: onSelectAsset,
        isWeb: isWebOverride,
      ),
      actions: <Widget>[
        AppButton(
          label: 'Close',
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(dialogContext).pop(),
        ),
      ],
    ),
  );
}

class _InsertImageDialogBody extends ConsumerStatefulWidget {
  const _InsertImageDialogBody({
    required this.onSelectAsset,
    required this.isWeb,
  });

  final Future<void> Function(AssetRecord asset) onSelectAsset;
  final bool isWeb;

  @override
  ConsumerState<_InsertImageDialogBody> createState() =>
      _InsertImageDialogBodyState();
}

class _InsertImageDialogBodyState
    extends ConsumerState<_InsertImageDialogBody> {
  bool _importing = false;
  String? _statusMessage;

  Future<void> _importImageFile() async {
    setState(() {
      _importing = true;
      _statusMessage = null;
    });
    try {
      const XTypeGroup imageGroup = XTypeGroup(
        label: 'Images (PNG, JPEG)',
        extensions: <String>['png', 'jpg', 'jpeg'],
      );
      final List<XFile> files = await openFiles(
        acceptedTypeGroups: const <XTypeGroup>[imageGroup],
      );
      if (files.isEmpty) return;

      final List<String> paths = files
          .map((XFile f) => f.path)
          .where((String p) => p.isNotEmpty)
          .toList();
      if (paths.isEmpty) return;

      final AssetBatchReport summary = await ref
          .read(assetListProvider.notifier)
          .importFiles(paths);
      if (!mounted) return;
      if (summary.failures.isNotEmpty) {
        setState(() {
          _statusMessage = summary.failures.first;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Import failed: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _importing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    if (widget.isWeb) {
      return AppSurface(
        key: const ValueKey<String>('web-image-limitation-notice'),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            AppIcon(AppIcons.warning, color: colors.warning),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                'Local image rendering from disk is not available in Web preview yet. '
                'Use the desktop app for full SQLite + PNG/JPEG rendering (Web WASM/OPFS is scheduled for Phase P8).',
                style: theme.typography.body,
              ),
            ),
          ],
        ),
      );
    }

    final AsyncValue<List<AssetRecord>> assetsAsync = ref.watch(
      assetListProvider,
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 340),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              AppButton(
                key: const ValueKey<String>('insert-image-import-button'),
                label: _importing ? 'Importing…' : 'Import PNG / JPEG',
                icon: AppIcons.import,
                variant: AppButtonVariant.secondary,
                onPressed: _importing ? null : _importImageFile,
              ),
            ],
          ),
          if (_statusMessage != null) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Text(
              _statusMessage!,
              style: theme.typography.caption.copyWith(color: colors.danger),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Flexible(
            child: assetsAsync.when(
              loading: () => Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  'Loading asset library…',
                  style: theme.typography.body,
                ),
              ),
              error: (Object err, _) => Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Text(
                  'Failed to load assets: $err',
                  style: theme.typography.body.copyWith(color: colors.danger),
                ),
              ),
              data: (List<AssetRecord> allAssets) {
                final List<AssetRecord> images = allAssets
                    .where(
                      (AssetRecord a) =>
                          a.kind == AssetKind.image &&
                          const <String>{
                            'png',
                            'jpg',
                            'jpeg',
                          }.contains(a.fileExtension.toLowerCase()),
                    )
                    .toList(growable: false);

                if (images.isEmpty) {
                  return AppSurface(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Text(
                      'No PNG or JPEG images in the asset library yet. '
                      'Click "Import PNG / JPEG" to copy an image into project storage.',
                      style: theme.typography.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  shrinkWrap: true,
                  itemCount: images.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.xs),
                  itemBuilder: (BuildContext context, int index) {
                    final AssetRecord asset = images[index];
                    return AppPressable(
                      key: ValueKey<String>('insert-image-item-${asset.id}'),
                      onPressed: () async {
                        final NavigatorState nav = Navigator.of(context);
                        await widget.onSelectAsset(asset);
                        if (nav.mounted) {
                          nav.pop();
                        }
                      },
                      builder: (BuildContext context, Set<WidgetState> states) {
                        final bool hovered = states.contains(
                          WidgetState.hovered,
                        );
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.sm,
                          ),
                          decoration: BoxDecoration(
                            color: hovered
                                ? colors.surfaceHover
                                : colors.surface,
                            borderRadius: BorderRadius.circular(AppRadii.md),
                            border: Border.all(color: colors.border),
                          ),
                          child: Row(
                            children: <Widget>[
                              AppIcon(AppIcons.image, color: colors.accent),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      asset.name,
                                      style: theme.typography.bodyStrong,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      '${asset.fileExtension.toUpperCase()} · ${asset.formattedByteSize}',
                                      style: theme.typography.caption.copyWith(
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
