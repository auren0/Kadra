import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

import '../controller/canvas_editor_controller.dart';
import '../models/canvas_document_models.dart';
import 'color_swatch_palette.dart';

/// Context inspector section for editing text typography, font family,
/// font size, weight, alignment, line height, letter spacing, and color.
class TypographyInspectorSection extends StatefulWidget {
  const TypographyInspectorSection({
    super.key,
    required this.controller,
    required this.node,
    required this.textStyle,
  });

  final CanvasEditorController controller;
  final NodeSnapshot node;
  final TextNodeSnapshot textStyle;

  @override
  State<TypographyInspectorSection> createState() =>
      _TypographyInspectorSectionState();
}

class _TypographyInspectorSectionState
    extends State<TypographyInspectorSection> {
  final AppPopoverController _fontFamilyPopoverController =
      AppPopoverController();
  final AppPopoverController _fontWeightPopoverController =
      AppPopoverController();
  final AppPopoverController _colorPopoverController = AppPopoverController();

  CanvasEditorController get _controller => widget.controller;

  static const List<int> _fontWeights = <int>[400, 500, 600, 700];

  String _getWeightLabel(int weight) {
    switch (weight) {
      case 400:
        return 'Regular (400)';
      case 500:
        return 'Medium (500)';
      case 600:
        return 'SemiBold (600)';
      case 700:
        return 'Bold (700)';
      default:
        return '$weight';
    }
  }

  void _updateStyle(TextNodeSnapshot updated) {
    _controller.updateTextStyle(widget.node.id, updated);
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;
    final TextNodeSnapshot style = widget.textStyle;

    final List<String> fontNames = <String>{
      'Noto Sans',
      'Inter',
      'Roboto',
      ..._controller.availableFonts.map((EngineLoadedFont f) => f.family),
    }.toList();

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Section Header
          Text(
            'Typography',
            style: theme.typography.bodyStrong.copyWith(fontSize: 13),
          ),
          const SizedBox(height: AppSpacing.md),

          // Font Family
          Row(
            children: <Widget>[
              Text(
                'Font Family',
                style: theme.typography.body.copyWith(fontSize: 12),
              ),
              const Spacer(),
              AppPopover(
                controller: _fontFamilyPopoverController,
                child: AppPressable(
                  onPressed: _fontFamilyPopoverController.toggle,
                  builder: (BuildContext context, Set<WidgetState> states) {
                    return Container(
                      constraints: const BoxConstraints(maxWidth: 150),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xxs,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceHover,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(color: colors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              style.fontFamily,
                              style: theme.typography.caption.copyWith(
                                color: colors.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xxs),
                          AppIcon(
                            AppIcons.chevronDown,
                            size: AppIconSize.sm,
                            color: colors.textSecondary,
                          ),
                        ],
                      ),
                    );
                  },
                ),
                contentBuilder: (BuildContext context) => Container(
                  width: 170,
                  constraints: const BoxConstraints(maxHeight: 220),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    border: Border.all(color: colors.border),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: colors.scrim.withValues(alpha: 0.25),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(AppSpacing.xxs),
                    children: fontNames.map((String family) {
                      final bool isSelected = family == style.fontFamily;
                      return AppPressable(
                        onPressed: () {
                          _fontFamilyPopoverController.close();
                          _updateStyle(style.copyWith(fontFamily: family));
                        },
                        builder:
                            (BuildContext context, Set<WidgetState> states) {
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.sm,
                                  vertical: AppSpacing.xs,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? colors.surfaceHover
                                      : colors.surface,
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.sm,
                                  ),
                                ),
                                child: Text(
                                  family,
                                  style: theme.typography.body.copyWith(
                                    fontSize: 12,
                                    color: isSelected
                                        ? colors.accent
                                        : colors.textPrimary,
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                  ),
                                ),
                              );
                            },
                      );
                    }).toList(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),

          // Font Weight
          Row(
            children: <Widget>[
              Text(
                'Weight',
                style: theme.typography.body.copyWith(fontSize: 12),
              ),
              const Spacer(),
              AppPopover(
                controller: _fontWeightPopoverController,
                child: AppPressable(
                  onPressed: _fontWeightPopoverController.toggle,
                  builder: (BuildContext context, Set<WidgetState> states) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xxs,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceHover,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(color: colors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            _getWeightLabel(style.fontWeight),
                            style: theme.typography.caption.copyWith(
                              color: colors.textPrimary,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xxs),
                          AppIcon(
                            AppIcons.chevronDown,
                            size: AppIconSize.sm,
                            color: colors.textSecondary,
                          ),
                        ],
                      ),
                    );
                  },
                ),
                contentBuilder: (BuildContext context) => Container(
                  width: 150,
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    border: Border.all(color: colors.border),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: colors.scrim.withValues(alpha: 0.25),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(AppSpacing.xxs),
                    children: _fontWeights.map((int w) {
                      final bool isSelected = w == style.fontWeight;
                      return AppPressable(
                        onPressed: () {
                          _fontWeightPopoverController.close();
                          _updateStyle(style.copyWith(fontWeight: w));
                        },
                        builder:
                            (BuildContext context, Set<WidgetState> states) {
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.sm,
                                  vertical: AppSpacing.xs,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? colors.surfaceHover
                                      : colors.surface,
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.sm,
                                  ),
                                ),
                                child: Text(
                                  _getWeightLabel(w),
                                  style: theme.typography.body.copyWith(
                                    fontSize: 12,
                                    color: isSelected
                                        ? colors.accent
                                        : colors.textPrimary,
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                  ),
                                ),
                              );
                            },
                      );
                    }).toList(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),

          // Font Size Slider
          Row(
            children: <Widget>[
              Text('Size', style: theme.typography.body.copyWith(fontSize: 12)),
              const Spacer(),
              Text(
                '${style.fontSize.toStringAsFixed(0)} px',
                style: theme.typography.mono.copyWith(
                  fontSize: 12,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          AppSlider(
            value: style.fontSize.clamp(8.0, 144.0),
            min: 8.0,
            max: 144.0,
            divisions: 136,
            onChanged: (double val) {
              _updateStyle(style.copyWith(fontSize: val));
            },
          ),
          const SizedBox(height: AppSpacing.sm),

          // Alignment Row
          Row(
            children: <Widget>[
              Text(
                'Alignment',
                style: theme.typography.body.copyWith(fontSize: 12),
              ),
              const Spacer(),
              Container(
                decoration: BoxDecoration(
                  color: colors.surfaceHover,
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  border: Border.all(color: colors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _buildAlignButton(
                      glyph: AppIcons.textAlignLeft,
                      alignment: TextAlignmentEnum.left,
                      current: style.alignment,
                      colors: colors,
                    ),
                    _buildAlignButton(
                      glyph: AppIcons.textAlignCenter,
                      alignment: TextAlignmentEnum.center,
                      current: style.alignment,
                      colors: colors,
                    ),
                    _buildAlignButton(
                      glyph: AppIcons.textAlignRight,
                      alignment: TextAlignmentEnum.right,
                      current: style.alignment,
                      colors: colors,
                    ),
                    _buildAlignButton(
                      glyph: AppIcons.textAlignJustify,
                      alignment: TextAlignmentEnum.justify,
                      current: style.alignment,
                      colors: colors,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),

          // Line Height
          Row(
            children: <Widget>[
              Text(
                'Line Height',
                style: theme.typography.body.copyWith(fontSize: 12),
              ),
              const Spacer(),
              Text(
                style.lineHeight.toStringAsFixed(2),
                style: theme.typography.mono.copyWith(
                  fontSize: 12,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          AppSlider(
            value: style.lineHeight.clamp(0.8, 3.0),
            min: 0.8,
            max: 3.0,
            divisions: 22,
            onChanged: (double val) {
              _updateStyle(style.copyWith(lineHeight: val));
            },
          ),
          const SizedBox(height: AppSpacing.sm),

          // Letter Spacing
          Row(
            children: <Widget>[
              Text(
                'Letter Spacing',
                style: theme.typography.body.copyWith(fontSize: 12),
              ),
              const Spacer(),
              Text(
                '${style.letterSpacing.toStringAsFixed(1)} px',
                style: theme.typography.mono.copyWith(
                  fontSize: 12,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          AppSlider(
            value: style.letterSpacing.clamp(-2.0, 10.0),
            min: -2.0,
            max: 10.0,
            divisions: 24,
            onChanged: (double val) {
              _updateStyle(style.copyWith(letterSpacing: val));
            },
          ),
          const SizedBox(height: AppSpacing.sm),

          // Color Swatch
          Row(
            children: <Widget>[
              Text(
                'Color',
                style: theme.typography.body.copyWith(fontSize: 12),
              ),
              const Spacer(),
              AppPopover(
                controller: _colorPopoverController,
                child: AppPressable(
                  onPressed: _colorPopoverController.toggle,
                  builder: (BuildContext context, Set<WidgetState> states) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xxs,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceHover,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(color: colors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: style.color.toColor(),
                              borderRadius: BorderRadius.circular(2),
                              border: Border.all(color: colors.border),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            style.color.toHexString(),
                            style: theme.typography.mono.copyWith(fontSize: 11),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                contentBuilder: (BuildContext context) => ColorSwatchPalette(
                  currentColor: style.color,
                  onColorSelected: (ColorRgbaSnapshot c) {
                    _colorPopoverController.close();
                    _updateStyle(style.copyWith(color: c));
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAlignButton({
    required AppIconGlyph glyph,
    required TextAlignmentEnum alignment,
    required TextAlignmentEnum current,
    required AppColors colors,
  }) {
    final bool isSelected = alignment == current;

    return AppPressable(
      onPressed: () {
        _updateStyle(widget.textStyle.copyWith(alignment: alignment));
      },
      builder: (BuildContext context, Set<WidgetState> states) {
        return Container(
          padding: const EdgeInsets.all(AppSpacing.xs),
          decoration: BoxDecoration(
            color: isSelected ? colors.surfacePressed : const Color(0x00000000),
            borderRadius: BorderRadius.circular(AppRadii.sm),
          ),
          child: AppIcon(
            glyph,
            size: AppIconSize.sm,
            color: isSelected ? colors.accent : colors.textSecondary,
          ),
        );
      },
    );
  }
}
