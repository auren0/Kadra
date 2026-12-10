import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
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
/// - All mutations and continuous gesture transactions execute sequentially through a
///   single serialized async queue, preventing FFI races, lost final slider values,
///   conflicting cross-panel gestures, and stuck transactions after errors.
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

  int _documentRevision = 0;
  int _createdNodeCounter = 0;
  int _createdSceneCounter = 0;
  String? _activeSceneId;
  bool _isLayersPanelOpen = true;
  bool _isInspectorPanelOpen = true;
  bool _disposed = false;

  // Serialized async operation queue & gesture transaction coordination
  bool _drainingQueue = false;
  final List<Future<void> Function()> _pendingTasks =
      <Future<void> Function()>[];
  final List<Completer<void>> _drainWaiters = <Completer<void>>[];
  int _gestureGeneration = 0;
  String? _activeGestureOwner;
  int? _activeGestureGen;
  bool _rustGestureOpen = false;
  DocumentOp? _pendingGestureOp;
  int? _pendingGestureOpGen;
  bool _gestureFlushScheduled = false;

  /// Monotonically increasing counter incremented whenever document state changes.
  int get documentRevision => _documentRevision;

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

  /// Whether a continuous property gesture transaction is currently active.
  bool get isGestureActive => _activeGestureOwner != null;

  /// Logical owner identifier of the active gesture transaction, if any.
  String? get activeGestureOwner => _activeGestureOwner;

  /// Registered fonts available for typography in this session.
  List<EngineLoadedFont> get availableFonts => _availableFonts;

  /// Whether the left layer stack panel is open.
  bool get isLayersPanelOpen => _isLayersPanelOpen;

  /// Whether the right inspector panel is open.
  bool get isInspectorPanelOpen => _isInspectorPanelOpen;

  /// Ordered list of all scenes / artboard pages in the active document.
  List<SceneSnapshot> get scenes =>
      _document?.scenes ?? const <SceneSnapshot>[];

  /// Active scene / artboard page. Falls back to the first scene for legacy documents
  /// or if the previously active scene was removed.
  SceneSnapshot? get activeScene {
    final DocumentSnapshot? doc = _document;
    if (doc == null || doc.scenes.isEmpty) return null;
    if (_activeSceneId != null) {
      for (final SceneSnapshot s in doc.scenes) {
        if (s.id == _activeSceneId) return s;
      }
    }
    return doc.primaryScene;
  }

  /// Identifier of the active scene, or `null` before document load.
  String? get activeSceneId => activeScene?.id;

  /// Zero-based index of [activeScene] within [scenes], or `-1` if unavailable.
  int get activeSceneIndex {
    final String? id = activeSceneId;
    if (id == null) return -1;
    return scenes.indexWhere((SceneSnapshot s) => s.id == id);
  }

  /// Nodes in the active scene.
  List<NodeSnapshot> get activeNodes =>
      activeScene?.nodes ?? const <NodeSnapshot>[];

  /// Switches the active page without recording an Undo entry or mutating the document.
  void setActiveScene(String sceneId) {
    final DocumentSnapshot? doc = _document;
    if (doc == null) return;
    final bool exists = doc.scenes.any((SceneSnapshot s) => s.id == sceneId);
    if (!exists || _activeSceneId == sceneId) return;

    if (_activeGestureOwner != null) {
      unawaited(cancelGesture(owner: '*'));
    }
    selectionModel.clearSelection();
    _activeSceneId = sceneId;
    _safeNotify();
  }

  /// Computes whether [nodeId] is effectively locked (own lock or any ancestor group locked).
  ///
  /// Uses a cycle-safe ancestor walk over [activeScene]; never serialized to document JSON.
  bool isNodeEffectivelyLocked(String nodeId) {
    final SceneSnapshot? scene = activeScene;
    if (scene == null) return false;
    return scene.isNodeEffectivelyLocked(nodeId);
  }

  /// Returns true when [nodeId] is locked solely via an ancestor group (own `isLocked == false`).
  bool isNodeLockedByAncestor(String nodeId) {
    final SceneSnapshot? scene = activeScene;
    if (scene == null) return false;
    return scene.isNodeLockedByAncestor(nodeId);
  }

  /// Returns true if at least one currently selected node is NOT effectively locked.
  bool get hasUnlockedSelection {
    if (!selectionModel.hasSelection) return false;
    for (final String id in selectionModel.selectedNodeIds) {
      if (!isNodeEffectivelyLocked(id)) {
        return true;
      }
    }
    return false;
  }

  /// Returns true when there is a selection and every selected node is effectively locked.
  bool get isSelectionEffectivelyLocked =>
      selectionModel.hasSelection && !hasUnlockedSelection;

  /// Returns true if at least one selected node (and its subtree if a group)
  /// can be deleted without violating effective lock constraints.
  bool get canDeleteSelection {
    final SceneSnapshot? scene = activeScene;
    if (scene == null || !selectionModel.hasSelection) return false;
    return _collectDeletableNodeIdsBottomUp(scene).isNotEmpty;
  }

  List<String> _collectDeletableNodeIdsBottomUp(SceneSnapshot scene) {
    final Map<String, NodeSnapshot> nodeById = <String, NodeSnapshot>{
      for (final NodeSnapshot n in scene.nodes) n.id: n,
    };
    final Map<String, List<NodeSnapshot>> childrenByParent =
        <String, List<NodeSnapshot>>{};
    for (final NodeSnapshot n in scene.nodes) {
      if (n.parentId != null) {
        (childrenByParent[n.parentId!] ??= <NodeSnapshot>[]).add(n);
      }
    }

    bool collectSubtree(
      String nodeId,
      List<String> out,
      Set<String> subtreeVisited,
    ) {
      if (!subtreeVisited.add(nodeId)) return true;
      if (scene.isNodeEffectivelyLocked(nodeId)) {
        return false;
      }
      final List<NodeSnapshot>? children = childrenByParent[nodeId];
      if (children != null) {
        for (final NodeSnapshot child in children) {
          if (!collectSubtree(child.id, out, subtreeVisited)) {
            return false;
          }
        }
      }
      out.add(nodeId);
      return true;
    }

    final List<String> orderedIds = <String>[];
    final Set<String> seenGlobal = <String>{};

    for (final String selectedId in selectionModel.selectedNodeIds) {
      if (!nodeById.containsKey(selectedId)) continue;
      final List<String> subtreeIds = <String>[];
      final bool unlockedSubtree = collectSubtree(
        selectedId,
        subtreeIds,
        <String>{},
      );
      if (!unlockedSubtree) continue;
      for (final String id in subtreeIds) {
        if (seenGlobal.add(id)) {
          orderedIds.add(id);
        }
      }
    }
    return orderedIds;
  }

  /// Enqueues an async task strictly in FIFO order without cross-zone Future chains.
  Future<T> _enqueue<T>(Future<T> Function() action, {required T fallback}) {
    final Completer<T> completer = Completer<T>();

    Future<void> runTask() async {
      if (_disposed || documentSession.isClosed) {
        if (!completer.isCompleted) completer.complete(fallback);
        return;
      }
      try {
        final T result = await action();
        if (!completer.isCompleted) completer.complete(result);
      } catch (e) {
        _lastError = e.toString();
        _safeNotify();
        if (!completer.isCompleted) completer.complete(fallback);
      }
    }

    _pendingTasks.add(runTask);
    if (!_drainingQueue) {
      unawaited(_drainQueue());
    }
    return completer.future;
  }

  Future<void> _drainQueue() async {
    if (_drainingQueue) return;
    _drainingQueue = true;
    try {
      while (_pendingTasks.isNotEmpty) {
        final Future<void> Function() next = _pendingTasks.removeAt(0);
        await next();
      }
    } finally {
      _drainingQueue = false;
      final List<Completer<void>> waiters = List<Completer<void>>.from(
        _drainWaiters,
      );
      _drainWaiters.clear();
      for (final Completer<void> waiter in waiters) {
        if (!waiter.isCompleted) {
          waiter.complete();
        }
      }
    }
  }

  /// Waits for all queued asynchronous operations and gesture commits to drain.
  Future<void> flushPendingOperations() {
    if (!_drainingQueue && _pendingTasks.isEmpty) {
      return Future<void>.value();
    }
    final Completer<void> waiter = Completer<void>();
    _drainWaiters.add(waiter);
    return waiter.future;
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Initializes the controller and fetches initial document state.
  Future<void> initialize() async {
    await reloadDocument();
    await _loadFonts();
  }

  /// Toggles visibility of the layer tree panel.
  void toggleLayersPanel() {
    setLayersPanelOpen(!_isLayersPanelOpen);
  }

  /// Toggles visibility of the context inspector panel.
  void toggleInspectorPanel() {
    setInspectorPanelOpen(!_isInspectorPanelOpen);
  }

  /// Sets visibility of the layer tree panel.
  ///
  /// Closing the panel while a layer-panel gesture is active cancels that gesture safely.
  void setLayersPanelOpen(bool open) {
    if (_isLayersPanelOpen != open) {
      if (!open &&
          _activeGestureOwner != null &&
          _activeGestureOwner!.startsWith('layers:')) {
        unawaited(cancelGesture(owner: '*'));
      }
      _isLayersPanelOpen = open;
      _safeNotify();
    }
  }

  /// Sets visibility of the context inspector panel.
  ///
  /// Closing the panel while an inspector gesture is active cancels that gesture safely.
  void setInspectorPanelOpen(bool open) {
    if (_isInspectorPanelOpen != open) {
      if (!open &&
          _activeGestureOwner != null &&
          _activeGestureOwner!.startsWith('inspector:')) {
        unawaited(cancelGesture(owner: '*'));
      }
      _isInspectorPanelOpen = open;
      _safeNotify();
    }
  }

  /// Clears error message.
  void clearError() {
    if (_lastError != null) {
      _lastError = null;
      _safeNotify();
    }
  }

  Future<void> _loadFonts() async {
    if (_disposed || renderSession.isClosed) return;
    try {
      final List<EngineLoadedFont> fonts = await renderSession.listFonts();
      if (_disposed) return;
      _availableFonts = fonts;
      _safeNotify();
    } catch (_) {}
  }

  /// Refreshes the list of fonts loaded in [renderSession].
  Future<void> refreshAvailableFonts() => _loadFonts();

  Future<void> _reloadDocumentInternal() async {
    if (_disposed || documentSession.isClosed) return;
    try {
      final String jsonStr = await documentSession.getJson();
      if (_disposed) return;
      final dynamic decoded = jsonDecode(jsonStr);
      if (decoded is Map<String, dynamic>) {
        _document = DocumentSnapshot.fromJson(decoded);
      }

      if (_document != null) {
        final bool hasActive =
            _activeSceneId != null &&
            _document!.scenes.any((SceneSnapshot s) => s.id == _activeSceneId);
        if (!hasActive) {
          _activeSceneId = _document!.primaryScene?.id;
        }
      }

      // Prune invalid selected IDs that no longer exist in the active scene
      if (_document != null && selectionModel.hasSelection) {
        final Set<String> existingIds = activeNodes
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
      _documentRevision++;
    } catch (e) {
      _lastError = e.toString();
    }
    _safeNotify();
  }

  /// Fetches latest JSON snapshot from [documentSession], parses [DocumentSnapshot],
  /// prunes invalid selections, and updates history flags.
  Future<void> reloadDocument() {
    return _enqueue<void>(() => _reloadDocumentInternal(), fallback: null);
  }

  Future<void> _syncRenderSession(String jsonStr) async {
    if (_disposed || renderSession.isClosed) return;
    await renderSession.updateDocument(jsonStr);
  }

  Future<bool> _executeOpInternal(DocumentOp op) async {
    if (_disposed || documentSession.isClosed) return false;
    _isBusy = true;
    _lastError = null;
    _safeNotify();

    try {
      await documentSession.applyDocumentOp(op);
      final String newJson = await documentSession.getJson();
      await _syncRenderSession(newJson);
      await _reloadDocumentInternal();
      return true;
    } catch (e) {
      _lastError = e.toString();
      _safeNotify();
      return false;
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  /// Executes an atomic [DocumentOp], updates render session, and syncs UI.
  Future<bool> executeOp(DocumentOp op) {
    return _enqueue<bool>(() => _executeOpInternal(op), fallback: false);
  }

  /// Undoes the last operation.
  Future<bool> undo() {
    return _enqueue<bool>(() async {
      if (_disposed || documentSession.isClosed) return false;
      if (!await documentSession.canUndo()) return false;
      _isBusy = true;
      _safeNotify();

      try {
        await documentSession.undo();
        final String newJson = await documentSession.getJson();
        await _syncRenderSession(newJson);
        await _reloadDocumentInternal();
        return true;
      } catch (e) {
        _lastError = e.toString();
        return false;
      } finally {
        _isBusy = false;
        _safeNotify();
      }
    }, fallback: false);
  }

  /// Redoes the most recently undone operation.
  Future<bool> redo() {
    return _enqueue<bool>(() async {
      if (_disposed || documentSession.isClosed) return false;
      if (!await documentSession.canRedo()) return false;
      _isBusy = true;
      _safeNotify();

      try {
        await documentSession.redo();
        final String newJson = await documentSession.getJson();
        await _syncRenderSession(newJson);
        await _reloadDocumentInternal();
        return true;
      } catch (e) {
        _lastError = e.toString();
        return false;
      } finally {
        _isBusy = false;
        _safeNotify();
      }
    }, fallback: false);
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

  /// Toggles own lock status of a specific node without altering descendants' own `isLocked`.
  ///
  /// If a continuous gesture is currently active on the document session (e.g. an
  /// interactive drag), it is cancelled safely before applying the lock change so
  /// locking an in-flight target cannot leave a stuck transaction.
  Future<bool> toggleNodeLock(String nodeId) {
    return _enqueue<bool>(() async {
      final NodeSnapshot? node = _document?.findNode(nodeId);
      if (node == null || activeScene == null) return false;

      if (_activeGestureOwner != null ||
          _rustGestureOpen ||
          await documentSession.isGestureActive()) {
        _activeGestureOwner = null;
        _activeGestureGen = null;
        _pendingGestureOp = null;
        _pendingGestureOpGen = null;
        _gestureFlushScheduled = false;
        _gestureGeneration++;
        try {
          if (await documentSession.isGestureActive()) {
            await documentSession.cancelGesture();
          }
        } catch (_) {}
        _rustGestureOpen = false;
      }

      return _executeOpInternal(
        DocumentOp.updateLock(
          sceneId: activeScene!.id,
          nodeId: nodeId,
          isLocked: !node.isLocked,
        ),
      );
    }, fallback: false);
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

  /// Updates opacity of a specific node as an atomic one-shot operation.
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

  /// Reorders a node in the scene's layer list (legacy index-based entrypoint).
  ///
  /// Note: [fromIndex] and [toIndex] refer to indices in `Scene.nodes`.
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

  /// Reorders a node deterministically within its hierarchical sibling scope
  /// (same `parent_id` and `track_id`), validating boundaries and syncing
  /// `z_index` and `GroupNode.children_ids` in Rust.
  Future<bool> reorderNodeInScope(
    String nodeId,
    int toSiblingIndex, {
    bool validateParent = false,
    String? targetParentId,
    bool validateTrack = false,
    String? targetTrackId,
  }) async {
    final SceneSnapshot? scene = activeScene;
    if (scene == null) return false;
    final NodeSnapshot? node = scene.findNode(nodeId);
    if (node == null) return false;

    if (validateParent && node.parentId != targetParentId) {
      return false;
    }
    if (validateTrack && node.trackId != targetTrackId) {
      return false;
    }

    final List<int> siblings = node.parentId != null
        ? scene.orderedChildrenIndices(node.parentId!)
        : scene
              .orderedRootIndices()
              .where((int i) => scene.nodes[i].trackId == node.trackId)
              .toList();

    final int fromSibPos = siblings.indexWhere(
      (int idx) => scene.nodes[idx].id == nodeId,
    );
    if (fromSibPos < 0 ||
        toSiblingIndex < 0 ||
        toSiblingIndex >= siblings.length) {
      return false;
    }
    if (fromSibPos == toSiblingIndex) {
      return false;
    }

    return executeOp(
      DocumentOp.reorderNode(
        sceneId: scene.id,
        nodeId: nodeId,
        fromIndex: siblings[fromSibPos],
        toIndex: siblings[toSiblingIndex],
        toSiblingIndex: toSiblingIndex,
        validateParent: validateParent,
        targetParentId: targetParentId,
        validateTrack: validateTrack,
        targetTrackId: targetTrackId,
      ),
    );
  }

  /// Updates geometric 2D transform of a specific node.
  ///
  /// Rejected if the node (or any ancestor group) is effectively locked.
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
    if (isNodeEffectivelyLocked(nodeId)) return false;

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

  // --------------------------------------------------------------------------
  // Serialized Continuous Property Gesture API
  // --------------------------------------------------------------------------

  /// Starts a continuous property gesture transaction (e.g. slider drag).
  ///
  /// Rejects concurrent conflicting transactions if another panel/control already
  /// owns an active gesture, returning `false`.
  Future<bool> beginPropertyGesture(String label, {String owner = 'default'}) {
    if (_disposed || documentSession.isClosed) {
      return Future<bool>.value(false);
    }
    if (_activeGestureOwner != null) {
      // Do not allow two panels to launch conflicting concurrent transactions
      return Future<bool>.value(false);
    }

    _activeGestureOwner = owner;
    final int gen = ++_gestureGeneration;
    _activeGestureGen = gen;
    _pendingGestureOp = null;
    _pendingGestureOpGen = null;
    _gestureFlushScheduled = false;

    return _enqueue<bool>(() async {
      if (gen != _gestureGeneration || _disposed || documentSession.isClosed) {
        return false;
      }
      try {
        if (await documentSession.isGestureActive()) {
          await documentSession.cancelGesture();
        }
        await documentSession.beginGesture(label);
        if (gen == _gestureGeneration && !_disposed) {
          _rustGestureOpen = true;
          return true;
        }
        // Gesture was cancelled before beginGesture resolved
        await documentSession.cancelGesture();
        _rustGestureOpen = false;
        return false;
      } catch (e) {
        _lastError = e.toString();
        await _recoverGestureAfterError(gen);
        return false;
      }
    }, fallback: false);
  }

  /// Continuous gesture helper for smooth opacity slider dragging.
  Future<bool> beginOpacityGesture(String label, {String owner = 'default'}) =>
      beginPropertyGesture(label, owner: owner);

  Future<void> _scheduleGestureOpUpdate(
    DocumentOp op, {
    required String owner,
  }) {
    if (_disposed ||
        documentSession.isClosed ||
        _activeGestureOwner != owner ||
        _activeGestureGen == null) {
      return Future<void>.value();
    }

    final int gen = _activeGestureGen!;
    _pendingGestureOp = op;
    _pendingGestureOpGen = gen;

    if (_gestureFlushScheduled) {
      return flushPendingOperations();
    }
    _gestureFlushScheduled = true;

    return _enqueue<void>(() async {
      _gestureFlushScheduled = false;
      if (gen != _gestureGeneration ||
          _disposed ||
          documentSession.isClosed ||
          !_rustGestureOpen) {
        if (_pendingGestureOpGen == gen) {
          _pendingGestureOp = null;
          _pendingGestureOpGen = null;
        }
        return;
      }

      final DocumentOp? latestOp = _pendingGestureOpGen == gen
          ? _pendingGestureOp
          : null;
      _pendingGestureOp = null;
      _pendingGestureOpGen = null;
      if (latestOp == null) return;

      try {
        await documentSession.updateGestureOp(latestOp);
        if (gen != _gestureGeneration || _disposed) return;
        final String jsonStr = await documentSession.getJson();
        if (gen != _gestureGeneration || _disposed) return;
        await _syncRenderSession(jsonStr);
        final dynamic decoded = jsonDecode(jsonStr);
        if (decoded is Map<String, dynamic> && gen == _gestureGeneration) {
          _document = DocumentSnapshot.fromJson(decoded);
          _documentRevision++;
        }
        _safeNotify();
      } catch (e) {
        _lastError = e.toString();
        await _recoverGestureAfterError(gen);
      }
    }, fallback: null);
  }

  /// Incremental update during an opacity slider gesture.
  Future<void> updateOpacityGesture(
    String nodeId,
    double opacity, {
    String owner = 'default',
  }) {
    final NodeSnapshot? node = _document?.findNode(nodeId);
    if (node == null || activeScene == null) return Future<void>.value();

    final double clamped = opacity.clamp(0.0, 1.0);
    return _scheduleGestureOpUpdate(
      DocumentOp.updateOpacity(
        sceneId: activeScene!.id,
        nodeId: nodeId,
        newOpacity: clamped,
        oldOpacity: node.opacity,
      ),
      owner: owner,
    );
  }

  /// Incremental update during a shape style slider gesture (corner radius, stroke width, etc.).
  Future<void> updateShapeStyleGesture(
    String nodeId,
    ShapeNodeSnapshot newShape, {
    String owner = 'default',
  }) {
    final NodeSnapshot? node = _document?.findNode(nodeId);
    if (node == null || activeScene == null) return Future<void>.value();

    return _scheduleGestureOpUpdate(
      DocumentOp.updateShapeStyle(
        sceneId: activeScene!.id,
        nodeId: nodeId,
        newShape: newShape.toJson(),
      ),
      owner: owner,
    );
  }

  /// Incremental update during a text style slider gesture (font size, line height, letter spacing).
  Future<void> updateTextStyleGesture(
    String nodeId,
    TextNodeSnapshot newStyle, {
    String owner = 'default',
  }) {
    final NodeSnapshot? node = _document?.findNode(nodeId);
    if (node == null || activeScene == null) return Future<void>.value();

    return _scheduleGestureOpUpdate(
      DocumentOp.updateTextStyle(
        sceneId: activeScene!.id,
        nodeId: nodeId,
        newStyle: newStyle.toJson(),
      ),
      owner: owner,
    );
  }

  /// Commits the active continuous gesture transaction, flushing any final pending
  /// update first so the last value is never lost, and recording at most ONE Undo entry
  /// (or ZERO if there was no net change).
  Future<void> commitGesture({String owner = 'default'}) {
    if (_disposed || documentSession.isClosed) return Future<void>.value();
    if (_activeGestureOwner == null ||
        (owner != '*' && _activeGestureOwner != owner)) {
      return Future<void>.value();
    }

    final int gen = _activeGestureGen!;
    // Release logical ownership synchronously so a fast sequential second gesture
    // can immediately enqueue behind this commit on _opQueue.
    _activeGestureOwner = null;
    _activeGestureGen = null;

    return _enqueue<void>(() async {
      if (_disposed || documentSession.isClosed) return;
      try {
        // Flush any remaining coalesced update for this gesture generation before commit
        if (_pendingGestureOp != null && _pendingGestureOpGen == gen) {
          final DocumentOp finalOp = _pendingGestureOp!;
          _pendingGestureOp = null;
          _pendingGestureOpGen = null;
          _gestureFlushScheduled = false;
          if (_rustGestureOpen) {
            await documentSession.updateGestureOp(finalOp);
          }
        }

        if (_rustGestureOpen) {
          await documentSession.commitGesture();
          _rustGestureOpen = false;
        }
        final String jsonStr = await documentSession.getJson();
        await _syncRenderSession(jsonStr);
        await _reloadDocumentInternal();
      } catch (e) {
        _lastError = e.toString();
        await _recoverGestureAfterError(gen);
      }
    }, fallback: null);
  }

  /// Cancels an in-progress gesture without recording an Undo entry, restoring
  /// initial document state and preventing delayed updates from re-applying.
  Future<void> cancelGesture({String owner = 'default'}) {
    if (_disposed || documentSession.isClosed) return Future<void>.value();
    if (_activeGestureOwner != null &&
        owner != '*' &&
        _activeGestureOwner != owner) {
      return Future<void>.value();
    }

    // Invalidate synchronously so queued updates for this gesture are dropped immediately
    _activeGestureOwner = null;
    _activeGestureGen = null;
    _pendingGestureOp = null;
    _pendingGestureOpGen = null;
    _gestureFlushScheduled = false;
    _gestureGeneration++;

    return _enqueue<void>(() async {
      if (_disposed || documentSession.isClosed) return;
      try {
        if (_rustGestureOpen || await documentSession.isGestureActive()) {
          await documentSession.cancelGesture();
        }
      } catch (e) {
        _lastError = e.toString();
      } finally {
        _rustGestureOpen = false;
      }
      final String jsonStr = await documentSession.getJson();
      await _syncRenderSession(jsonStr);
      await _reloadDocumentInternal();
    }, fallback: null);
  }

  Future<void> _recoverGestureAfterError(int failedGen) async {
    if (_activeGestureGen == failedGen) {
      _activeGestureOwner = null;
      _activeGestureGen = null;
    }
    if (_pendingGestureOpGen == failedGen) {
      _pendingGestureOp = null;
      _pendingGestureOpGen = null;
      _gestureFlushScheduled = false;
    }
    try {
      if (!documentSession.isClosed &&
          (_rustGestureOpen || await documentSession.isGestureActive())) {
        await documentSession.cancelGesture();
      }
    } catch (_) {
    } finally {
      _rustGestureOpen = false;
    }
    await _reloadDocumentInternal();
  }

  /// Aligns selected unlocked nodes either relative to canvas bounds or selection bounding box.
  ///
  /// Uses [EngineNodeBounds] from Rust for true affine geometric precision.
  /// Dispatches an atomic [DocumentOp.batch] so one click = exactly ONE Undo step!
  Future<bool> alignSelection(
    CanvasAlignmentAction action, {
    required bool relativeToCanvas,
  }) {
    return _enqueue<bool>(() async {
      if (activeScene == null || !selectionModel.hasSelection) return false;

      _isBusy = true;
      _safeNotify();

      try {
        final List<EngineNodeBounds> allBounds = await documentSession
            .getNodeBounds(sceneId: activeScene!.id);
        final Map<String, EngineNodeBounds> boundsMap =
            <String, EngineNodeBounds>{
              for (final EngineNodeBounds b in allBounds) b.nodeId: b,
            };

        final List<NodeSnapshot> selectedNodes = activeNodes
            .where(
              (NodeSnapshot n) =>
                  selectionModel.isSelected(n.id) &&
                  !isNodeEffectivelyLocked(n.id),
            )
            .toList();
        if (selectedNodes.isEmpty) return false;

        bool relCanvas = relativeToCanvas;
        double targetMinX = 0;
        double targetMaxX = activeScene != null
            ? (_document?.settings.width.toDouble() ?? 1080)
            : 1080;
        double targetMinY = 0;
        double targetMaxY = activeScene != null
            ? (_document?.settings.height.toDouble() ?? 1080)
            : 1080;

        if (!relCanvas) {
          if (selectedNodes.length <= 1) {
            relCanvas = true;
          } else {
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

        return await _executeOpInternal(finalOp);
      } catch (e) {
        _lastError = e.toString();
        return false;
      } finally {
        _isBusy = false;
        _safeNotify();
      }
    }, fallback: false);
  }

  /// Adds a solid rectangle node at the center of the visible viewport and selects it.
  Future<String?> addRectangle() {
    final double minDim = _referenceCanvasMinDimension();
    final double side = (minDim * 0.24).clamp(120.0, 320.0);
    return _addNodeAtVisibleCenter(
      idPrefix: 'rect',
      baseName: 'Rectangle',
      size: Size(side, side),
      kind: const ShapeNodeSnapshot(
        shapeType: 'rectangle',
        fillType: 'solid',
        fillColor: ColorRgbaSnapshot(r: 79, g: 70, b: 229, a: 255),
        hasStroke: false,
      ),
    );
  }

  /// Adds a solid ellipse node at the center of the visible viewport and selects it.
  Future<String?> addEllipse() {
    final double minDim = _referenceCanvasMinDimension();
    final double side = (minDim * 0.24).clamp(120.0, 320.0);
    return _addNodeAtVisibleCenter(
      idPrefix: 'ellipse',
      baseName: 'Ellipse',
      size: Size(side, side),
      kind: const ShapeNodeSnapshot(
        shapeType: 'ellipse',
        fillType: 'solid',
        fillColor: ColorRgbaSnapshot(r: 14, g: 165, b: 233, a: 255),
        hasStroke: false,
      ),
    );
  }

  /// Adds a styled text node at the center of the visible viewport and selects it.
  Future<String?> addText() {
    final double minDim = _referenceCanvasMinDimension();
    final double width = (minDim * 0.45).clamp(200.0, 480.0);
    final double height = (minDim * 0.14).clamp(64.0, 140.0);
    final double fontSize = (minDim * 0.055).clamp(24.0, 64.0);
    final String fontFamily = _availableFonts.isNotEmpty
        ? _availableFonts.first.family
        : 'Noto Sans';

    return _addNodeAtVisibleCenter(
      idPrefix: 'text',
      baseName: 'Text',
      size: Size(width, height),
      kind: TextNodeSnapshot(
        text: 'New Text',
        fontFamily: fontFamily,
        fontSize: fontSize,
        fontWeight: 700,
        color: const ColorRgbaSnapshot(r: 17, g: 24, b: 39, a: 255),
        alignment: TextAlignmentEnum.center,
        letterSpacing: 0.0,
        lineHeight: 1.2,
      ),
    );
  }

  /// Inserts an image from the content-addressed [AssetRecord] onto the canvas
  /// at the visible viewport center, preserving its natural aspect ratio.
  ///
  /// Registers the asset in `project.assets` and adds the image node in a single
  /// atomic transaction (1 Undo entry).
  Future<String?> addImageFromAsset(
    AssetRecord asset, {
    String? assetStoreRoot,
  }) async {
    if (_activeGestureOwner != null) {
      await cancelGesture(owner: '*');
    }
    return _enqueue<String?>(() async {
      if (_disposed || documentSession.isClosed) return null;
      final DocumentSnapshot? doc = _document;
      final SceneSnapshot? scene = activeScene;
      if (doc == null || scene == null) return null;

      int? naturalWidth;
      int? naturalHeight;
      if (assetStoreRoot != null &&
          assetStoreRoot.isNotEmpty &&
          !renderSession.isClosed) {
        try {
          final ({int width, int height})? dims = await renderSession
              .loadImageFromStore(
                assetStoreRoot: assetStoreRoot,
                assetId: asset.id,
                hash: asset.hash,
                fileExtension: asset.fileExtension,
              );
          if (dims != null && dims.width > 0 && dims.height > 0) {
            naturalWidth = dims.width;
            naturalHeight = dims.height;
          }
        } catch (_) {
          // Missing/corrupt image is non-fatal; renderer displays a clear placeholder.
        }
      }

      final double maxSide = (_referenceCanvasMinDimension() * 0.5).clamp(
        160.0,
        560.0,
      );
      final double srcW = (naturalWidth ?? 400).toDouble();
      final double srcH = (naturalHeight ?? 300).toDouble();
      final double aspect = srcW / srcH;
      final Size nodeSize = aspect >= 1.0
          ? Size(maxSide, maxSide / aspect)
          : Size(maxSide * aspect, maxSide);

      _createdNodeCounter += 1;
      final String nodeId =
          'node-img-${DateTime.now().microsecondsSinceEpoch}-$_createdNodeCounter';

      int nextZIndex = 0;
      for (final NodeSnapshot n in scene.nodes) {
        if (n.parentId == null && n.zIndex >= nextZIndex) {
          nextZIndex = n.zIndex + 1;
        }
      }

      final Offset center = viewportController.visibleCenterInCanvas(
        fallbackCanvasSize: Size(
          doc.settings.width.toDouble(),
          doc.settings.height.toDouble(),
        ),
      );

      final NodeSnapshot node = NodeSnapshot(
        id: nodeId,
        name: asset.name.trim().isEmpty ? 'Image' : asset.name.trim(),
        isVisible: true,
        isLocked: false,
        zIndex: nextZIndex,
        blendMode: BlendModeEnum.normal,
        opacity: 1.0,
        transform: TransformSnapshot(
          posX: center.dx,
          posY: center.dy,
          width: nodeSize.width,
          height: nodeSize.height,
        ),
        kind: ImageNodeSnapshot(assetId: asset.id, fit: MediaFitEnum.contain),
      );

      final Map<String, dynamic> assetEntryJson = <String, dynamic>{
        'id': asset.id,
        'name': asset.name,
        'hash': asset.hash,
        'kind': 'image',
        'file_extension': asset.fileExtension,
        'byte_size': asset.byteSize,
        'metadata': <String, dynamic>{
          'width': naturalWidth,
          'height': naturalHeight,
          'duration': null,
          'mime_type': null,
        },
      };

      final bool ok = await _executeOpInternal(
        DocumentOp.batch(
          operations: <DocumentOp>[
            DocumentOp.registerAsset(asset: assetEntryJson),
            DocumentOp.addNode(
              sceneId: scene.id,
              node: node.toJson(sceneDurationUs: scene.durationUs),
            ),
          ],
        ),
      );
      if (!ok || _disposed) return null;

      selectionModel.selectSingle(nodeId);
      return nodeId;
    }, fallback: null);
  }

  double _referenceCanvasMinDimension() {
    final DocumentSnapshot? doc = _document;
    if (doc == null || doc.settings.width <= 0 || doc.settings.height <= 0) {
      return 1080.0;
    }
    return math.min(
      doc.settings.width.toDouble(),
      doc.settings.height.toDouble(),
    );
  }

  Future<String?> _addNodeAtVisibleCenter({
    required String idPrefix,
    required String baseName,
    required Size size,
    required NodeKindSnapshot kind,
  }) async {
    if (_activeGestureOwner != null) {
      await cancelGesture(owner: '*');
    }
    return _enqueue<String?>(() async {
      if (_disposed || documentSession.isClosed) return null;
      final DocumentSnapshot? doc = _document;
      final SceneSnapshot? scene = activeScene;
      if (doc == null || scene == null) return null;

      _createdNodeCounter += 1;
      final String nodeId =
          'node-$idPrefix-${DateTime.now().microsecondsSinceEpoch}-$_createdNodeCounter';

      int nextZIndex = 0;
      for (final NodeSnapshot n in scene.nodes) {
        if (n.parentId == null && n.zIndex >= nextZIndex) {
          nextZIndex = n.zIndex + 1;
        }
      }

      int sameTypeCount = 1;
      for (final NodeSnapshot n in scene.nodes) {
        if (n.name.startsWith(baseName)) {
          sameTypeCount += 1;
        }
      }

      final Offset center = viewportController.visibleCenterInCanvas(
        fallbackCanvasSize: Size(
          doc.settings.width.toDouble(),
          doc.settings.height.toDouble(),
        ),
      );

      final NodeSnapshot node = NodeSnapshot(
        id: nodeId,
        name: '$baseName $sameTypeCount',
        isVisible: true,
        isLocked: false,
        zIndex: nextZIndex,
        blendMode: BlendModeEnum.normal,
        opacity: 1.0,
        transform: TransformSnapshot(
          posX: center.dx,
          posY: center.dy,
          width: size.width,
          height: size.height,
        ),
        kind: kind,
      );

      final bool ok = await _executeOpInternal(
        DocumentOp.addNode(
          sceneId: scene.id,
          node: node.toJson(sceneDurationUs: scene.durationUs),
        ),
      );
      if (!ok || _disposed) return null;

      selectionModel.selectSingle(nodeId);
      return nodeId;
    }, fallback: null);
  }

  /// Deletes all unlocked selected nodes (and descendants of selected unlocked groups)
  /// as a single atomic Undo entry.
  Future<bool> deleteSelection() async {
    if (_activeGestureOwner != null) {
      await cancelGesture(owner: '*');
    }
    return _enqueue<bool>(() async {
      if (_disposed || documentSession.isClosed) return false;
      final SceneSnapshot? scene = activeScene;
      if (scene == null || !selectionModel.hasSelection) return false;

      final List<String> idsToDelete = _collectDeletableNodeIdsBottomUp(scene);
      if (idsToDelete.isEmpty) return false;

      final Map<String, int> indexById = <String, int>{};
      final Map<String, NodeSnapshot> nodeById = <String, NodeSnapshot>{};
      for (int i = 0; i < scene.nodes.length; i++) {
        final NodeSnapshot n = scene.nodes[i];
        indexById[n.id] = i;
        nodeById[n.id] = n;
      }

      final List<DocumentOp> ops = <DocumentOp>[];
      for (final String id in idsToDelete) {
        final NodeSnapshot? node = nodeById[id];
        final int? idx = indexById[id];
        if (node == null || idx == null) continue;
        ops.add(
          DocumentOp.removeNode(
            sceneId: scene.id,
            nodeId: id,
            index: idx,
            removedNode: node.toJson(sceneDurationUs: scene.durationUs),
          ),
        );
      }

      if (ops.isEmpty) return false;
      final DocumentOp op = ops.length == 1
          ? ops.first
          : DocumentOp.batch(operations: ops);
      return _executeOpInternal(op);
    }, fallback: false);
  }

  /// Adds a new artboard page to the project and activates it (1 Undo step).
  Future<String?> addScene({String? name, int? index}) async {
    if (_activeGestureOwner != null) {
      await cancelGesture(owner: '*');
    }
    return _enqueue<String?>(() async {
      if (_disposed || documentSession.isClosed) return null;
      final DocumentSnapshot? doc = _document;
      if (doc == null) return null;

      _createdSceneCounter += 1;
      String newSceneId =
          'scene-${DateTime.now().microsecondsSinceEpoch}-$_createdSceneCounter';
      while (doc.scenes.any((SceneSnapshot s) => s.id == newSceneId)) {
        _createdSceneCounter += 1;
        newSceneId =
            'scene-${DateTime.now().microsecondsSinceEpoch}-$_createdSceneCounter';
      }

      final String cleanName = (name != null && name.trim().isNotEmpty)
          ? name.trim()
          : 'Page ${doc.scenes.length + 1}';
      final int durationUs = activeScene?.durationUs ?? 5000000;

      final Map<String, dynamic> sceneJson = <String, dynamic>{
        'id': newSceneId,
        'name': cleanName,
        'duration': durationUs > 0 ? durationUs : 5000000,
        'tracks': <dynamic>[],
        'nodes': <dynamic>[],
      };

      final bool ok = await _executeOpInternal(
        DocumentOp.addScene(scene: sceneJson, index: index),
      );
      if (!ok || _disposed) return null;

      selectionModel.clearSelection();
      _activeSceneId = newSceneId;
      _safeNotify();
      return newSceneId;
    }, fallback: null);
  }

  /// Duplicates [sceneId] with fresh unique NodeIds and activates the copy (1 Undo step).
  Future<String?> duplicateScene(
    String sceneId, {
    String? newName,
    int? index,
  }) async {
    if (_activeGestureOwner != null) {
      await cancelGesture(owner: '*');
    }
    return _enqueue<String?>(() async {
      if (_disposed || documentSession.isClosed) return null;
      final DocumentSnapshot? doc = _document;
      if (doc == null) return null;

      _createdSceneCounter += 1;
      String newSceneId =
          'scene-${DateTime.now().microsecondsSinceEpoch}-$_createdSceneCounter';
      while (doc.scenes.any((SceneSnapshot s) => s.id == newSceneId)) {
        _createdSceneCounter += 1;
        newSceneId =
            'scene-${DateTime.now().microsecondsSinceEpoch}-$_createdSceneCounter';
      }

      final bool ok = await _executeOpInternal(
        DocumentOp.duplicateScene(
          sourceSceneId: sceneId,
          newSceneId: newSceneId,
          newName: newName,
          index: index,
        ),
      );
      if (!ok || _disposed) return null;

      selectionModel.clearSelection();
      _activeSceneId = newSceneId;
      _safeNotify();
      return newSceneId;
    }, fallback: null);
  }

  /// Removes [sceneId] from the project (rejected if it is the last remaining scene).
  Future<bool> removeScene(String sceneId) async {
    if (_activeGestureOwner != null) {
      await cancelGesture(owner: '*');
    }
    return _enqueue<bool>(() async {
      if (_disposed || documentSession.isClosed) return false;
      final List<SceneSnapshot> currentScenes = scenes;
      if (currentScenes.length <= 1) return false;

      final int removedIdx = currentScenes.indexWhere(
        (SceneSnapshot s) => s.id == sceneId,
      );
      if (removedIdx < 0) return false;

      String? fallbackSceneId;
      if (_activeSceneId == sceneId) {
        final int nextIdx = removedIdx > 0 ? removedIdx - 1 : 1;
        fallbackSceneId = currentScenes[nextIdx].id;
      }

      final bool ok = await _executeOpInternal(
        DocumentOp.removeScene(sceneId: sceneId),
      );
      if (!ok || _disposed) return false;

      if (fallbackSceneId != null &&
          scenes.any((SceneSnapshot s) => s.id == fallbackSceneId)) {
        selectionModel.clearSelection();
        _activeSceneId = fallbackSceneId;
        _safeNotify();
      }
      return true;
    }, fallback: false);
  }

  /// Reorders [sceneId] to [toIndex] within the project's scene list (1 Undo step).
  Future<bool> reorderScene(String sceneId, int toIndex) async {
    if (_activeGestureOwner != null) {
      await cancelGesture(owner: '*');
    }
    return _enqueue<bool>(() async {
      if (_disposed || documentSession.isClosed) return false;
      final int fromIndex = scenes.indexWhere(
        (SceneSnapshot s) => s.id == sceneId,
      );
      if (fromIndex < 0 || toIndex < 0 || toIndex >= scenes.length) {
        return false;
      }
      if (fromIndex == toIndex) return true;

      return _executeOpInternal(
        DocumentOp.reorderScene(
          sceneId: sceneId,
          fromIndex: fromIndex,
          toIndex: toIndex,
        ),
      );
    }, fallback: false);
  }

  /// Renames [sceneId] to [newName] (1 Undo step).
  Future<bool> renameScene(String sceneId, String newName) async {
    if (_activeGestureOwner != null) {
      await cancelGesture(owner: '*');
    }
    return _enqueue<bool>(() async {
      if (_disposed || documentSession.isClosed) return false;
      final SceneSnapshot? existing = scenes.cast<SceneSnapshot?>().firstWhere(
        (SceneSnapshot? s) => s?.id == sceneId,
        orElse: () => null,
      );
      if (existing == null) return false;
      if (existing.name == newName) return true;

      return _executeOpInternal(
        DocumentOp.renameScene(
          sceneId: sceneId,
          newName: newName,
          oldName: existing.name,
        ),
      );
    }, fallback: false);
  }

  void _onSelectionChanged() {
    if (_activeGestureOwner != null) {
      unawaited(cancelGesture(owner: '*'));
    }
    _safeNotify();
  }

  @override
  void dispose() {
    _disposed = true;
    _gestureGeneration++;
    _activeGestureOwner = null;
    _activeGestureGen = null;
    _pendingGestureOp = null;
    _pendingGestureOpGen = null;
    if (_rustGestureOpen && !documentSession.isClosed) {
      _rustGestureOpen = false;
      unawaited(documentSession.cancelGesture().catchError((Object _) {}));
    }
    selectionModel.removeListener(_onSelectionChanged);
    super.dispose();
  }
}
