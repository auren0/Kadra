import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kadra_design/kadra_design.dart';

import 'models/user_preferences.dart';
import 'settings_provider.dart';
import 'widgets/appearance_section.dart';
import 'widgets/developer_showcase_section.dart';
import 'widgets/shortcuts_section.dart';
import 'widgets/workspace_section.dart';

/// Navigation tabs in the Settings view.
enum SettingsTab { appearance, workspace, shortcuts, developer }

extension on SettingsTab {
  String get label => switch (this) {
    SettingsTab.appearance => 'Appearance',
    SettingsTab.workspace => 'Workspace',
    SettingsTab.shortcuts => 'Shortcuts',
    SettingsTab.developer => 'Developer Showcase',
  };

  AppIconGlyph get icon => switch (this) {
    SettingsTab.appearance => AppIcons.themeLight,
    SettingsTab.workspace => AppIcons.folder,
    SettingsTab.shortcuts => AppIcons.settings,
    SettingsTab.developer => AppIcons.info,
  };
}

/// Comprehensive user preferences and application settings view for Kadra.
class SettingsView extends ConsumerStatefulWidget {
  const SettingsView({super.key, this.initialTab = SettingsTab.appearance});

  final SettingsTab initialTab;

  @override
  ConsumerState<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<SettingsView> {
  late SettingsTab _selectedTab;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
  }

  void _handleResetAll() {
    showAppDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext dContext) => AppDialog(
        titleText: 'Reset All Settings',
        content: const Text(
          'Are you sure you want to reset all user preferences, appearance, workspace paths, and keyboard shortcuts to factory defaults?',
        ),
        actions: <Widget>[
          AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.secondary,
            onPressed: () => Navigator.of(dContext).pop(),
          ),
          AppButton(
            label: 'Reset Everything',
            variant: AppButtonVariant.primary,
            onPressed: () {
              ref.read(userPreferencesProvider.notifier).resetToDefaults();
              Navigator.of(dContext).pop();
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;
    final AsyncValue<UserPreferences> prefsAsync = ref.watch(
      userPreferencesProvider,
    );

    return Container(
      color: colors.background,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Top Bar
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  'Settings',
                  style: theme.typography.display.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
                AppButton(
                  label: 'Reset All Defaults',
                  variant: AppButtonVariant.secondary,
                  onPressed: _handleResetAll,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Manage visual appearance, workspace storage, and keyboard shortcuts.',
              style: theme.typography.body.copyWith(
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Tab bar pills
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  for (final SettingsTab tab in SettingsTab.values)
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.sm),
                      child: _SettingsTabPill(
                        tab: tab,
                        isSelected: _selectedTab == tab,
                        onTap: () => setState(() => _selectedTab = tab),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),

            // Tab content
            prefsAsync.when(
              loading: () => Container(
                height: 200,
                alignment: Alignment.center,
                child: Text(
                  'Loading settings…',
                  style: theme.typography.body.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
              error: (Object error, _) => Container(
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
                      'Failed to load settings',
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
                      onPressed: () => ref.invalidate(userPreferencesProvider),
                    ),
                  ],
                ),
              ),
              data: (_) => switch (_selectedTab) {
                SettingsTab.appearance => const AppearanceSection(),
                SettingsTab.workspace => const WorkspaceSection(),
                SettingsTab.shortcuts => const ShortcutsSection(),
                SettingsTab.developer => const DeveloperShowcaseSection(),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsTabPill extends StatelessWidget {
  const _SettingsTabPill({
    required this.tab,
    required this.isSelected,
    required this.onTap,
  });

  final SettingsTab tab;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    return AppPressable(
      onPressed: onTap,
      selected: isSelected,
      semanticLabel: 'Tab ${tab.label}',
      builder: (BuildContext context, Set<WidgetState> states) {
        final bool isHovered = states.contains(WidgetState.hovered);

        return Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: isSelected
                ? colors.accent
                : isHovered
                ? colors.surfaceHover
                : colors.surfaceSunken,
            borderRadius: BorderRadius.circular(AppRadii.pill),
            border: Border.all(
              color: isSelected ? colors.accent : colors.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AppIcon(
                tab.icon,
                size: AppIconSize.sm,
                color: isSelected ? colors.textOnAccent : colors.textSecondary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                tab.label,
                style: theme.typography.label.copyWith(
                  color: isSelected
                      ? colors.textOnAccent
                      : colors.textSecondary,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
