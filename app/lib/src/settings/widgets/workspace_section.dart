import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kadra_design/kadra_design.dart';

import '../models/user_preferences.dart';
import '../services/scratch_disk_service.dart';
import '../settings_provider.dart';

/// Section for configuring workspace paths and scratch disk caching.
class WorkspaceSection extends ConsumerStatefulWidget {
  const WorkspaceSection({super.key});

  @override
  ConsumerState<WorkspaceSection> createState() => _WorkspaceSectionState();
}

class _WorkspaceSectionState extends ConsumerState<WorkspaceSection> {
  late final TextEditingController _pathController;
  ScratchDiskValidationResult? _validationResult;
  String? _lastExternalPath;

  @override
  void initState() {
    super.initState();
    final UserPreferences? prefs = ref.read(userPreferencesProvider).value;
    final String initial =
        prefs?.scratchDiskPath ?? UserPreferences.defaultScratchDiskPath();
    _lastExternalPath = initial;
    _pathController = TextEditingController(text: initial);
    _validateInitialPath();
  }

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  Future<void> _validateInitialPath() async {
    final ScratchDiskService service = ref.read(scratchDiskServiceProvider);
    final ScratchDiskValidationResult res = await service.validatePath(
      _pathController.text,
    );
    if (mounted) {
      setState(() => _validationResult = res);
    }
  }

  Future<void> _handleBrowse() async {
    final DirectoryPickerCallback picker = ref.read(
      directoryPickerCallbackProvider,
    );
    final String? selected = await picker();
    if (selected != null && selected.isNotEmpty) {
      _pathController.text = selected;
      await _applyPath(selected);
    }
  }

  Future<void> _applyPath(String path) async {
    final ScratchDiskService service = ref.read(scratchDiskServiceProvider);
    final ScratchDiskValidationResult res = await service.validatePath(path);

    if (mounted) {
      setState(() {
        _validationResult = res;
      });

      if (res.isValid) {
        _lastExternalPath = path;
        await ref
            .read(userPreferencesProvider.notifier)
            .setScratchDiskPath(path);
      }
    }
  }

  Future<void> _handleResetDefault() async {
    final String defaultPath = UserPreferences.defaultScratchDiskPath();
    _pathController.text = defaultPath;
    await _applyPath(defaultPath);
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;
    final ScratchDiskService service = ref.watch(scratchDiskServiceProvider);
    final bool canBrowse = service.isCustomDirectorySupported;

    final AsyncValue<UserPreferences> prefsAsync = ref.watch(
      userPreferencesProvider,
    );
    final UserPreferences prefs =
        prefsAsync.value ?? UserPreferences.defaults();

    // Sync controller only if external preference changed from outside
    if (prefs.scratchDiskPath != _lastExternalPath) {
      _lastExternalPath = prefs.scratchDiskPath;
      _pathController.text = prefs.scratchDiskPath;
      _validateInitialPath();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Scratch Disk & Cache',
          style: theme.typography.title.copyWith(color: colors.textPrimary),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Temporary location for waveform caches, render proxies, and intermediate export buffers.',
          style: theme.typography.body.copyWith(color: colors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.lg),

        // Path input and action buttons
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool isNarrow = constraints.maxWidth < 600;

            final Widget textField = AppTextField(
              controller: _pathController,
              placeholder: 'Enter scratch disk directory path...',
              prefix: AppIcon(
                AppIcons.folder,
                size: AppIconSize.sm,
                color: colors.textSecondary,
              ),
              onChanged: _applyPath,
              onSubmitted: _applyPath,
            );

            final Widget buttons = Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AppButton(
                  label: 'Browse...',
                  icon: AppIcons.folderOpen,
                  variant: AppButtonVariant.secondary,
                  onPressed: canBrowse ? _handleBrowse : null,
                ),
                const SizedBox(width: AppSpacing.sm),
                AppButton(
                  label: 'Reset Default',
                  variant: AppButtonVariant.secondary,
                  onPressed: _handleResetDefault,
                ),
              ],
            );

            if (isNarrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  textField,
                  const SizedBox(height: AppSpacing.sm),
                  buttons,
                ],
              );
            }

            return Row(
              children: <Widget>[
                Expanded(child: textField),
                const SizedBox(width: AppSpacing.md),
                buttons,
              ],
            );
          },
        ),

        const SizedBox(height: AppSpacing.sm),

        // Validation status badge
        if (_validationResult != null)
          _ValidationStatusBanner(result: _validationResult!),

        const SizedBox(height: AppSpacing.xl),

        // Advisory Note Box
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: colors.surfaceSunken,
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  AppIcon(
                    AppIcons.info,
                    size: AppIconSize.sm,
                    color: colors.accent,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    'Platform & Engine Notice',
                    style: theme.typography.label.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '• Changing the scratch disk does not delete or migrate existing cache files.\n'
                '• On Web, storage is managed securely within the browser Origin Private File System (OPFS).\n'
                '• Native Rust transcoding pipelines (Phases P5 & P6) will read this directory dynamically during background rendering.',
                style: theme.typography.caption.copyWith(
                  color: colors.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ValidationStatusBanner extends StatelessWidget {
  const _ValidationStatusBanner({required this.result});

  final ScratchDiskValidationResult result;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    final Color badgeColor = switch (result.status) {
      ScratchDiskStatus.valid => colors.success,
      ScratchDiskStatus.readOnly => colors.warning,
      ScratchDiskStatus.notFound => colors.danger,
      ScratchDiskStatus.unsupportedOnPlatform => colors.textSecondary,
    };

    final AppIconGlyph icon = switch (result.status) {
      ScratchDiskStatus.valid => AppIcons.checkmark,
      ScratchDiskStatus.readOnly => AppIcons.warning,
      ScratchDiskStatus.notFound => AppIcons.error,
      ScratchDiskStatus.unsupportedOnPlatform => AppIcons.info,
    };

    return Row(
      children: <Widget>[
        AppIcon(icon, size: AppIconSize.sm, color: badgeColor),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            result.message,
            style: theme.typography.caption.copyWith(
              color: badgeColor,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
