import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

import '../controller/canvas_editor_controller.dart';
import '../models/canvas_document_models.dart';
import 'color_swatch_palette.dart';

/// Represents a selectable font entry backed by one or more real loaded
/// [EngineLoadedFont] faces from `FontManager`.
class _FontChoice {
  const _FontChoice({
    required this.key,
    required this.label,
    required this.family,
    required this.isBuiltin,
    required this.faces,
  });

  final String key;
  final String label;
  final String family;
  final bool isBuiltin;
  final List<EngineLoadedFont> faces;

  /// Picks the loaded face whose weight is closest to [desiredWeight].
  EngineLoadedFont resolveFaceForWeight(int desiredWeight) {
    EngineLoadedFont best = faces.first;
    int bestDiff = (best.weight - desiredWeight).abs();
    for (int i = 1; i < faces.length; i++) {
      final EngineLoadedFont candidate = faces[i];
      final int diff = (candidate.weight - desiredWeight).abs();
      if (diff < bestDiff ||
          (diff == bestDiff && candidate.weight < best.weight)) {
        best = candidate;
        bestDiff = diff;
      }
    }
    return best;
  }

  bool matchesStyle(TextNodeSnapshot style) {
    if (!isBuiltin) {
      if (style.fontAssetId != null) {
        return faces.any((EngineLoadedFont f) => f.id == style.fontAssetId);
      }
      return false;
    }
    return style.fontAssetId == null &&
        style.fontFamily.toLowerCase() == family.toLowerCase();
  }
}

/// Context inspector section for editing text typography, font identity
/// (`fontFamily`, `fontWeight`, `fontAssetId`), font size, alignment,
/// line height, letter spacing, and color.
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

  String _getWeightLabel(int weight) {
    switch (weight) {
      case 100:
        return 'Thin (100)';
      case 200:
        return 'ExtraLight (200)';
      case 300:
        return 'Light (300)';
      case 400:
        return 'Regular (400)';
      case 500:
        return 'Medium (500)';
      case 600:
        return 'SemiBold (600)';
      case 700:
        return 'Bold (700)';
      case 800:
        return 'ExtraBold (800)';
      case 900:
        return 'Black (900)';
      default:
        return '$weight';
    }
  }

  /// Groups loaded fonts from `FontManager` into deterministic selectable choices
  /// preserving stable identity (`fontAssetId` for project fonts vs `null` for builtin fonts).
  List<_FontChoice> _buildFontChoices() {
    final List<EngineLoadedFont> loaded = _controller.availableFonts;
    if (loaded.isEmpty) {
      return const <_FontChoice>[];
    }

    final Map<String, List<EngineLoadedFont>> builtinGroups =
        <String, List<EngineLoadedFont>>{};
    final Map<String, List<EngineLoadedFont>> projectGroups =
        <String, List<EngineLoadedFont>>{};

    for (final EngineLoadedFont font in loaded) {
      if (font.isFallback) {
        builtinGroups
            .putIfAbsent(font.family.toLowerCase(), () => <EngineLoadedFont>[])
            .add(font);
      } else {
        // Group project fonts by family unless two distinct asset IDs share the same weight
        final String groupKey = font.family.toLowerCase();
        final List<EngineLoadedFont> existing = projectGroups.putIfAbsent(
          groupKey,
          () => <EngineLoadedFont>[],
        );
        final bool sameWeightConflict = existing.any(
          (EngineLoadedFont e) => e.weight == font.weight && e.id != font.id,
        );
        if (sameWeightConflict) {
          projectGroups
              .putIfAbsent('$groupKey::${font.id}', () => <EngineLoadedFont>[])
              .add(font);
        } else {
          existing.add(font);
        }
      }
    }

    final List<_FontChoice> choices = <_FontChoice>[];

    // Project fonts first (distinct asset identity)
    final List<String> projectKeys = projectGroups.keys.toList()..sort();
    for (final String key in projectKeys) {
      final List<EngineLoadedFont> faces =
          List<EngineLoadedFont>.from(projectGroups[key]!)..sort(
            (EngineLoadedFont a, EngineLoadedFont b) =>
                a.weight.compareTo(b.weight),
          );
      final String family = faces.first.family;
      final bool needsDisambiguation = key.contains('::');
      choices.add(
        _FontChoice(
          key: 'project:${faces.first.id}',
          label: needsDisambiguation ? '$family (${faces.first.id})' : family,
          family: family,
          isBuiltin: false,
          faces: faces,
        ),
      );
    }

    // Builtin fallback fonts
    final List<String> builtinKeys = builtinGroups.keys.toList()..sort();
    for (final String key in builtinKeys) {
      final List<EngineLoadedFont> faces =
          List<EngineLoadedFont>.from(builtinGroups[key]!)..sort(
            (EngineLoadedFont a, EngineLoadedFont b) =>
                a.weight.compareTo(b.weight),
          );
      final String family = faces.first.family;
      choices.add(
        _FontChoice(
          key: 'builtin:${faces.first.id}',
          label: family,
          family: family,
          isBuiltin: true,
          faces: faces,
        ),
      );
    }

    return choices;
  }

  _FontChoice? _findActiveChoice(
    List<_FontChoice> choices,
    TextNodeSnapshot style,
  ) {
    for (final _FontChoice c in choices) {
      if (c.matchesStyle(style)) return c;
    }
    return null;
  }

  void _selectFontChoice(_FontChoice choice, TextNodeSnapshot currentStyle) {
    final EngineLoadedFont resolvedFace = choice.resolveFaceForWeight(
      currentStyle.fontWeight,
    );
    final String? nextAssetId = choice.isBuiltin ? null : resolvedFace.id;

    // Atomically update family, weight, and fontAssetId in a single DocumentOp
    final TextNodeSnapshot updated = currentStyle.copyWith(
      fontFamily: resolvedFace.family,
      fontWeight: resolvedFace.weight,
      fontAssetId: nextAssetId,
    );
    _updateStyle(updated);
  }

  void _selectFontFace(
    _FontChoice activeChoice,
    EngineLoadedFont face,
    TextNodeSnapshot currentStyle,
  ) {
    final String? nextAssetId = activeChoice.isBuiltin ? null : face.id;
    final TextNodeSnapshot updated = currentStyle.copyWith(
      fontFamily: face.family,
      fontWeight: face.weight,
      fontAssetId: nextAssetId,
    );
    _updateStyle(updated);
  }

  TextNodeSnapshot _currentTextSnapshot() {
    final NodeSnapshot? latest = _controller.document?.findNode(widget.node.id);
    if (latest != null && latest.kind is TextNodeSnapshot) {
      return latest.kind as TextNodeSnapshot;
    }
    return widget.textStyle;
  }

  void _updateStyle(TextNodeSnapshot updated) {
    _controller.updateTextStyle(widget.node.id, updated);
  }

  @override
  void dispose() {
    _fontFamilyPopoverController.dispose();
    _fontWeightPopoverController.dispose();
    _colorPopoverController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;
    final TextNodeSnapshot style = widget.textStyle;

    final List<_FontChoice> choices = _buildFontChoices();
    final _FontChoice? activeChoice = _findActiveChoice(choices, style);
    final List<EngineLoadedFont> availableFacesForWeight =
        activeChoice?.faces ?? const <EngineLoadedFont>[];
    final bool isMissingAsset =
        style.fontAssetId != null && activeChoice == null;

    final String activeFontLabel = activeChoice != null
        ? activeChoice.label
        : (isMissingAsset ? '${style.fontFamily} (Missing)' : style.fontFamily);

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

          // Font Family (identity-aware: project font asset vs builtin font)
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Font Family',
                  style: theme.typography.body.copyWith(fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              AppPopover(
                controller: _fontFamilyPopoverController,
                child: AppPressable(
                  key: const ValueKey<String>('typography-font-selector'),
                  onPressed: choices.isEmpty
                      ? null
                      : _fontFamilyPopoverController.toggle,
                  builder: (BuildContext context, Set<WidgetState> states) {
                    return Container(
                      constraints: const BoxConstraints(maxWidth: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xxs,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceHover,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(
                          color: isMissingAsset
                              ? colors.warning
                              : colors.border,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              activeFontLabel,
                              style: theme.typography.caption.copyWith(
                                color: isMissingAsset
                                    ? colors.warning
                                    : colors.textPrimary,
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
                  width: 210,
                  constraints: const BoxConstraints(maxHeight: 240),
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
                    children: choices.map((_FontChoice choice) {
                      final bool isSelected = activeChoice?.key == choice.key;
                      return AppPressable(
                        key: ValueKey<String>(
                          'font-option-${choice.faces.first.id}',
                        ),
                        onPressed: () {
                          _fontFamilyPopoverController.close();
                          _selectFontChoice(choice, style);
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
                                child: Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Text(
                                        choice.label,
                                        style: theme.typography.body.copyWith(
                                          fontSize: 12,
                                          color: isSelected
                                              ? colors.accent
                                              : colors.textPrimary,
                                          fontWeight: isSelected
                                              ? FontWeight.w600
                                              : FontWeight.normal,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                    Text(
                                      choice.isBuiltin ? 'Built-in' : 'Asset',
                                      style: theme.typography.caption.copyWith(
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ],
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

          // Font Weight (ONLY shows real loaded weights available for the active font)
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
                  key: const ValueKey<String>('typography-weight-selector'),
                  onPressed: availableFacesForWeight.isEmpty
                      ? null
                      : _fontWeightPopoverController.toggle,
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
                              color: availableFacesForWeight.isEmpty
                                  ? colors.textDisabled
                                  : colors.textPrimary,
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
                  width: 160,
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
                    children: availableFacesForWeight.map((
                      EngineLoadedFont face,
                    ) {
                      final bool isSelected = face.weight == style.fontWeight;
                      return AppPressable(
                        key: ValueKey<String>('font-weight-${face.weight}'),
                        onPressed: () {
                          _fontWeightPopoverController.close();
                          if (activeChoice != null) {
                            _selectFontFace(activeChoice, face, style);
                          }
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
                                  _getWeightLabel(face.weight),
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
            key: const ValueKey<String>('typography-font-size-slider'),
            value: style.fontSize.clamp(8.0, 144.0),
            min: 8.0,
            max: 144.0,
            divisions: 136,
            semanticLabel: 'Font size',
            onChangeStart: (_) {
              _controller.beginPropertyGesture(
                'Adjust Font Size',
                owner: 'inspector:typography:font_size',
              );
            },
            onChanged: (double val) {
              final TextNodeSnapshot current = _currentTextSnapshot();
              _controller.updateTextStyleGesture(
                widget.node.id,
                current.copyWith(fontSize: val),
                owner: 'inspector:typography:font_size',
              );
            },
            onChangeEnd: (_) {
              _controller.commitGesture(
                owner: 'inspector:typography:font_size',
              );
            },
            onChangeCancel: () {
              _controller.cancelGesture(
                owner: 'inspector:typography:font_size',
              );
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
            key: const ValueKey<String>('typography-line-height-slider'),
            value: style.lineHeight.clamp(0.8, 3.0),
            min: 0.8,
            max: 3.0,
            divisions: 22,
            semanticLabel: 'Line height',
            onChangeStart: (_) {
              _controller.beginPropertyGesture(
                'Adjust Line Height',
                owner: 'inspector:typography:line_height',
              );
            },
            onChanged: (double val) {
              final TextNodeSnapshot current = _currentTextSnapshot();
              _controller.updateTextStyleGesture(
                widget.node.id,
                current.copyWith(lineHeight: val),
                owner: 'inspector:typography:line_height',
              );
            },
            onChangeEnd: (_) {
              _controller.commitGesture(
                owner: 'inspector:typography:line_height',
              );
            },
            onChangeCancel: () {
              _controller.cancelGesture(
                owner: 'inspector:typography:line_height',
              );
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
            key: const ValueKey<String>('typography-letter-spacing-slider'),
            value: style.letterSpacing.clamp(-2.0, 10.0),
            min: -2.0,
            max: 10.0,
            divisions: 24,
            semanticLabel: 'Letter spacing',
            onChangeStart: (_) {
              _controller.beginPropertyGesture(
                'Adjust Letter Spacing',
                owner: 'inspector:typography:letter_spacing',
              );
            },
            onChanged: (double val) {
              final TextNodeSnapshot current = _currentTextSnapshot();
              _controller.updateTextStyleGesture(
                widget.node.id,
                current.copyWith(letterSpacing: val),
                owner: 'inspector:typography:letter_spacing',
              );
            },
            onChangeEnd: (_) {
              _controller.commitGesture(
                owner: 'inspector:typography:letter_spacing',
              );
            },
            onChangeCancel: () {
              _controller.cancelGesture(
                owner: 'inspector:typography:letter_spacing',
              );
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
