import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';

/// Developer showcase of design system primitives from P3-01 preserved separately.
class DeveloperShowcaseSection extends StatefulWidget {
  const DeveloperShowcaseSection({super.key});

  @override
  State<DeveloperShowcaseSection> createState() =>
      _DeveloperShowcaseSectionState();
}

class _DeveloperShowcaseSectionState extends State<DeveloperShowcaseSection> {
  final TextEditingController _textController = TextEditingController();
  final AppPopoverController _popoverController = AppPopoverController();
  double _sliderValue = 0.65;
  bool _toggleValue = true;
  double _splitFraction = 0.4;

  @override
  void dispose() {
    _textController.dispose();
    _popoverController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Design Primitives Showcase (ROADMAP P3-01)',
          style: theme.typography.title.copyWith(color: colors.textPrimary),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Internal component verification showcase for Kadra custom UI controls.',
          style: theme.typography.body.copyWith(color: colors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.xl),

        // Text Field & Tooltip
        Text('AppTextField & AppTooltip', style: theme.typography.heading),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: <Widget>[
            Expanded(
              child: AppTextField(
                controller: _textController,
                placeholder: 'Type something to test IME input...',
                prefix: AppIcon(
                  AppIcons.search,
                  size: AppIconSize.sm,
                  color: colors.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            AppTooltip(
              message: 'This is an accessible tooltip primitive.',
              child: AppButton(
                label: 'Hover me',
                variant: AppButtonVariant.secondary,
                onPressed: () {},
              ),
            ),
          ],
        ),

        const SizedBox(height: AppSpacing.xl),

        // Slider & Toggle
        Text('AppSlider & AppToggle', style: theme.typography.heading),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: <Widget>[
            Expanded(
              child: AppSlider(
                value: _sliderValue,
                onChanged: (double v) => setState(() => _sliderValue = v),
              ),
            ),
            const SizedBox(width: AppSpacing.lg),
            Text(
              '${(_sliderValue * 100).toInt()}%',
              style: theme.typography.bodyStrong,
            ),
            const SizedBox(width: AppSpacing.xl),
            AppToggle(
              value: _toggleValue,
              onChanged: (bool v) => setState(() => _toggleValue = v),
              semanticLabel: 'Demo toggle',
            ),
          ],
        ),

        const SizedBox(height: AppSpacing.xl),

        // Modal Dialog & Popover
        Text('AppDialog & AppPopover', style: theme.typography.heading),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: <Widget>[
            AppButton(
              label: 'Open Dialog',
              icon: AppIcons.info,
              variant: AppButtonVariant.secondary,
              onPressed: () {
                showAppDialog<void>(
                  context: context,
                  barrierDismissible: true,
                  builder: (BuildContext dContext) => AppDialog(
                    titleText: 'Sample Primitive Dialog',
                    content: const Text(
                      'Material-free modal dialog constructed with AppDialog.',
                    ),
                    actions: <Widget>[
                      AppButton(
                        label: 'Close',
                        variant: AppButtonVariant.primary,
                        onPressed: () => Navigator.of(dContext).pop(),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(width: AppSpacing.md),
            AppPopover(
              controller: _popoverController,
              contentBuilder: (BuildContext pContext) => Container(
                width: 200,
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Text(
                  'Popover overlay content placed relative to trigger.',
                  style: theme.typography.body,
                ),
              ),
              child: AppButton(
                label: 'Open Popover',
                variant: AppButtonVariant.secondary,
                onPressed: _popoverController.toggle,
              ),
            ),
          ],
        ),

        const SizedBox(height: AppSpacing.xl),

        // AppSplitView
        Text('AppSplitView Resizable Panels', style: theme.typography.heading),
        const SizedBox(height: AppSpacing.sm),
        Container(
          height: 140,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(color: colors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: AppSplitView(
            fraction: _splitFraction,
            onFractionChanged: (double f) => setState(() => _splitFraction = f),
            leading: Container(
              color: colors.surfaceSunken,
              alignment: Alignment.center,
              child: Text('Panel A', style: theme.typography.label),
            ),
            trailing: Container(
              color: colors.surface,
              alignment: Alignment.center,
              child: Text('Panel B', style: theme.typography.label),
            ),
          ),
        ),
      ],
    );
  }
}
