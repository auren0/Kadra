import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';

import '../controller/canvas_editor_controller.dart';
import '../models/canvas_document_models.dart';
import 'layer_row_item.dart';

/// Reorderable layer stack panel for Kadra's canvas editor.
///
/// Principles & Invariants:
/// - **Visual Stacking Order**: Layers are presented top-to-bottom matching real canvas composition.
///   Row 0 is the visually top-most element (`scene.nodes.last`), while the bottom row is the
///   deepest background layer (`scene.nodes.first`).
/// - **Zero Material / Cupertino**: Built purely on `package:flutter/widgets.dart` and `kadra_design`.
/// - **Single Source of Truth**: Reads exclusively from [CanvasEditorController.document] and
///   synchronizes selection with [CanvasEditorController.selectionModel].
/// - **Single-Entry Undo**: Reorder operations commit exactly ONE [DocumentOp.reorderNode] entry.
class LayerTreePanel extends StatefulWidget {
  const LayerTreePanel({super.key, required this.controller, this.onClose});

  /// The active editor workspace controller.
  final CanvasEditorController controller;

  /// Callback when user closes or collapses the panel.
  final VoidCallback? onClose;

  @override
  State<LayerTreePanel> createState() => _LayerTreePanelState();
}

class _LayerTreePanelState extends State<LayerTreePanel> {
  int? _draggingDisplayIndex;
  int? _targetDisplayIndex;
  bool _isDragAbove = false;
  final AppPopoverController _blendModePopoverController =
      AppPopoverController();

  CanvasEditorController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleUpdate);
  }

  @override
  void didUpdateWidget(LayerTreePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleUpdate);
      widget.controller.addListener(_handleUpdate);
    }
  }

  @override
  void dispose() {
    _blendModePopoverController.dispose();
    _controller.removeListener(_handleUpdate);
    super.dispose();
  }

  void _handleUpdate() {
    if (mounted) setState(() {});
  }

  void _handleTapRow(String nodeId) {
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    final bool isMulti =
        keyboard.isShiftPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed;

    if (isMulti) {
      _controller.selectionModel.toggleSelection(nodeId);
    } else {
      _controller.selectionModel.selectSingle(nodeId);
    }
  }

  Future<void> _handleReorder(int fromDisplayIdx, int toDisplayIdx) async {
    final List<NodeSnapshot> nodes = _controller.activeNodes;
    if (nodes.isEmpty || fromDisplayIdx == toDisplayIdx) return;

    // Convert display indices (reversed) to actual indices in scene.nodes
    final int actualTotal = nodes.length;
    final int fromActualIdx = (actualTotal - 1) - fromDisplayIdx;
    final int toActualIdx = (actualTotal - 1) - toDisplayIdx;

    final NodeSnapshot node = nodes[fromActualIdx];
    await _controller.reorderNode(node.id, fromActualIdx, toActualIdx);
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    final List<NodeSnapshot> nodes = _controller.activeNodes;
    // Display list: top visual layer (nodes.last) is at top of panel
    final List<NodeSnapshot> displayNodes = nodes.reversed.toList();

    final String? primaryId = _controller.selectionModel.primarySelection;
    final NodeSnapshot? selectedNode = primaryId != null
        ? _controller.document?.findNode(primaryId)
        : null;

    return Container(
      key: const ValueKey<String>('layer-tree-panel'),
      color: colors.surface,
      child: Column(
        children: <Widget>[
          // Header Bar
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(bottom: BorderSide(color: colors.border)),
            ),
            child: Row(
              children: <Widget>[
                AppIcon(
                  AppIcons.layers,
                  size: AppIconSize.sm,
                  color: colors.accent,
                ),
                const SizedBox(width: AppSpacing.sm),
                Text('Layers', style: theme.typography.bodyStrong),
                const SizedBox(width: AppSpacing.xs),

                // Count Badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceHover,
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                    border: Border.all(color: colors.border),
                  ),
                  child: Text(
                    '${nodes.length}',
                    style: theme.typography.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),

                const Spacer(),

                // Collapse Button
                if (widget.onClose != null)
                  AppIconButton(
                    icon: AppIcons.close,
                    semanticLabel: 'Close layers panel',
                    onPressed: widget.onClose,
                  ),
              ],
            ),
          ),

          // Layer List or Empty State
          Expanded(
            child: displayNodes.isEmpty
                ? _buildEmptyState(theme)
                : _buildLayerList(theme, displayNodes),
          ),

          // Selected Layer Quick Properties Bar (Opacity + Blend Mode)
          if (selectedNode != null)
            _buildQuickPropertiesBar(theme, selectedNode),
        ],
      ),
    );
  }

  Widget _buildEmptyState(AppThemeData theme) {
    final AppColors colors = theme.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AppIcon(
              AppIcons.layers,
              size: AppIconSize.lg,
              color: colors.textDisabled,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'No Layers Yet',
              style: theme.typography.heading.copyWith(
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Elements placed on the canvas will appear here in visual stacking order.',
              style: theme.typography.caption.copyWith(
                color: colors.textDisabled,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLayerList(AppThemeData theme, List<NodeSnapshot> displayNodes) {
    return ListView.builder(
      itemCount: displayNodes.length,
      itemBuilder: (BuildContext context, int index) {
        final NodeSnapshot node = displayNodes[index];
        final bool isSelected = _controller.selectionModel.isSelected(node.id);
        final bool isPrimary =
            _controller.selectionModel.primarySelection == node.id;

        final bool isTarget = _targetDisplayIndex == index;

        return Listener(
          onPointerDown: (_) {
            _draggingDisplayIndex = index;
          },
          onPointerMove: (PointerMoveEvent event) {
            if (_draggingDisplayIndex == null) return;
            // Determine drag direction and target
            final RenderBox? box = context.findRenderObject() as RenderBox?;
            if (box == null) return;
            final Offset localPos = box.globalToLocal(event.position);
            final double rowHeight = box.size.height;
            final bool above = localPos.dy < (rowHeight / 2.0);
            if (_targetDisplayIndex != index || _isDragAbove != above) {
              setState(() {
                _targetDisplayIndex = index;
                _isDragAbove = above;
              });
            }
          },
          onPointerUp: (_) {
            if (_draggingDisplayIndex != null && _targetDisplayIndex != null) {
              final int from = _draggingDisplayIndex!;
              final int to = _targetDisplayIndex!;
              _draggingDisplayIndex = null;
              _targetDisplayIndex = null;
              _handleReorder(from, to);
            } else {
              _draggingDisplayIndex = null;
              _targetDisplayIndex = null;
              setState(() {});
            }
          },
          onPointerCancel: (_) {
            setState(() {
              _draggingDisplayIndex = null;
              _targetDisplayIndex = null;
            });
          },
          child: LayerRowItem(
            node: node,
            isSelected: isSelected,
            isPrimary: isPrimary,
            depth: node.parentId != null ? 1 : 0,
            isDragTarget: isTarget,
            isDragAbove: _isDragAbove,
            onTap: () => _handleTapRow(node.id),
            onShiftTap: () =>
                _controller.selectionModel.toggleSelection(node.id),
            onToggleVisibility: () => _controller.toggleNodeVisibility(node.id),
            onToggleLock: () => _controller.toggleNodeLock(node.id),
          ),
        );
      },
    );
  }

  Widget _buildQuickPropertiesBar(
    AppThemeData theme,
    NodeSnapshot selectedNode,
  ) {
    final AppColors colors = theme.colors;
    final int opacityPercent = (selectedNode.opacity * 100).round();

    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: colors.surfaceHover,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Opacity Slider Row
          Row(
            children: <Widget>[
              Text(
                'Opacity',
                style: theme.typography.caption.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              const Spacer(),
              Text(
                '$opacityPercent%',
                style: theme.typography.mono.copyWith(
                  color: colors.textPrimary,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          AppSlider(
            value: selectedNode.opacity,
            min: 0.0,
            max: 1.0,
            onChanged: (double val) {
              _controller.updateOpacity(selectedNode.id, val);
            },
          ),
          const SizedBox(height: AppSpacing.xs),

          // Blend Mode Selector
          Row(
            children: <Widget>[
              Text(
                'Blend Mode',
                style: theme.typography.caption.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              const Spacer(),
              AppPopover(
                controller: _blendModePopoverController,
                child: AppPressable(
                  onPressed: _blendModePopoverController.toggle,
                  builder: (BuildContext context, Set<WidgetState> states) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xxs,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(color: colors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            selectedNode.blendMode.displayName,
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
                contentBuilder: (BuildContext context) =>
                    _buildBlendModeMenu(theme, selectedNode),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBlendModeMenu(AppThemeData theme, NodeSnapshot selectedNode) {
    final AppColors colors = theme.colors;

    return Container(
      width: 160,
      constraints: const BoxConstraints(maxHeight: 260),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: colors.border),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: colors.scrim.withValues(alpha: 0.2),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
        children: BlendModeEnum.values.map((BlendModeEnum mode) {
          final bool isCurrent = mode == selectedNode.blendMode;
          return AppPressable(
            onPressed: () {
              _controller.updateBlendMode(selectedNode.id, mode);
              _blendModePopoverController.close();
            },
            builder: (BuildContext context, Set<WidgetState> states) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                color: isCurrent ? colors.surfaceHover : colors.surface,
                child: Row(
                  children: <Widget>[
                    Text(
                      mode.displayName,
                      style: theme.typography.body.copyWith(
                        color: isCurrent ? colors.accent : colors.textPrimary,
                        fontWeight: isCurrent
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                    const Spacer(),
                    if (isCurrent)
                      AppIcon(
                        AppIcons.checkmark,
                        size: AppIconSize.sm,
                        color: colors.accent,
                      ),
                  ],
                ),
              );
            },
          );
        }).toList(),
      ),
    );
  }
}
