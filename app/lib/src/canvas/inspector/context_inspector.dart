import 'package:flutter/widgets.dart';
import 'package:kadra_design/kadra_design.dart';

import '../controller/canvas_editor_controller.dart';
import '../models/canvas_document_models.dart';
import 'alignment_section.dart';
import 'canvas_properties_section.dart';
import 'media_inspector_section.dart';
import 'shape_inspector_section.dart';
import 'transform_section.dart';
import 'typography_inspector_section.dart';

/// Context-sensitive property inspector panel for the Kadra canvas.
///
/// Dynamically updates its displayed sections according to the active selection:
/// - **Empty selection**: Canvas & Scene global properties ([CanvasPropertiesSection]).
/// - **Single ShapeNode**: [AlignmentSection], [TransformSection], and [ShapeInspectorSection].
/// - **Single TextNode**: [AlignmentSection], [TransformSection], and [TypographyInspectorSection].
/// - **Single Image / VideoNode**: [AlignmentSection], [TransformSection], and [MediaInspectorSection].
/// - **Single GroupNode**: [AlignmentSection], [TransformSection], and group membership summary.
/// - **Multiple nodes**: [AlignmentSection] (with selection/canvas modes) and multi-selection metrics.
class ContextInspector extends StatefulWidget {
  const ContextInspector({super.key, required this.controller, this.onClose});

  /// Central canvas coordinator.
  final CanvasEditorController controller;

  /// Optional close callback for compact/drawer views.
  final VoidCallback? onClose;

  @override
  State<ContextInspector> createState() => _ContextInspectorState();
}

class _ContextInspectorState extends State<ContextInspector> {
  CanvasEditorController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onControllerChanged);
    _controller.selectionModel.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(ContextInspector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      oldWidget.controller.selectionModel.removeListener(_onControllerChanged);
      _controller.addListener(_onControllerChanged);
      _controller.selectionModel.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.selectionModel.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    final Set<String> selectedIds = _controller.selectionModel.selectedNodeIds;

    return Container(
      color: colors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Panel Header
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.border)),
            ),
            child: Row(
              children: <Widget>[
                Text(
                  'Inspector',
                  style: theme.typography.bodyStrong.copyWith(fontSize: 13),
                ),
                const Spacer(),
                if (widget.onClose != null)
                  AppIconButton(
                    icon: AppIcons.close,
                    semanticLabel: 'Close Inspector',
                    onPressed: widget.onClose,
                  ),
              ],
            ),
          ),

          // Scrollable Sections Body
          Expanded(
            child: SingleChildScrollView(
              key: const ValueKey<String>('context-inspector-scroll-view'),
              child: _buildInspectorContent(theme, selectedIds),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInspectorContent(AppThemeData theme, Set<String> selectedIds) {
    final AppColors colors = theme.colors;

    // 1. Empty Selection -> Canvas Properties
    if (selectedIds.isEmpty) {
      return CanvasPropertiesSection(controller: _controller);
    }

    // 2. Multiple Selection
    if (selectedIds.length > 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AlignmentSection(controller: _controller),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: colors.surfaceHover,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: colors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Multiple Selection',
                    style: theme.typography.bodyStrong.copyWith(fontSize: 13),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '${selectedIds.length} objects selected across current scene.',
                    style: theme.typography.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    // 3. Single Node Selection
    final String selectedId = selectedIds.first;
    final NodeSnapshot? node = _controller.document?.findNode(selectedId);

    if (node == null) {
      return CanvasPropertiesSection(controller: _controller);
    }

    final NodeKindSnapshot kind = node.kind;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Transform Section (common to all single nodes)
        TransformSection(controller: _controller, node: node),

        // Alignment Section
        AlignmentSection(controller: _controller),

        // Type-Specific Inspector Section
        if (kind is ShapeNodeSnapshot)
          ShapeInspectorSection(
            controller: _controller,
            node: node,
            shape: kind,
          )
        else if (kind is TextNodeSnapshot)
          TypographyInspectorSection(
            controller: _controller,
            node: node,
            textStyle: kind,
          )
        else if (kind is ImageNodeSnapshot)
          MediaInspectorSection(
            controller: _controller,
            node: node,
            fit: kind.fit,
            assetId: kind.assetId,
          )
        else if (kind is VideoNodeSnapshot)
          MediaInspectorSection(
            controller: _controller,
            node: node,
            fit: kind.fit,
            assetId: kind.assetId,
          )
        else if (kind is GroupNodeSnapshot)
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Group Information',
                  style: theme.typography.bodyStrong.copyWith(fontSize: 13),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Contains ${kind.childrenIds.length} grouped items.',
                  style: theme.typography.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
