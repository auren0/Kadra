import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:kadra_engine/kadra_engine.dart';

import '../canvas_viewport_controller.dart';
import '../models/canvas_document_models.dart';
import '../selection/canvas_selection_model.dart';

/// Alignment modes supported by the editor.
enum CanvasAlignmentAction {
  left,
  centerHorizontal,
  right,
  top,
  centerVertical,
  bottom,
}

/// Central coordinating controller for Kadra's canvas editor workspace.
///
/// Ensures a single source of truth:
/// - [EngineDocumentSession] is the canonical owner of project data and Undo/Redo.
/// - [CanvasSelectionModel] is the single source of truth for active selection.
/// - [EngineRenderSession] provides deterministic raster frames.
/// - Document state changes atomically sync the layer stack, inspector, and renderer.
class CanvasEditorController extends ChangeNotifier {
  CanvasEditorController({
    required this.documentSession,
    required this.renderSession,
    CanvasSelectionModel? selectionModel,
    CanvasViewportController? viewportController,
  }) : selectionModel = selectionModel ?? CanvasSelectionModel(),
       viewportController = viewportController ?? CanvasViewportController() {
    this.selectionModel.addListener(_onSelectionChanged);
  }

  /// Active document session executing reversible operations.
  final EngineDocumentSession documentSession;

  /// Active rendering session producing canvas frames.
  final EngineRenderSession renderSession;

  /// Selection manager for canvas nodes.
  final CanvasSelectionModel selectionModel;

  /// Camera and pan/zoom controller for the viewport.
  final CanvasViewportController viewportController;

  DocumentSnapshot? _document;
  bool _canUndo = false;
  bool _canRedo = false;
  int _undoCount = 0;
  int _redoCount = 0;
  String? _lastError;
  bool _isBusy = false;
  List<EngineLoadedFont> _availableFonts = <EngineLoadedFont>[];

  bool _isLayersPanelOpen = true;
  bool _isInspectorPanelOpen = true;

  /// Parsed immutable document snapshot.
  DocumentSnapshot? get document => _document;

  /// Whether undo is currently available.
  bool get canUndo => _canUndo;

  /// Whether redo is currently available.
  bool get canRedo => _canRedo;

  /// Number of available undo operations.
  int get undoCount => _undoCount;

  /// Number of available redo operations.
  int get redoCount => _redoCount;

  /// Last error message, if any.
  String? get lastError => _lastError;

  /// Whether an asynchronous operation is in progress.
  bool get isBusy => _isBusy;

  /// Registered fonts available for typography in this session.
  List<EngineLoadedFont> get availableFonts => _availableFonts;

  /// Whether the left layer stack panel is open.
  bool get isLayersPanelOpen => _isLayersPanelOpen;

  /// Whether the right inspector panel is open.
  bool get isInspectorPanelOpen => _isInspectorPanelOpen;

  /// Primary active scene.
  SceneSnapshot? get activeScene => _document?.primaryScene;

  /// Nodes in the active scene.
  List<NodeSnapshot> get activeNodes =>
      _document?.primarySceneNodes ?? <NodeSnapshot>[];

  /// Initializes the controller and fetches initial document state.
  Future<void> initialize() async {
    await reloadDocument();
    await _loadFonts();
  }

  /// Toggles visibility of the layer tree panel.
  void toggleLayersPanel() {
    _isLayersPanelOpen = !_isLayersPanelOpen;
    notifyListeners();
  }

  /// Toggles visibility of the context inspector panel.
  void toggleInspectorPanel() {
    _isInspectorPanelOpen = !_isInspectorPanelOpen;
    notifyListeners();
  }

  /// Sets visibility of the layer tree panel.
  void setLayersPanelOpen(bool open) {
    if (_isLayersPanelOpen != open) {
      _isLayersPanelOpen = open;
      notifyListeners();
    }
  }

  /// Sets visibility of the context inspector panel.
  void setInspectorPanelOpen(bool open) {
    if (_isInspectorPanelOpen != open) {
      _isInspectorPanelOpen = open;
      notifyListeners();
    }
  }

  /// Clears error message.
  void clearError() {
    if (_lastError != null) {
      _lastError = null;
      notifyListeners();
    }
  }

  Future<void> _loadFonts() async {
    try {
      final List<EngineLoadedFont> fonts = await renderSession.listFonts();
      _availableFonts = fonts;
      notifyListeners();
    } catch (_) {}
  }

  /// Fetches latest JSON snapshot from [documentSession], parses [DocumentSnapshot],
  /// prunes invalid selections, and updates history flags.
  Future<void> reloadDocument() async {
    try {
      final String jsonStr = await documentSession.getJson();
      final dynamic decoded = jsonDecode(jsonStr);
      if (decoded is Map<String, dynamic>) {
        _document = DocumentSnapshot.fromJson(decoded);
      }

      // Prune invalid selected IDs that no longer exist in the document
      if (_document != null && selectionModel.hasSelection) {
        final Set<String> existingIds = _document!.primarySceneNodes
            .map((NodeSnapshot n) => n.id)
            .toSet();
        final List<String> toRemove = <String>[];
        for (final String id in selectionModel.selectedNodeIds) {
          if (!existingIds.contains(id)) {
            toRemove.add(id);
          }
        }
        for (final String id in toRemove) {
          selectionModel.toggleSelection(id);
        }
      }

      _canUndo = await documentSession.canUndo();
      _canRedo = await documentSession.canRedo();
      _undoCount = await documentSession.undoCount();
      _redoCount = await documentSession.redoCount();
      _lastError = null;
    } catch (e) {
      _lastError = e.toString();
    }
    notifyListeners();
  }

  /// Executes an atomic [DocumentOp], updates render session, and syncs UI.
  Future<bool> executeOp(DocumentOp op) async {
    _isBusy = true;
    _lastError = null;
    notifyListeners();

    try {
      await documentSession.applyDocumentOp(op);
      final String newJson = await documentSession.getJson();
      await renderSession.updateDocument(newJson);
      await reloadDocument();
      return true;
    } catch (e) {
      _lastError = e.toString();
      notifyListeners();
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  /// Undoes the last operation.
  Future<bool> undo() async {
    if (!_canUndo) return false;
    _isBusy = true;
    notifyListeners();

    try {
      await documentSession.undo();
      final String newJson = await documentSession.getJson();
      await renderSession.updateDocument(newJson);
      await reloadDocument();
      return true;
    } catch (e) {
      _lastError = e.toString();
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  /// Redoes the most recently undone operation.
  Future<bool> redo() async {
    if (!_canRedo) return false;
    _isBusy = true;
    notifyListeners();

    try {
      await documentSession.redo();
      final String newJson = await documentSession.getJson();
      await renderSession.updateDocument(newJson);
      await reloadDocument();
      return true;
    } catch (e) {
      _lastError = e.toString();
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  /// Toggles visibility of a specific node.
  Future<bool> toggleNodeVisibility(String nodeId) async {
    final NodeSnapshot? node = _document?.findNode(nodeId);
    if (node == null || activeScene == null) return false;

    return executeOp(
      DocumentOp.updateVisibility(
        sceneId: activeScene!.id,
        nodeId: nodeId,
        isVisible: !node.isVisible,
      ),
    );
  }

  /// Toggles lock status of a specific node.
  Future<bool> toggleNodeLock(String nodeId) async {
    final NodeSnapshot? node = _document?.findNode(nodeId);
    if (node == null || activeScene == null) return false;

    return executeOp(
      DocumentOp.updateLock(
        sceneId: activeScene!.id,
        nodeId: nodeId,
        isLocked: !node.isLocked,
      ),
    );
  }

  /// Updates blend mode of a specific node.
  Future<bool> updateBlendMode(String nodeId, BlendModeEnum blendMode) async {
    final NodeSnapshot? node = _document?.findNode(nodeId);
    if (node == null || activeScene == null) return false;

    return executeOp(
      DocumentOp.updateBlendMode(
        sceneId: activeScene!.id,
        nodeId: nodeId,
        blendMode: blendMode.schemaValue,
      ),
    );
  }

  /// Updates opacity of a specific node.
  Future<bool> updateOpacity(String nodeId, double opacity) async {
    final NodeSnapshot? node = _document?.findNode(nodeId);
    if (node == null || activeScene == null) return false;

    final double clamped = opacity.clamp(0.0, 1.0);
    return executeOp(
      DocumentOp.updateOpacity(
        sceneId: activeScene!.id,
        nodeId: nodeId,
        newOpacity: clamped,
        oldOpacity: node.opacity,
      ),
    );
  }

  /// Renames a node in the layer stack.
  Future<bool> updateNodeName(String nodeId, String newName) async {
    final NodeSnapshot? node = _document?.findNode(nodeId);
    if (node == null || activeScene == null) return false;
    if (newName.trim().isEmpty) return false;

    return executeOp(
      DocumentOp.updateNodeName(
        sceneId: activeScene!.id,
        nodeId: nodeId,
        newName: newName.trim(),
      ),
    );
  }

  /// Reorders a node in the scene's layer list.
  ///
  /// Note: [fromIndex] and [toIndex] refer to the actual indices in `Scene.nodes`.
  Future<bool> reorderNode(String nodeId, int fromIndex, int toIndex) async {
    if (activeScene == null) return false;
    if (fromIndex == toIndex) return true;

    return executeOp(
      DocumentOp.reorderNode(
        sceneId: activeScene!.id,
        nodeId: nodeId,
        fromIndex: fromIndex,
        toIndex: toIndex,
      ),
    );
  }

  /// Updates geometric 2D transform of a specific node.
  Future<bool> updateTransform(
    String nodeId, {
    double? posX,
    double? posY,
    double? width,
    double? height,
    double? rotationDeg,
    double? scaleX,
    double? scaleY,
  }) async {
    final NodeSnapshot? node = _document?.findNode(nodeId);
    if (node == null || activeScene == null) return false;

    final TransformSnapshot current = node.transform;
    final TransformSnapshot next = current.copyWith(
      posX: posX,
      posY: posY,
      width: width != null && width > 0 ? width : null,
      height: height != null && height > 0 ? height : null,
      rotationDeg: rotationDeg,
      scaleX: scaleX,
      scaleY: scaleY,
    );

    return executeOp(
      DocumentOp.updateTransform(
        sceneId: activeScene!.id,
        nodeId: nodeId,
        newTransform: next.toJson(),
        oldTransform: current.toJson(),
      ),
    );
  }

  /// Updates shape styling of a [ShapeNodeSnapshot].
  Future<bool> updateShapeStyle(
    String nodeId,
    ShapeNodeSnapshot newShape,
  ) async {
    final NodeSnapshot? node = _document?.findNode(nodeId);
    if (node == null || activeScene == null) return false;

    return executeOp(
      DocumentOp.updateShapeStyle(
        sceneId: activeScene!.id,
        nodeId: nodeId,
        newShape: newShape.toJson(),
      ),
    );
  }

  /// Updates typography styling of a [TextNodeSnapshot].
  Future<bool> updateTextStyle(String nodeId, TextNodeSnapshot newStyle) async {
    final NodeSnapshot? node = _document?.findNode(nodeId);
    if (node == null || activeScene == null) return false;

    return executeOp(
      DocumentOp.updateTextStyle(
        sceneId: activeScene!.id,
        nodeId: nodeId,
        newStyle: newStyle.toJson(),
      ),
    );
  }

  /// Updates media fit mode of an [ImageNodeSnapshot] or [VideoNodeSnapshot].
  Future<bool> updateMediaFit(String nodeId, MediaFitEnum fit) async {
    if (activeScene == null) return false;

    return executeOp(
      DocumentOp.updateMediaFit(
        sceneId: activeScene!.id,
        nodeId: nodeId,
        newFit: fit.schemaValue,
      ),
    );
  }

  /// Continuous gesture helper for smooth opacity slider dragging.
  Future<void> beginOpacityGesture(String label) async {
    try {
      await documentSession.beginGesture(label);
    } catch (_) {}
  }

  /// Incremental update during an opacity slider gesture.
  Future<void> updateOpacityGesture(String nodeId, double opacity) async {
    final NodeSnapshot? node = _document?.findNode(nodeId);
    if (node == null || activeScene == null) return;

    final double clamped = opacity.clamp(0.0, 1.0);
    try {
      await documentSession.updateGestureOp(
        DocumentOp.updateOpacity(
          sceneId: activeScene!.id,
          nodeId: nodeId,
          newOpacity: clamped,
          oldOpacity: node.opacity,
        ),
      );
      final String jsonStr = await documentSession.getJson();
      await renderSession.updateDocument(jsonStr);
      // Reload in-memory snapshot without full DB check
      final dynamic decoded = jsonDecode(jsonStr);
      if (decoded is Map<String, dynamic>) {
        _document = DocumentSnapshot.fromJson(decoded);
      }
      notifyListeners();
    } catch (_) {}
  }

  /// Commits a continuous gesture transaction, recording exactly ONE Undo entry.
  Future<void> commitGesture() async {
    try {
      await documentSession.commitGesture();
      await reloadDocument();
    } catch (_) {}
  }

  /// Cancels an in-progress gesture without recording an Undo entry.
  Future<void> cancelGesture() async {
    try {
      await documentSession.cancelGesture();
      final String jsonStr = await documentSession.getJson();
      await renderSession.updateDocument(jsonStr);
      await reloadDocument();
    } catch (_) {}
  }

  /// Aligns selected nodes either relative to canvas bounds or selection bounding box.
  ///
  /// Uses [EngineNodeBounds] from Rust for true affine geometric precision.
  /// Dispatches an atomic [DocumentOp.batch] so one click = exactly ONE Undo step!
  Future<bool> alignSelection(
    CanvasAlignmentAction action, {
    required bool relativeToCanvas,
  }) async {
    if (activeScene == null || !selectionModel.hasSelection) return false;

    _isBusy = true;
    notifyListeners();

    try {
      final List<EngineNodeBounds> allBounds = await documentSession
          .getNodeBounds(sceneId: activeScene!.id);
      final Map<String, EngineNodeBounds> boundsMap =
          <String, EngineNodeBounds>{
            for (final EngineNodeBounds b in allBounds) b.nodeId: b,
          };

      final List<NodeSnapshot> selectedNodes = activeNodes
          .where((NodeSnapshot n) => selectionModel.isSelected(n.id))
          .toList();
      if (selectedNodes.isEmpty) return false;

      double targetMinX = 0;
      double targetMaxX = activeScene != null
          ? (_document?.settings.width.toDouble() ?? 1080)
          : 1080;
      double targetMinY = 0;
      double targetMaxY = activeScene != null
          ? (_document?.settings.height.toDouble() ?? 1080)
          : 1080;

      if (!relativeToCanvas) {
        if (selectedNodes.length <= 1) {
          // Single object relative to selection makes no sense -> align to canvas instead
          relativeToCanvas = true;
        } else {
          // Compute union bounding box of selected nodes
          double uMinX = double.infinity;
          double uMaxX = -double.infinity;
          double uMinY = double.infinity;
          double uMaxY = -double.infinity;

          for (final NodeSnapshot n in selectedNodes) {
            final EngineNodeBounds? b = boundsMap[n.id];
            if (b != null) {
              if (b.aabbX < uMinX) uMinX = b.aabbX;
              if (b.aabbRight > uMaxX) uMaxX = b.aabbRight;
              if (b.aabbY < uMinY) uMinY = b.aabbY;
              if (b.aabbBottom > uMaxY) uMaxY = b.aabbBottom;
            } else {
              if (n.transform.posX < uMinX) uMinX = n.transform.posX;
              if (n.transform.posX + n.transform.width > uMaxX) {
                uMaxX = n.transform.posX + n.transform.width;
              }
              if (n.transform.posY < uMinY) uMinY = n.transform.posY;
              if (n.transform.posY + n.transform.height > uMaxY) {
                uMaxY = n.transform.posY + n.transform.height;
              }
            }
          }

          if (uMinX.isFinite && uMaxX.isFinite) {
            targetMinX = uMinX;
            targetMaxX = uMaxX;
            targetMinY = uMinY;
            targetMaxY = uMaxY;
          }
        }
      }

      final double targetCenterX = (targetMinX + targetMaxX) / 2.0;
      final double targetCenterY = (targetMinY + targetMaxY) / 2.0;

      final List<DocumentOp> ops = <DocumentOp>[];

      for (final NodeSnapshot node in selectedNodes) {
        final EngineNodeBounds? b = boundsMap[node.id];
        double deltaX = 0;
        double deltaY = 0;

        final double currentAabbX = b?.aabbX ?? node.transform.posX;
        final double currentAabbRight =
            b?.aabbRight ?? (node.transform.posX + node.transform.width);
        final double currentCenterX =
            b?.centerX ?? (node.transform.posX + node.transform.width / 2.0);

        final double currentAabbY = b?.aabbY ?? node.transform.posY;
        final double currentAabbBottom =
            b?.aabbBottom ?? (node.transform.posY + node.transform.height);
        final double currentCenterY =
            b?.centerY ?? (node.transform.posY + node.transform.height / 2.0);

        switch (action) {
          case CanvasAlignmentAction.left:
            deltaX = targetMinX - currentAabbX;
          case CanvasAlignmentAction.centerHorizontal:
            deltaX = targetCenterX - currentCenterX;
          case CanvasAlignmentAction.right:
            deltaX = targetMaxX - currentAabbRight;
          case CanvasAlignmentAction.top:
            deltaY = targetMinY - currentAabbY;
          case CanvasAlignmentAction.centerVertical:
            deltaY = targetCenterY - currentCenterY;
          case CanvasAlignmentAction.bottom:
            deltaY = targetMaxY - currentAabbBottom;
        }

        if (deltaX.abs() > 0.001 || deltaY.abs() > 0.001) {
          final TransformSnapshot currentTransform = node.transform;
          final TransformSnapshot newTransform = currentTransform.copyWith(
            posX: currentTransform.posX + deltaX,
            posY: currentTransform.posY + deltaY,
          );
          ops.add(
            DocumentOp.updateTransform(
              sceneId: activeScene!.id,
              nodeId: node.id,
              newTransform: newTransform.toJson(),
              oldTransform: currentTransform.toJson(),
            ),
          );
        }
      }

      if (ops.isEmpty) return true;

      final DocumentOp finalOp = ops.length == 1
          ? ops.first
          : DocumentOp.batch(operations: ops);

      return await executeOp(finalOp);
    } catch (e) {
      _lastError = e.toString();
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  void _onSelectionChanged() {
    notifyListeners();
  }

  @override
  void dispose() {
    selectionModel.removeListener(_onSelectionChanged);
    super.dispose();
  }
}
