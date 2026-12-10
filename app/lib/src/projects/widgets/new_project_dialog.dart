import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';

import '../models/canvas_preset.dart';
import '../models/project_summary.dart';

/// Opens the New Project preset dialog.
Future<ProjectSummary?> showNewProjectDialog(
  BuildContext context, {
  required Future<ProjectSummary> Function({
    required String title,
    required int width,
    required int height,
    required String mode,
  })
  onCreate,
}) {
  return showAppDialog<ProjectSummary>(
    context: context,
    builder: (BuildContext dialogContext) {
      return _NewProjectDialogContent(onCreate: onCreate);
    },
  );
}

class _NewProjectDialogContent extends StatefulWidget {
  const _NewProjectDialogContent({required this.onCreate});

  final Future<ProjectSummary> Function({
    required String title,
    required int width,
    required int height,
    required String mode,
  })
  onCreate;

  @override
  State<_NewProjectDialogContent> createState() =>
      _NewProjectDialogContentState();
}

class _NewProjectDialogContentState extends State<_NewProjectDialogContent> {
  final TextEditingController _titleController = TextEditingController(
    text: 'Untitled Project',
  );
  final TextEditingController _widthController = TextEditingController(
    text: '1080',
  );
  final TextEditingController _heightController = TextEditingController(
    text: '1080',
  );

  CanvasPreset _selectedPreset = CanvasPreset.all.first;
  bool _isLoading = false;
  String? _widthError;
  String? _heightError;

  @override
  void initState() {
    super.initState();
    _titleController.addListener(_onTitleChanged);
    _widthController.addListener(_validateInputs);
    _heightController.addListener(_validateInputs);
  }

  void _onTitleChanged() {
    setState(() {});
  }

  @override
  void dispose() {
    _titleController.removeListener(_onTitleChanged);
    _widthController.removeListener(_validateInputs);
    _heightController.removeListener(_validateInputs);
    _titleController.dispose();
    _widthController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  void _selectPreset(CanvasPreset preset) {
    setState(() {
      _selectedPreset = preset;
      if (!preset.isCustom) {
        _widthController.text = preset.width.toString();
        _heightController.text = preset.height.toString();
        _widthError = null;
        _heightError = null;
      }
    });
  }

  void _validateInputs() {
    final int? width = int.tryParse(_widthController.text.trim());
    final int? height = int.tryParse(_heightController.text.trim());

    String? widthErr;
    if (width == null) {
      widthErr = 'Enter a valid number';
    } else if (width <= 0) {
      widthErr = 'Width must be greater than 0';
    } else if (width > 16384) {
      widthErr = 'Maximum width is 16384 px';
    }

    String? heightErr;
    if (height == null) {
      heightErr = 'Enter a valid number';
    } else if (height <= 0) {
      heightErr = 'Height must be greater than 0';
    } else if (height > 16384) {
      heightErr = 'Maximum height is 16384 px';
    }

    if (widthErr != _widthError || heightErr != _heightError) {
      setState(() {
        _widthError = widthErr;
        _heightError = heightErr;
      });
    }
  }

  bool get _isValid {
    final int? width = int.tryParse(_widthController.text.trim());
    final int? height = int.tryParse(_heightController.text.trim());
    return width != null &&
        width > 0 &&
        width <= 16384 &&
        height != null &&
        height > 0 &&
        height <= 16384 &&
        _titleController.text.trim().isNotEmpty &&
        !_isLoading;
  }

  Future<void> _handleCreate() async {
    if (!_isValid) return;

    final int width = int.parse(_widthController.text.trim());
    final int height = int.parse(_heightController.text.trim());
    final String title = _titleController.text.trim();
    final String mode =
        _selectedPreset.id == CanvasPresetId.storyReel ||
            _selectedPreset.id == CanvasPresetId.youtube
        ? 'video'
        : 'design';

    setState(() => _isLoading = true);
    try {
      final ProjectSummary project = await widget.onCreate(
        title: title,
        width: width,
        height: height,
        mode: mode,
      );
      if (mounted) {
        Navigator.of(context).pop(project);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    return AppDialog(
      titleText: 'New Project',
      maxWidth: 580.0,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AppTextField(
            controller: _titleController,
            label: 'Project Title',
            placeholder: 'Untitled Project',
            autofocus: true,
            onSubmitted: (_) => _handleCreate(),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Canvas Preset',
            style: theme.typography.label.copyWith(color: colors.textPrimary),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              for (final CanvasPreset preset in CanvasPreset.all)
                _PresetCard(
                  preset: preset,
                  isSelected: _selectedPreset.id == preset.id,
                  onSelect: () => _selectPreset(preset),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_selectedPreset.isCustom) ...<Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: AppTextField(
                    controller: _widthController,
                    label: 'Width (px)',
                    placeholder: '1200',
                    keyboardType: TextInputType.number,
                    errorText: _widthError,
                    onSubmitted: (_) => _handleCreate(),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: AppTextField(
                    controller: _heightController,
                    label: 'Height (px)',
                    placeholder: '800',
                    keyboardType: TextInputType.number,
                    errorText: _heightError,
                    onSubmitted: (_) => _handleCreate(),
                  ),
                ),
              ],
            ),
          ] else ...<Widget>[
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: colors.surfaceSunken,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                children: <Widget>[
                  AppIcon(
                    _selectedPreset.icon,
                    size: AppIconSize.md,
                    color: colors.accent,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          _selectedPreset.name,
                          style: theme.typography.bodyStrong,
                        ),
                        Text(
                          '${_selectedPreset.dimensionLabel} (${_selectedPreset.aspectRatioLabel}) — ${_selectedPreset.description}',
                          style: theme.typography.caption.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
      actions: <Widget>[
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.secondary,
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          label: _isLoading ? 'Creating…' : 'Create Project',
          variant: AppButtonVariant.primary,
          icon: AppIcons.add,
          onPressed: _isValid ? _handleCreate : null,
        ),
      ],
    );
  }
}

class _PresetCard extends StatelessWidget {
  const _PresetCard({
    required this.preset,
    required this.isSelected,
    required this.onSelect,
  });

  final CanvasPreset preset;
  final bool isSelected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    return AppPressable(
      onPressed: onSelect,
      selected: isSelected,
      semanticLabel: '${preset.name}, ${preset.dimensionLabel}',
      builder: (BuildContext context, Set<WidgetState> states) {
        final bool isHovered = states.contains(WidgetState.hovered);
        final bool isFocused = states.contains(WidgetState.focused);

        final Color borderColor = isSelected
            ? colors.accent
            : isHovered
            ? colors.borderStrong
            : colors.border;

        final Color bg = isSelected
            ? colors.accent.withValues(alpha: 0.12)
            : isHovered
            ? colors.surfaceHover
            : colors.surfaceSunken;

        return AnimatedContainer(
          duration: AppMotion.resolve(context, AppMotion.fast),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(
              color: borderColor,
              width: isSelected ? 1.5 : 1.0,
            ),
            boxShadow: isFocused
                ? <BoxShadow>[
                    BoxShadow(
                      color: colors.focusRing.withValues(alpha: 0.4),
                      spreadRadius: 2.0,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AppIcon(
                preset.icon,
                size: AppIconSize.sm,
                color: isSelected ? colors.accent : colors.textSecondary,
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                preset.name,
                style: theme.typography.label.copyWith(
                  color: isSelected ? colors.accent : colors.textPrimary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
