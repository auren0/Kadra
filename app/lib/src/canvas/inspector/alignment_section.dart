import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';

import '../controller/canvas_editor_controller.dart';

/// Alignment controls section for aligning single nodes to the canvas
/// or aligning multiple selected nodes to each other / canvas.
class AlignmentSection extends StatefulWidget {
  const AlignmentSection({super.key, required this.controller});

  final CanvasEditorController controller;

  @override
  State<AlignmentSection> createState() => _AlignmentSectionState();
}

class _AlignmentSectionState extends State<AlignmentSection> {
  bool _relativeToCanvas = false;

  CanvasEditorController get _controller => widget.controller;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    final int selectionCount =
        _controller.selectionModel.selectedNodeIds.length;
    final bool isMulti = selectionCount > 1;

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Section Title & Relative Mode Switch (Canvas vs Selection)
          Row(
            children: <Widget>[
              Text('Alignment', style: theme.typography.bodyStrong),
              const Spacer(),
              if (isMulti)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    AppPressable(
                      onPressed: () =>
                          setState(() => _relativeToCanvas = false),
                      builder: (BuildContext context, Set<WidgetState> states) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: !_relativeToCanvas
                                ? colors.accent
                                : colors.surfaceHover,
                            borderRadius: BorderRadius.circular(AppRadii.sm),
                          ),
                          child: Text(
                            'Selection',
                            style: theme.typography.caption.copyWith(
                              color: !_relativeToCanvas
                                  ? colors.textOnAccent
                                  : colors.textSecondary,
                              fontWeight: !_relativeToCanvas
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                    AppPressable(
                      onPressed: () => setState(() => _relativeToCanvas = true),
                      builder: (BuildContext context, Set<WidgetState> states) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _relativeToCanvas
                                ? colors.accent
                                : colors.surfaceHover,
                            borderRadius: BorderRadius.circular(AppRadii.sm),
                          ),
                          child: Text(
                            'Canvas',
                            style: theme.typography.caption.copyWith(
                              color: _relativeToCanvas
                                  ? colors.textOnAccent
                                  : colors.textSecondary,
                              fontWeight: _relativeToCanvas
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceHover,
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                  ),
                  child: Text(
                    'To Canvas',
                    style: theme.typography.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),

          // 6 Alignment Action Buttons
          Container(
            padding: const EdgeInsets.all(AppSpacing.xxs),
            decoration: BoxDecoration(
              color: colors.surfaceHover,
              borderRadius: BorderRadius.circular(AppRadii.sm),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: <Widget>[
                AppIconButton(
                  icon: AppIcons.alignLeft,
                  semanticLabel: 'Align Left',
                  onPressed: () => _controller.alignSelection(
                    CanvasAlignmentAction.left,
                    relativeToCanvas: _relativeToCanvas,
                  ),
                ),
                AppIconButton(
                  icon: AppIcons.alignCenterHorizontal,
                  semanticLabel: 'Align Center Horizontally',
                  onPressed: () => _controller.alignSelection(
                    CanvasAlignmentAction.centerHorizontal,
                    relativeToCanvas: _relativeToCanvas,
                  ),
                ),
                AppIconButton(
                  icon: AppIcons.alignRight,
                  semanticLabel: 'Align Right',
                  onPressed: () => _controller.alignSelection(
                    CanvasAlignmentAction.right,
                    relativeToCanvas: _relativeToCanvas,
                  ),
                ),
                Container(width: 1, height: 16, color: colors.border),
                AppIconButton(
                  icon: AppIcons.alignTop,
                  semanticLabel: 'Align Top',
                  onPressed: () => _controller.alignSelection(
                    CanvasAlignmentAction.top,
                    relativeToCanvas: _relativeToCanvas,
                  ),
                ),
                AppIconButton(
                  icon: AppIcons.alignCenterVertical,
                  semanticLabel: 'Align Center Vertically',
                  onPressed: () => _controller.alignSelection(
                    CanvasAlignmentAction.centerVertical,
                    relativeToCanvas: _relativeToCanvas,
                  ),
                ),
                AppIconButton(
                  icon: AppIcons.alignBottom,
                  semanticLabel: 'Align Bottom',
                  onPressed: () => _controller.alignSelection(
                    CanvasAlignmentAction.bottom,
                    relativeToCanvas: _relativeToCanvas,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
