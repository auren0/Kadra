import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kadra_design/kadra_design.dart';

import '../../commands/app_commands.dart';
import '../../commands/shortcut_registry.dart';
import '../models/shortcut_binding.dart';
import '../settings_provider.dart';
import 'shortcut_capture_dialog.dart';

/// Section for viewing and customizing application-wide keyboard shortcuts.
class ShortcutsSection extends ConsumerWidget {
  const ShortcutsSection({super.key});

  void _openCaptureDialog(
    BuildContext context,
    WidgetRef ref,
    AppCommand command,
    AppShortcutRegistry registry,
  ) {
    showAppDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext dialogContext) {
        return ShortcutCaptureDialog(
          command: command,
          registry: registry,
          onSave: (ShortcutBinding binding) {
            ref.read(userPreferencesProvider.notifier).setCustomShortcut(
              command.id,
              <ShortcutBinding>[binding],
            );
          },
        );
      },
    );
  }

  void _handleResetAll(BuildContext context, WidgetRef ref) {
    showAppDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext dialogContext) {
        return AppDialog(
          titleText: 'Reset All Shortcuts',
          content: const Text(
            'Are you sure you want to restore all keyboard shortcuts to their factory defaults?',
          ),
          actions: <Widget>[
            AppButton(
              label: 'Cancel',
              variant: AppButtonVariant.secondary,
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
            AppButton(
              label: 'Reset All',
              variant: AppButtonVariant.primary,
              onPressed: () {
                ref.read(userPreferencesProvider.notifier).resetAllShortcuts();
                Navigator.of(dialogContext).pop();
              },
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;
    final AppShortcutRegistry registry = ref.watch(shortcutRegistryProvider);
    final TargetPlatform platform = registry.platform;
    final List<AppCommand> commands = registry.allCommands;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Keyboard Shortcuts',
                    style: theme.typography.title.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Customise key bindings for global commands. Conflicting combinations are detected automatically.',
                    style: theme.typography.body.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            AppButton(
              label: 'Reset All',
              variant: AppButtonVariant.secondary,
              onPressed: () => _handleResetAll(context, ref),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),

        // List of commands
        Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            children: <Widget>[
              for (int i = 0; i < commands.length; i++) ...<Widget>[
                _ShortcutRow(
                  key: ValueKey<String>('shortcut_row_${commands[i].id.name}'),
                  command: commands[i],
                  bindings: registry.getBindingsFor(commands[i].id),
                  isCustomized: registry.isCustomized(commands[i].id),
                  platform: platform,
                  onChange: () =>
                      _openCaptureDialog(context, ref, commands[i], registry),
                  onReset: () {
                    ref
                        .read(userPreferencesProvider.notifier)
                        .resetSingleShortcut(commands[i].id);
                  },
                ),
                if (i < commands.length - 1)
                  Container(height: 1, color: colors.border),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({
    super.key,
    required this.command,
    required this.bindings,
    required this.isCustomized,
    required this.platform,
    required this.onChange,
    required this.onReset,
  });

  final AppCommand command;
  final List<ShortcutBinding> bindings;
  final bool isCustomized;
  final TargetPlatform platform;
  final VoidCallback onChange;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    final String displayKeys = bindings.isNotEmpty
        ? bindings.map((b) => b.format(platform)).join(' / ')
        : 'None';

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool isNarrow = constraints.maxWidth < 600;

        final Widget labelColumn = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Flexible(
                  child: Text(
                    command.label,
                    style: theme.typography.bodyStrong.copyWith(
                      color: colors.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isCustomized) ...<Widget>[
                  const SizedBox(width: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.accent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                    child: Text(
                      'Custom',
                      style: theme.typography.caption.copyWith(
                        color: colors.accent,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        );

        final Widget keyChip = Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: colors.surfaceSunken,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            border: Border.all(color: colors.borderStrong),
          ),
          child: Text(
            displayKeys,
            style: theme.typography.label.copyWith(
              color: colors.textPrimary,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w600,
            ),
          ),
        );

        final Widget buttons = Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AppButton(
              label: 'Change',
              variant: AppButtonVariant.secondary,
              onPressed: onChange,
            ),
            if (isCustomized) ...<Widget>[
              const SizedBox(width: AppSpacing.xs),
              AppIconButton(
                icon: AppIcons.undo,
                semanticLabel: 'Reset ${command.label} shortcut',
                onPressed: onReset,
              ),
            ],
          ],
        );

        if (isNarrow) {
          return Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                labelColumn,
                const SizedBox(height: AppSpacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[keyChip, buttons],
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: <Widget>[
              Expanded(child: labelColumn),
              const SizedBox(width: AppSpacing.md),
              keyChip,
              const SizedBox(width: AppSpacing.lg),
              buttons,
            ],
          ),
        );
      },
    );
  }
}
