import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';

import '../controller/canvas_editor_controller.dart';
import '../models/canvas_document_models.dart';

/// Context inspector section displayed when no canvas object is selected.
///
/// Presents global canvas specifications, artboard dimensions, background color,
/// and active scene metadata.
class CanvasPropertiesSection extends StatelessWidget {
  const CanvasPropertiesSection({super.key, required this.controller});

  final CanvasEditorController controller;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    final DocumentSnapshot? doc = controller.document;
    final CanvasSettingsSnapshot? settings = doc?.settings;
    final SceneSnapshot? scene = controller.activeScene;

    final int width = settings?.width ?? 1080;
    final int height = settings?.height ?? 1080;
    final ColorRgbaSnapshot bg =
        settings?.backgroundColor ?? ColorRgbaSnapshot.white;
    final double durationSec = (scene?.durationUs ?? 5000000) / 1000000.0;
    final int layerCount = controller.activeNodes.length;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Section Title
          Text('Artboard Properties', style: theme.typography.bodyStrong),
          const SizedBox(height: AppSpacing.sm),

          // Dimensions Readout
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: colors.surfaceHover,
              borderRadius: BorderRadius.circular(AppRadii.sm),
              border: Border.all(color: colors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      'Size',
                      style: theme.typography.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    Flexible(
                      child: Text(
                        '$width × $height',
                        style: theme.typography.mono.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      'Aspect',
                      style: theme.typography.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    Flexible(
                      child: Text(
                        '${(width / height).toStringAsFixed(2)}:1',
                        style: theme.typography.mono.copyWith(
                          color: colors.textSecondary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Background Color
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text('Background', style: theme.typography.body),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: bg.toColor(),
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.border),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    bg.toHexString(),
                    style: theme.typography.mono.copyWith(
                      fontSize: 12,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Scene Details
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text('Active Page', style: theme.typography.body),
              Flexible(
                child: Text(
                  scene?.name ?? 'Page 1',
                  style: theme.typography.bodyStrong.copyWith(
                    color: colors.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text('Duration', style: theme.typography.body),
              Text(
                '${durationSec.toStringAsFixed(1)}s',
                style: theme.typography.mono.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text('Total Layers', style: theme.typography.body),
              Text(
                '$layerCount',
                style: theme.typography.mono.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
