import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';

import '../models/canvas_document_models.dart';

/// Predefined curated color palette for shape fills, strokes, and typography.
final List<ColorRgbaSnapshot> kCuratedColorPalette = <ColorRgbaSnapshot>[
  const ColorRgbaSnapshot(r: 255, g: 255, b: 255), // White
  const ColorRgbaSnapshot(r: 243, g: 244, b: 246), // Gray 100
  const ColorRgbaSnapshot(r: 156, g: 163, b: 175), // Gray 400
  const ColorRgbaSnapshot(r: 75, g: 85, b: 99), // Gray 600
  const ColorRgbaSnapshot(r: 17, g: 24, b: 39), // Gray 900
  const ColorRgbaSnapshot(r: 0, g: 0, b: 0), // Black
  const ColorRgbaSnapshot(r: 239, g: 68, b: 68), // Red 500
  const ColorRgbaSnapshot(r: 249, g: 115, b: 22), // Orange 500
  const ColorRgbaSnapshot(r: 245, g: 158, b: 11), // Amber 500
  const ColorRgbaSnapshot(r: 16, g: 185, b: 129), // Emerald 500
  const ColorRgbaSnapshot(r: 6, g: 182, b: 212), // Cyan 500
  const ColorRgbaSnapshot(r: 59, g: 130, b: 246), // Blue 500
  const ColorRgbaSnapshot(r: 79, g: 70, b: 229), // Indigo 600
  const ColorRgbaSnapshot(r: 168, g: 85, b: 247), // Purple 500
  const ColorRgbaSnapshot(r: 236, g: 72, b: 153), // Pink 500
];

/// Compact color swatch picker with Hex representation and quick palette.
class ColorSwatchPalette extends StatelessWidget {
  const ColorSwatchPalette({
    super.key,
    required this.currentColor,
    required this.onColorSelected,
    this.allowTransparent = false,
    this.onTransparentSelected,
  });

  final ColorRgbaSnapshot currentColor;
  final ValueChanged<ColorRgbaSnapshot> onColorSelected;
  final bool allowTransparent;
  final VoidCallback? onTransparentSelected;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    return Container(
      width: 210,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: colors.border),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: colors.scrim.withValues(alpha: 0.25),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Hex Label & Current Color Preview
          Row(
            children: <Widget>[
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: currentColor.toColor(),
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  border: Border.all(color: colors.border),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                currentColor.toHexString(),
                style: theme.typography.mono.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
              const Spacer(),
              if (allowTransparent)
                AppPressable(
                  onPressed: onTransparentSelected,
                  builder: (BuildContext context, Set<WidgetState> states) {
                    final bool isHovered = states.contains(WidgetState.hovered);
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isHovered
                            ? colors.surfaceHover
                            : colors.surfaceRaised,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(color: colors.border),
                      ),
                      child: Text(
                        'None',
                        style: theme.typography.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),

          // Swatch Grid
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: kCuratedColorPalette.map((ColorRgbaSnapshot c) {
              final bool isSelected =
                  c.r == currentColor.r &&
                  c.g == currentColor.g &&
                  c.b == currentColor.b;

              return AppPressable(
                onPressed: () => onColorSelected(c),
                builder: (BuildContext context, Set<WidgetState> states) {
                  return Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: c.toColor(),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected ? colors.accent : colors.border,
                        width: isSelected ? 2.5 : 1.0,
                      ),
                    ),
                  );
                },
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
