import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';

import '../controller/canvas_editor_controller.dart';
import '../models/canvas_document_models.dart';

/// Context inspector section for editing media parameters (image / video fit).
class MediaInspectorSection extends StatelessWidget {
  const MediaInspectorSection({
    super.key,
    required this.controller,
    required this.node,
    required this.fit,
    this.assetId,
  });

  final CanvasEditorController controller;
  final NodeSnapshot node;
  final MediaFitEnum fit;
  final String? assetId;

  static const List<Map<String, dynamic>> _fitOptions = <Map<String, dynamic>>[
    <String, dynamic>{'fit': MediaFitEnum.contain, 'label': 'Contain'},
    <String, dynamic>{'fit': MediaFitEnum.cover, 'label': 'Cover'},
    <String, dynamic>{'fit': MediaFitEnum.fill, 'label': 'Fill'},
    <String, dynamic>{'fit': MediaFitEnum.none, 'label': 'None'},
  ];

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Media Properties',
            style: theme.typography.bodyStrong.copyWith(fontSize: 13),
          ),
          const SizedBox(height: AppSpacing.md),

          // Asset ID
          if (assetId != null && assetId!.isNotEmpty) ...<Widget>[
            Row(
              children: <Widget>[
                Text(
                  'Asset ID',
                  style: theme.typography.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                const Spacer(),
                Container(
                  constraints: const BoxConstraints(maxWidth: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceHover,
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                    border: Border.all(color: colors.border),
                  ),
                  child: Text(
                    assetId!,
                    style: theme.typography.mono.copyWith(fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
          ],

          // Media Fit Picker
          Text(
            'Content Fit',
            style: theme.typography.body.copyWith(fontSize: 12),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: _fitOptions.map((Map<String, dynamic> item) {
              final MediaFitEnum optFit = item['fit'] as MediaFitEnum;
              final String label = item['label'] as String;
              final bool isSelected = optFit == fit;

              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: AppPressable(
                    onPressed: () {
                      controller.updateMediaFit(node.id, optFit);
                    },
                    builder: (BuildContext context, Set<WidgetState> states) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.xs,
                        ),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? colors.surfacePressed
                              : colors.surfaceHover,
                          borderRadius: BorderRadius.circular(AppRadii.sm),
                          border: Border.all(
                            color: isSelected ? colors.accent : colors.border,
                            width: isSelected ? 1.5 : 1.0,
                          ),
                        ),
                        child: Text(
                          label,
                          style: theme.typography.caption.copyWith(
                            fontSize: 11,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: isSelected
                                ? colors.accent
                                : colors.textPrimary,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
