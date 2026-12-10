import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';

import '../controller/canvas_editor_controller.dart';
import '../models/canvas_document_models.dart';
import 'color_swatch_palette.dart';

/// Context inspector section for editing shape geometry, fill, and stroke.
class ShapeInspectorSection extends StatefulWidget {
  const ShapeInspectorSection({
    super.key,
    required this.controller,
    required this.node,
    required this.shape,
  });

  final CanvasEditorController controller;
  final NodeSnapshot node;
  final ShapeNodeSnapshot shape;

  @override
  State<ShapeInspectorSection> createState() => _ShapeInspectorSectionState();
}

class _ShapeInspectorSectionState extends State<ShapeInspectorSection> {
  final AppPopoverController _shapeTypePopoverController =
      AppPopoverController();
  final AppPopoverController _fillColorPopoverController =
      AppPopoverController();
  final AppPopoverController _strokeColorPopoverController =
      AppPopoverController();

  CanvasEditorController get _controller => widget.controller;

  static const List<Map<String, String>> _shapeTypes = <Map<String, String>>[
    <String, String>{'id': 'rectangle', 'label': 'Rectangle'},
    <String, String>{'id': 'rounded_rectangle', 'label': 'Rounded Rect'},
    <String, String>{'id': 'ellipse', 'label': 'Ellipse'},
    <String, String>{'id': 'polygon', 'label': 'Polygon'},
    <String, String>{'id': 'star', 'label': 'Star'},
  ];

  String _getShapeTypeLabel(String shapeType) {
    for (final Map<String, String> item in _shapeTypes) {
      if (item['id'] == shapeType) return item['label']!;
    }
    return 'Shape';
  }

  void _updateShape(ShapeNodeSnapshot updated) {
    _controller.updateShapeStyle(widget.node.id, updated);
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;
    final ShapeNodeSnapshot shape = widget.shape;

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Section Header with Shape Type Popover
          Row(
            children: <Widget>[
              Text(
                'Shape Appearance',
                style: theme.typography.bodyStrong.copyWith(fontSize: 13),
              ),
              const Spacer(),
              AppPopover(
                controller: _shapeTypePopoverController,
                child: AppPressable(
                  onPressed: _shapeTypePopoverController.toggle,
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
                            _getShapeTypeLabel(shape.shapeType),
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
                  width: 140,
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
                    children: _shapeTypes.map((Map<String, String> item) {
                      final bool isSelected = item['id'] == shape.shapeType;
                      return AppPressable(
                        onPressed: () {
                          _shapeTypePopoverController.close();
                          _updateShape(shape.copyWith(shapeType: item['id']));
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
                                  item['label']!,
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
          const SizedBox(height: AppSpacing.md),

          // Corner Radius (if rounded rectangle or rectangle)
          if (shape.shapeType == 'rounded_rectangle' ||
              shape.shapeType == 'rectangle') ...<Widget>[
            Row(
              children: <Widget>[
                Text(
                  'Corner Radius',
                  style: theme.typography.body.copyWith(fontSize: 12),
                ),
                const Spacer(),
                Text(
                  '${shape.cornerRadius.toStringAsFixed(0)} px',
                  style: theme.typography.mono.copyWith(
                    fontSize: 12,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xxs),
            AppSlider(
              value: shape.cornerRadius.clamp(0.0, 100.0),
              min: 0.0,
              max: 100.0,
              divisions: 100,
              onChanged: (double val) {
                _updateShape(
                  shape.copyWith(
                    shapeType: val > 0 ? 'rounded_rectangle' : shape.shapeType,
                    cornerRadius: val,
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpacing.sm),
          ],

          // Polygon sides / Star points
          if (shape.shapeType == 'polygon') ...<Widget>[
            Row(
              children: <Widget>[
                Text(
                  'Polygon Sides',
                  style: theme.typography.body.copyWith(fontSize: 12),
                ),
                const Spacer(),
                Text(
                  '${shape.polygonSides}',
                  style: theme.typography.mono.copyWith(
                    fontSize: 12,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xxs),
            AppSlider(
              value: shape.polygonSides.toDouble().clamp(3.0, 12.0),
              min: 3.0,
              max: 12.0,
              divisions: 9,
              onChanged: (double val) {
                _updateShape(shape.copyWith(polygonSides: val.toInt()));
              },
            ),
            const SizedBox(height: AppSpacing.sm),
          ],

          if (shape.shapeType == 'star') ...<Widget>[
            Row(
              children: <Widget>[
                Text(
                  'Star Points',
                  style: theme.typography.body.copyWith(fontSize: 12),
                ),
                const Spacer(),
                Text(
                  '${shape.starPoints}',
                  style: theme.typography.mono.copyWith(
                    fontSize: 12,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xxs),
            AppSlider(
              value: shape.starPoints.toDouble().clamp(3.0, 16.0),
              min: 3.0,
              max: 16.0,
              divisions: 13,
              onChanged: (double val) {
                _updateShape(shape.copyWith(starPoints: val.toInt()));
              },
            ),
            const SizedBox(height: AppSpacing.sm),
          ],

          // Fill Section
          Row(
            children: <Widget>[
              Text('Fill', style: theme.typography.body.copyWith(fontSize: 12)),
              const Spacer(),
              // Fill Type Toggle / Swatch
              AppPopover(
                controller: _fillColorPopoverController,
                child: AppPressable(
                  onPressed: _fillColorPopoverController.toggle,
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
                              color: shape.fillType == 'none'
                                  ? const Color(0x00000000)
                                  : shape.fillColor.toColor(),
                              borderRadius: BorderRadius.circular(2),
                              border: Border.all(color: colors.border),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            shape.fillType == 'none'
                                ? 'None'
                                : shape.fillColor.toHexString(),
                            style: theme.typography.mono.copyWith(fontSize: 11),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                contentBuilder: (BuildContext context) => ColorSwatchPalette(
                  currentColor: shape.fillColor,
                  allowTransparent: true,
                  onTransparentSelected: () {
                    _fillColorPopoverController.close();
                    _updateShape(shape.copyWith(fillType: 'none'));
                  },
                  onColorSelected: (ColorRgbaSnapshot c) {
                    _fillColorPopoverController.close();
                    _updateShape(
                      shape.copyWith(fillType: 'solid', fillColor: c),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Stroke Section
          Row(
            children: <Widget>[
              Text(
                'Stroke',
                style: theme.typography.body.copyWith(fontSize: 12),
              ),
              const Spacer(),
              AppToggle(
                value: shape.hasStroke,
                onChanged: (bool val) {
                  _updateShape(shape.copyWith(hasStroke: val));
                },
              ),
            ],
          ),

          if (shape.hasStroke) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: <Widget>[
                Text(
                  'Color',
                  style: theme.typography.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                const Spacer(),
                AppPopover(
                  controller: _strokeColorPopoverController,
                  child: AppPressable(
                    onPressed: _strokeColorPopoverController.toggle,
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
                                color: shape.strokeColor.toColor(),
                                borderRadius: BorderRadius.circular(2),
                                border: Border.all(color: colors.border),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Text(
                              shape.strokeColor.toHexString(),
                              style: theme.typography.mono.copyWith(
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  contentBuilder: (BuildContext context) => ColorSwatchPalette(
                    currentColor: shape.strokeColor,
                    onColorSelected: (ColorRgbaSnapshot c) {
                      _strokeColorPopoverController.close();
                      _updateShape(shape.copyWith(strokeColor: c));
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: <Widget>[
                Text(
                  'Width',
                  style: theme.typography.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                const Spacer(),
                Text(
                  '${shape.strokeWidth.toStringAsFixed(1)} px',
                  style: theme.typography.mono.copyWith(
                    fontSize: 12,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xxs),
            AppSlider(
              value: shape.strokeWidth.clamp(0.5, 32.0),
              min: 0.5,
              max: 32.0,
              divisions: 63,
              onChanged: (double val) {
                _updateShape(shape.copyWith(strokeWidth: val));
              },
            ),
          ],
        ],
      ),
    );
  }
}
