import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kadra_design/kadra_design.dart';

import '../models/user_preferences.dart';
import '../settings_provider.dart';

/// Section for configuring visual appearance: theme mode and interaction density.
class AppearanceSection extends ConsumerWidget {
  const AppearanceSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;
    final AsyncValue<UserPreferences> prefsAsync = ref.watch(
      userPreferencesProvider,
    );
    final UserPreferences prefs =
        prefsAsync.value ?? UserPreferences.defaults();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Theme Mode',
          style: theme.typography.title.copyWith(color: colors.textPrimary),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Choose between explicit Light, Dark, or automatically match the operating system.',
          style: theme.typography.body.copyWith(color: colors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.md),

        // Theme Mode Options
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool isNarrow = constraints.maxWidth < 600;
            final List<Widget> options = <Widget>[
              _ThemeOptionCard(
                label: 'System',
                description: 'Follow operating system brightness',
                icon: AppIcons.settings,
                isSelected: prefs.themeMode == AppThemeMode.system,
                onTap: () {
                  ref
                      .read(userPreferencesProvider.notifier)
                      .setThemeMode(AppThemeMode.system);
                },
              ),
              _ThemeOptionCard(
                label: 'Light',
                description: 'Crisp light colors with subtle contrast',
                icon: AppIcons.themeLight,
                isSelected: prefs.themeMode == AppThemeMode.light,
                onTap: () {
                  ref
                      .read(userPreferencesProvider.notifier)
                      .setThemeMode(AppThemeMode.light);
                },
              ),
              _ThemeOptionCard(
                label: 'Dark',
                description: 'Eye-friendly dark palette for editing sessions',
                icon: AppIcons.themeDark,
                isSelected: prefs.themeMode == AppThemeMode.dark,
                onTap: () {
                  ref
                      .read(userPreferencesProvider.notifier)
                      .setThemeMode(AppThemeMode.dark);
                },
              ),
            ];

            if (isNarrow) {
              return Column(
                children: <Widget>[
                  for (final Widget opt in options)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: opt,
                    ),
                ],
              );
            }

            return Row(
              children: <Widget>[
                for (int i = 0; i < options.length; i++) ...<Widget>[
                  Expanded(child: options[i]),
                  if (i < options.length - 1)
                    const SizedBox(width: AppSpacing.md),
                ],
              ],
            );
          },
        ),

        const SizedBox(height: AppSpacing.xxl),

        // UI Density
        Text(
          'Interaction Density',
          style: theme.typography.title.copyWith(color: colors.textPrimary),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Adjust button padding and target sizes for touch screens or high-precision mouse input.',
          style: theme.typography.body.copyWith(color: colors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.md),

        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool isNarrow = constraints.maxWidth < 600;
            final List<Widget> densityOptions = <Widget>[
              _DensityOptionCard(
                label: 'Comfortable (44 px)',
                description: 'Recommended for touchscreens and standard desktop displays. Conforms to Apple HIG and Material touch guidelines.',
                density: AppDensity.comfortable,
                isSelected: prefs.densityMode == AppDensity.comfortable,
                onTap: () {
                  ref
                      .read(userPreferencesProvider.notifier)
                      .setDensityMode(AppDensity.comfortable);
                },
              ),
              _DensityOptionCard(
                label: 'Compact (32 px)',
                description: 'Dense layout with smaller hit targets, optimal for high-resolution displays and desktop mouse/trackpad workflows.',
                density: AppDensity.compact,
                isSelected: prefs.densityMode == AppDensity.compact,
                onTap: () {
                  ref
                      .read(userPreferencesProvider.notifier)
                      .setDensityMode(AppDensity.compact);
                },
              ),
            ];

            if (isNarrow) {
              return Column(
                children: <Widget>[
                  for (final Widget opt in densityOptions)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: opt,
                    ),
                ],
              );
            }

            return Row(
              children: <Widget>[
                for (int i = 0; i < densityOptions.length; i++) ...<Widget>[
                  Expanded(child: densityOptions[i]),
                  if (i < densityOptions.length - 1)
                    const SizedBox(width: AppSpacing.md),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ThemeOptionCard extends StatelessWidget {
  const _ThemeOptionCard({
    required this.label,
    required this.description,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final String description;
  final AppIconGlyph icon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    return AppPressable(
      onPressed: onTap,
      selected: isSelected,
      semanticLabel: 'Theme mode $label',
      builder: (BuildContext context, Set<WidgetState> states) {
        final bool isHovered = states.contains(WidgetState.hovered);
        final bool isFocused = states.contains(WidgetState.focused);

        final Color borderColor = isSelected
            ? colors.accent
            : isFocused
            ? colors.accent
            : isHovered
            ? colors.borderStrong
            : colors.border;

        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: isSelected
                ? colors.accent.withValues(alpha: 0.08)
                : isHovered
                ? colors.surfaceHover
                : colors.surface,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(color: borderColor, width: isSelected ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  AppIcon(
                    icon,
                    size: AppIconSize.md,
                    color: isSelected ? colors.accent : colors.textPrimary,
                  ),
                  if (isSelected)
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: colors.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                label,
                style: theme.typography.heading.copyWith(
                  color: isSelected ? colors.accent : colors.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                description,
                style: theme.typography.caption.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DensityOptionCard extends StatelessWidget {
  const _DensityOptionCard({
    required this.label,
    required this.description,
    required this.density,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final String description;
  final AppDensity density;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    return AppPressable(
      onPressed: onTap,
      selected: isSelected,
      semanticLabel: 'Density $label',
      builder: (BuildContext context, Set<WidgetState> states) {
        final bool isHovered = states.contains(WidgetState.hovered);
        final bool isFocused = states.contains(WidgetState.focused);

        final Color borderColor = isSelected
            ? colors.accent
            : isFocused
            ? colors.accent
            : isHovered
            ? colors.borderStrong
            : colors.border;

        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: isSelected
                ? colors.accent.withValues(alpha: 0.08)
                : isHovered
                ? colors.surfaceHover
                : colors.surface,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(color: borderColor, width: isSelected ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Container(
                    height: density.controlHeight,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceSunken,
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                      border: Border.all(color: colors.border),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'Preview Target',
                      style: theme.typography.label.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                  if (isSelected)
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: colors.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                label,
                style: theme.typography.heading.copyWith(
                  color: isSelected ? colors.accent : colors.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                description,
                style: theme.typography.caption.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
