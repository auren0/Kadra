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
  Offset? _dragStartGlobalPos;
  bool _dragThresholdExceeded = false;
  final Map<String, GlobalKey> _rowKeys = <String, GlobalKey>{};
  final AppPopoverController _blendModePopoverController =
      AppPopoverController();

  static const double _dragStartThresholdPx = 4.0;

  CanvasEditorController get _controller => widget.controller;

  GlobalKey _keyForNode(String nodeId) =>
      _rowKeys.putIfAbsent(nodeId, GlobalKey.new);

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

  bool _canDropOnto(LayerTreeEntry source, LayerTreeEntry target) {
    return source.node.parentId == target.node.parentId &&
        source.node.trackId == target.node.trackId;
  }

  Future<void> _handleReorder(
    List<LayerTreeEntry> entries,
    int fromDisplayIdx,
    int toDisplayIdx,
    bool isAbove,
  ) async {
    if (fromDisplayIdx < 0 ||
        fromDisplayIdx >= entries.length ||
        toDisplayIdx < 0 ||
        toDisplayIdx >= entries.length) {
      return;
    }

    final LayerTreeEntry source = entries[fromDisplayIdx];
    final LayerTreeEntry target = entries[toDisplayIdx];

    // Explicitly disallow cross-group and cross-track drops
    if (!_canDropOnto(source, target)) {
      return;
    }

    final int siblingCount = source.siblingCount;
    if (siblingCount <= 1) return;

    // Sibling display indices (0 = top-most sibling, siblingCount - 1 = bottom-most)
    final int srcDisplaySib =
        (siblingCount - 1) - source.siblingIndexFromBottom;
    final int dstDisplaySib =
        (siblingCount - 1) - target.siblingIndexFromBottom;

    final int insertPos = isAbove ? dstDisplaySib : dstDisplaySib + 1;
    final int newDisplaySib = insertPos > srcDisplaySib
        ? insertPos - 1
        : insertPos;

    if (newDisplaySib == srcDisplaySib) {
      // No actual order change -> do not create an Undo record
      return;
    }

    final int toSiblingIndexFromBottom = (siblingCount - 1) - newDisplaySib;

    await _controller.reorderNodeInScope(
      source.node.id,
      toSiblingIndexFromBottom,
      validateParent: true,
      targetParentId: source.node.parentId,
      validateTrack: true,
      targetTrackId: source.node.trackId,
    );
  }

  (int, bool)? _hitTestRowAtGlobalPosition(
    List<LayerTreeEntry> entries,
    Offset globalPos,
  ) {
    for (int i = 0; i < entries.length; i++) {
      final GlobalKey? key = _rowKeys[entries[i].node.id];
      final BuildContext? ctx = key?.currentContext;
      if (ctx == null) continue;
      final RenderObject? ro = ctx.findRenderObject();
      if (ro is! RenderBox || !ro.hasSize) continue;
      final Offset local = ro.globalToLocal(globalPos);
      if (local.dy >= 0 && local.dy <= ro.size.height) {
        return (i, local.dy < ro.size.height / 2.0);
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    final List<NodeSnapshot> nodes = _controller.activeNodes;
    final List<LayerTreeEntry> displayEntries =
        _controller.activeScene?.buildLayerTreeEntries() ?? <LayerTreeEntry>[];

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
            child: displayEntries.isEmpty
                ? _buildEmptyState(theme)
                : _buildLayerList(theme, displayEntries),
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

  Widget _buildLayerList(
    AppThemeData theme,
    List<LayerTreeEntry> displayEntries,
  ) {
    return ListView.builder(
      itemCount: displayEntries.length,
      itemBuilder: (BuildContext context, int index) {
        final LayerTreeEntry entry = displayEntries[index];
        final NodeSnapshot node = entry.node;
        final bool isSelected = _controller.selectionModel.isSelected(node.id);
        final bool isPrimary =
            _controller.selectionModel.primarySelection == node.id;
        final bool isEffectivelyLocked = _controller.isNodeEffectivelyLocked(
          node.id,
        );

        final bool isTarget =
            _dragThresholdExceeded && _targetDisplayIndex == index;

        return Listener(
          key: _keyForNode(node.id),
          onPointerDown: (PointerDownEvent event) {
            _draggingDisplayIndex = index;
            _dragStartGlobalPos = event.position;
            _dragThresholdExceeded = false;
            _targetDisplayIndex = null;
          },
          onPointerMove: (PointerMoveEvent event) {
            if (_draggingDisplayIndex == null || _dragStartGlobalPos == null) {
              return;
            }
            if (!_dragThresholdExceeded) {
              if ((event.position - _dragStartGlobalPos!).dy.abs() <
                  _dragStartThresholdPx) {
                return;
              }
              _dragThresholdExceeded = true;
            }

            final (int, bool)? hit = _hitTestRowAtGlobalPosition(
              displayEntries,
              event.position,
            );
            if (hit == null) {
              if (_targetDisplayIndex != null) {
                setState(() => _targetDisplayIndex = null);
              }
              return;
            }

            final int targetIdx = hit.$1;
            final bool above = hit.$2;
            final LayerTreeEntry sourceEntry =
                displayEntries[_draggingDisplayIndex!];
            final LayerTreeEntry targetEntry = displayEntries[targetIdx];

            if (!_canDropOnto(sourceEntry, targetEntry)) {
              if (_targetDisplayIndex != null) {
                setState(() => _targetDisplayIndex = null);
              }
              return;
            }

            if (_targetDisplayIndex != targetIdx || _isDragAbove != above) {
              setState(() {
                _targetDisplayIndex = targetIdx;
                _isDragAbove = above;
              });
            }
          },
          onPointerUp: (_) {
            final int? from = _draggingDisplayIndex;
            final int? to = _targetDisplayIndex;
            final bool above = _isDragAbove;
            final bool didDrag = _dragThresholdExceeded;

            _draggingDisplayIndex = null;
            _targetDisplayIndex = null;
            _dragStartGlobalPos = null;
            _dragThresholdExceeded = false;

            if (didDrag && from != null && to != null) {
              _handleReorder(displayEntries, from, to, above);
            }
            if (mounted) setState(() {});
          },
          onPointerCancel: (_) {
            setState(() {
              _draggingDisplayIndex = null;
              _targetDisplayIndex = null;
              _dragStartGlobalPos = null;
              _dragThresholdExceeded = false;
            });
          },
          child: LayerRowItem(
            node: node,
            isSelected: isSelected,
            isPrimary: isPrimary,
            depth: entry.depth,
            isEffectivelyLocked: isEffectivelyLocked,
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
            key: const ValueKey<String>('layers-opacity-slider'),
            value: selectedNode.opacity,
            min: 0.0,
            max: 1.0,
            semanticLabel: 'Layer opacity',
            onChangeStart: (_) {
              _controller.beginOpacityGesture(
                'Adjust Layer Opacity',
                owner: 'layers:opacity',
              );
            },
            onChanged: (double val) {
              _controller.updateOpacityGesture(
                selectedNode.id,
                val,
                owner: 'layers:opacity',
              );
            },
            onChangeEnd: (_) {
              _controller.commitGesture(owner: 'layers:opacity');
            },
            onChangeCancel: () {
              _controller.cancelGesture(owner: 'layers:opacity');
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
