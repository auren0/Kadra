import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:kadra_engine/kadra_engine.dart';

import '../canvas_viewport_controller.dart';
import '../gizmos/transform_handle.dart';
import '../selection/canvas_selection_model.dart';
import '../snapping/smart_snapping.dart';

enum _DragMode { none, marquee, move, resize, rotate }

/// High-level interaction controller coordinating selection, marquee dragging,
/// interactive gizmo manipulation (resize / rotate / move), smart snapping,
/// and bidirectional communication with [EngineDocumentSession] and [EngineRenderSession].
///
/// Enforces:
/// - Hierarchical effective lock (`EngineNodeBounds.effectiveLocked`) across
///   hit-testing, marquee selection, gizmos, move, resize, and rotate.
/// - Strict asynchronous ordering (`beginGesture` -> `updateGesture` -> `commitGesture`)
///   via a serialized operation queue with latest-pointer coalescing, cancellation guards,
///   and automatic FFI error recovery.
class CanvasInteractionController extends ChangeNotifier {
  CanvasInteractionController({
    required this.documentSession,
    required this.renderSession,
    required this.viewportController,
    required this.selectionModel,
    this.sceneId,
    this.onFrameRequested,
    this.onDocumentMutated,
  }) {
    selectionModel.addListener(_onSelectionChanged);
    refreshBounds();
  }

  final EngineDocumentSession documentSession;
  final EngineRenderSession renderSession;
  final CanvasViewportController viewportController;
  final CanvasSelectionModel selectionModel;
  String? sceneId;
  final VoidCallback? onFrameRequested;
  final VoidCallback? onDocumentMutated;

  /// Updates the active scene ID without touching Undo/Redo history and refreshes bounds.
  void setSceneId(String? nextSceneId) {
    if (sceneId == nextSceneId) return;
    sceneId = nextSceneId;
    _marqueeBox = null;
    _activeSnapGuides = const <SnapGuideLine>[];
    _hoveredHandle = null;
    if (isTransformGestureActive) {
      unawaited(cancelActiveGesture());
    }
    unawaited(refreshBounds());
  }

  final SmartSnappingComputer snappingComputer = const SmartSnappingComputer();

  List<EngineNodeBounds> _sceneNodeBounds = <EngineNodeBounds>[];
  List<EngineNodeBounds> get sceneNodeBounds => _sceneNodeBounds;

  Rect? _selectionBoundingBox;
  Rect? get selectionBoundingBox => _selectionBoundingBox;

  Rect? _marqueeBox;
  Rect? get marqueeBox => _marqueeBox;

  List<SnapGuideLine> _activeSnapGuides = <SnapGuideLine>[];
  List<SnapGuideLine> get activeSnapGuides => _activeSnapGuides;

  _DragMode _dragMode = _DragMode.none;
  TransformHandle? _activeHandle;
  TransformHandle? _hoveredHandle;

  Offset _startCanvasPoint = Offset.zero;
  Rect? _initialSelectionBox;
  final Map<String, _InitialNodeTransform> _initialTransforms =
      <String, _InitialNodeTransform>{};

  bool isShiftPressed = false;
  bool isAltPressed = false;
  bool isCtrlPressed = false;

  bool _isRendering = false;
  bool _renderPending = false;
  int _renderSeq = 0;
  bool _disposed = false;

  // Serialized async gesture queue & generation tracking
  bool _drainingQueue = false;
  final List<Future<void> Function()> _pendingTasks =
      <Future<void> Function()>[];
  final List<Completer<void>> _drainWaiters = <Completer<void>>[];
  int _gestureGeneration = 0;
  bool _rustGestureOpen = false;
  Offset? _pendingMoveCanvasPt;
  bool _moveFlushScheduled = false;

  /// Returns true if any currently selected visual node is unlocked (`!effectiveLocked`).
  bool get hasUnlockedSelectedNodes {
    if (!selectionModel.hasSelection || _sceneNodeBounds.isEmpty) {
      return false;
    }
    return _sceneNodeBounds.any(
      (EngineNodeBounds b) =>
          selectionModel.isSelected(b.nodeId) && !b.effectiveLocked,
    );
  }

  /// Returns true when there is an active selection whose visual bounds are all effectively locked.
  bool get isSelectionLocked {
    if (!selectionModel.hasSelection) return false;
    final List<EngineNodeBounds> selected = _sceneNodeBounds
        .where((EngineNodeBounds b) => selectionModel.isSelected(b.nodeId))
        .toList();
    if (selected.isEmpty) return false;
    return selected.every((EngineNodeBounds b) => b.effectiveLocked);
  }

  /// Whether a transform gesture (move/resize/rotate) is currently active.
  bool get isTransformGestureActive =>
      _dragMode == _DragMode.move ||
      _dragMode == _DragMode.resize ||
      _dragMode == _DragMode.rotate;

  MouseCursor get currentCursor {
    if (_hoveredHandle != null && !isSelectionLocked) {
      return _hoveredHandle!.cursor;
    }
    if (_dragMode == _DragMode.move) {
      return SystemMouseCursors.move;
    }
    return SystemMouseCursors.basic;
  }

  Future<T?> _enqueue<T>(Future<T> Function() action) {
    final Completer<T?> completer = Completer<T?>();

    Future<void> runTask() async {
      if (_disposed || documentSession.isClosed) {
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      try {
        final T result = await action();
        if (!completer.isCompleted) completer.complete(result);
      } catch (_) {
        if (!completer.isCompleted) completer.complete(null);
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

  /// Waits for all queued gesture operations to finish.
  Future<void> flushPendingGestures() {
    if (!_drainingQueue && _pendingTasks.isEmpty) {
      return Future<void>.value();
    }
    final Completer<void> waiter = Completer<void>();
    _drainWaiters.add(waiter);
    return waiter.future;
  }

  void _onSelectionChanged() {
    _updateSelectionBoundingBox();
    if (isSelectionLocked) {
      _hoveredHandle = null;
    }
    notifyListeners();
  }

  /// Refreshes node bounds from the active document session.
  ///
  /// If a transform gesture is active and any transformed node became effectively
  /// locked (e.g. locked via LayerTreePanel), the active gesture is safely cancelled.
  Future<void> refreshBounds() async {
    if (_disposed || documentSession.isClosed) return;
    try {
      List<EngineNodeBounds> fetched = const <EngineNodeBounds>[];
      if (!renderSession.isClosed) {
        try {
          fetched = await renderSession.getNodeBounds(sceneId: sceneId);
        } catch (_) {}
      }
      if (fetched.isEmpty) {
        fetched = await documentSession.getNodeBounds(sceneId: sceneId);
      }
      _sceneNodeBounds = fetched;
      if (_disposed) return;

      // If an active transform gesture targets a node that is now effectively locked, cancel safely.
      if (isTransformGestureActive && _initialTransforms.isNotEmpty) {
        final Map<String, EngineNodeBounds> byId = <String, EngineNodeBounds>{
          for (final EngineNodeBounds b in _sceneNodeBounds) b.nodeId: b,
        };
        final bool anyLockedNow = _initialTransforms.keys.any((String id) {
          final EngineNodeBounds? b = byId[id];
          return b == null || b.effectiveLocked;
        });
        if (anyLockedNow) {
          await cancelActiveGesture();
          return;
        }
      }

      _updateSelectionBoundingBox();
      if (isSelectionLocked) {
        _hoveredHandle = null;
      }
      if (!_disposed) {
        notifyListeners();
      }
    } catch (_) {}
  }

  void _updateSelectionBoundingBox() {
    if (!selectionModel.hasSelection || _sceneNodeBounds.isEmpty) {
      _selectionBoundingBox = null;
      return;
    }

    final List<EngineNodeBounds> selectedBounds = _sceneNodeBounds
        .where((EngineNodeBounds n) => selectionModel.isSelected(n.nodeId))
        .toList();

    if (selectedBounds.isEmpty) {
      _selectionBoundingBox = null;
      return;
    }

    double minX = selectedBounds.first.aabbX;
    double minY = selectedBounds.first.aabbY;
    double maxX = selectedBounds.first.aabbRight;
    double maxY = selectedBounds.first.aabbBottom;

    for (int i = 1; i < selectedBounds.length; i++) {
      final EngineNodeBounds b = selectedBounds[i];
      if (b.aabbX < minX) minX = b.aabbX;
      if (b.aabbY < minY) minY = b.aabbY;
      if (b.aabbRight > maxX) maxX = b.aabbRight;
      if (b.aabbBottom > maxY) maxY = b.aabbBottom;
    }

    _selectionBoundingBox = Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  /// Hit-tests gizmo handles at a screen location.
  ///
  /// Returns `null` when all selected nodes are effectively locked.
  TransformHandle? hitTestHandle(
    Offset screenPoint, {
    double hitRadius = 12.0,
    double rotateDistance = 24.0,
  }) {
    if (_selectionBoundingBox == null ||
        _selectionBoundingBox!.isEmpty ||
        isSelectionLocked) {
      return null;
    }

    final Rect box = _selectionBoundingBox!;

    // Check rotation handle
    final Offset tcScreen = viewportController.canvasToScreen(box.topCenter);
    final Offset rotScreen = Offset(tcScreen.dx, tcScreen.dy - rotateDistance);
    if ((screenPoint - rotScreen).distance <= hitRadius) {
      return TransformHandle.rotate;
    }

    // Check 8 resize handles
    for (final TransformHandle handle in TransformHandle.values) {
      if (handle == TransformHandle.rotate) continue;
      final Offset posCanvas = handle.getPosition(box);
      final Offset posScreen = viewportController.canvasToScreen(posCanvas);
      if ((screenPoint - posScreen).distance <= hitRadius) {
        return handle;
      }
    }

    return null;
  }

  /// Handles pointer hover events to adjust system mouse cursor.
  void onPointerHover(Offset screenPosition) {
    if (_dragMode != _DragMode.none) return;

    final TransformHandle? handle = hitTestHandle(screenPosition);
    if (_hoveredHandle != handle) {
      _hoveredHandle = handle;
      notifyListeners();
    }
  }

  /// Handles pointer down event starting click selection, marquee, or transform gesture.
  Future<void> onPointerDown(Offset screenPosition) async {
    if (_disposed || documentSession.isClosed) return;

    final Offset canvasPt = viewportController.screenToCanvas(screenPosition);
    _startCanvasPoint = canvasPt;

    // 1. Check if a transform handle was struck (disabled when selection is effectively locked)
    final TransformHandle? handle = hitTestHandle(screenPosition);
    if (handle != null && hasUnlockedSelectedNodes) {
      _activeHandle = handle;
      _initialSelectionBox = _selectionBoundingBox;
      _captureInitialTransforms();
      if (_initialTransforms.isEmpty) {
        _activeHandle = null;
        return;
      }

      final _DragMode targetMode = handle == TransformHandle.rotate
          ? _DragMode.rotate
          : _DragMode.resize;
      final String label = handle == TransformHandle.rotate
          ? 'Rotate Node(s)'
          : 'Resize Node(s)';

      _dragMode = targetMode;
      final int gen = ++_gestureGeneration;
      notifyListeners();

      await _enqueue(() async {
        if (gen != _gestureGeneration ||
            _disposed ||
            documentSession.isClosed) {
          return;
        }
        await _openRustGestureSafe(label, gen);
      });
      return;
    }

    // 2. Check if pointer struck inside existing selection box
    if (_selectionBoundingBox != null &&
        _selectionBoundingBox!.contains(canvasPt)) {
      if (hasUnlockedSelectedNodes) {
        _initialSelectionBox = _selectionBoundingBox;
        _captureInitialTransforms();
        if (_initialTransforms.isNotEmpty) {
          _dragMode = _DragMode.move;
          final int gen = ++_gestureGeneration;
          notifyListeners();

          await _enqueue(() async {
            if (gen != _gestureGeneration ||
                _disposed ||
                documentSession.isClosed) {
              return;
            }
            await _openRustGestureSafe('Move Node(s)', gen);
          });
          return;
        }
      } else {
        // Selected object(s) are effectively locked: never start a move gesture!
        return;
      }
    }

    // 3. Hit-test canvas scene nodes (Rust / Fake hitTest already excludes effectively locked nodes)
    final String? hitNodeId = await documentSession.hitTest(
      sceneId: sceneId,
      x: canvasPt.dx,
      y: canvasPt.dy,
    );
    if (_disposed || documentSession.isClosed) return;

    if (hitNodeId != null) {
      // Double-check effective lock in cached bounds as defense-in-depth
      final bool hitIsLocked = _sceneNodeBounds.any(
        (EngineNodeBounds b) => b.nodeId == hitNodeId && b.effectiveLocked,
      );
      if (hitIsLocked) {
        return;
      }

      if (isShiftPressed) {
        selectionModel.toggleSelection(hitNodeId);
      } else {
        if (!selectionModel.isSelected(hitNodeId)) {
          selectionModel.selectSingle(hitNodeId);
        }
      }
      _updateSelectionBoundingBox();
      _initialSelectionBox = _selectionBoundingBox;
      _captureInitialTransforms();

      if (_initialTransforms.isEmpty) {
        notifyListeners();
        return;
      }

      _dragMode = _DragMode.move;
      final int gen = ++_gestureGeneration;
      notifyListeners();

      await _enqueue(() async {
        if (gen != _gestureGeneration ||
            _disposed ||
            documentSession.isClosed) {
          return;
        }
        await _openRustGestureSafe('Move Node(s)', gen);
      });
      return;
    }

    // 4. Struck empty canvas: start Marquee selection
    if (!isShiftPressed) {
      selectionModel.clearSelection();
      _selectionBoundingBox = null;
    }
    _dragMode = _DragMode.marquee;
    _marqueeBox = Rect.fromPoints(canvasPt, canvasPt);
    notifyListeners();
  }

  Future<void> _openRustGestureSafe(String label, int gen) async {
    try {
      if (await documentSession.isGestureActive()) {
        await documentSession.cancelGesture();
      }
      await documentSession.beginGesture(label);
      if (gen == _gestureGeneration && !_disposed) {
        _rustGestureOpen = true;
      } else {
        // Gesture was cancelled before beginGesture resolved
        await documentSession.cancelGesture();
        _rustGestureOpen = false;
      }
    } catch (_) {
      _rustGestureOpen = false;
      if (gen == _gestureGeneration && !_disposed) {
        _dragMode = _DragMode.none;
        _activeHandle = null;
        _pendingMoveCanvasPt = null;
        notifyListeners();
      }
    }
  }

  /// Handles continuous pointer move updates.
  Future<void> onPointerMove(Offset screenPosition) async {
    if (_disposed || documentSession.isClosed) return;
    if (_dragMode == _DragMode.none) {
      onPointerHover(screenPosition);
      return;
    }

    final Offset currentCanvasPt = viewportController.screenToCanvas(
      screenPosition,
    );

    if (_dragMode == _DragMode.marquee) {
      _updateMarquee(currentCanvasPt);
      return;
    }

    final int gen = _gestureGeneration;
    final _DragMode mode = _dragMode;
    _pendingMoveCanvasPt = currentCanvasPt;

    if (_moveFlushScheduled) {
      return;
    }
    _moveFlushScheduled = true;

    await _enqueue(() async {
      _moveFlushScheduled = false;
      if (gen != _gestureGeneration ||
          _disposed ||
          documentSession.isClosed ||
          !_rustGestureOpen) {
        _pendingMoveCanvasPt = null;
        return;
      }
      final Offset? pt = _pendingMoveCanvasPt;
      _pendingMoveCanvasPt = null;
      if (pt == null) return;
      await _applyTransformUpdate(mode, pt);
    });
  }

  Future<void> _applyTransformUpdate(
    _DragMode mode,
    Offset currentCanvasPt,
  ) async {
    try {
      switch (mode) {
        case _DragMode.move:
          await _updateMove(currentCanvasPt);
        case _DragMode.resize:
          await _updateResize(currentCanvasPt);
        case _DragMode.rotate:
          await _updateRotate(currentCanvasPt);
        case _DragMode.marquee:
        case _DragMode.none:
          break;
      }
    } catch (_) {
      await _recoverFromFfiError();
    }
  }

  void _updateMarquee(Offset currentCanvasPt) {
    _marqueeBox = Rect.fromPoints(_startCanvasPoint, currentCanvasPt);

    final Set<String> matching = <String>{};
    for (final EngineNodeBounds node in _sceneNodeBounds) {
      if (!node.isVisible || node.effectiveLocked) continue;
      if (node.intersectsAabb(
        left: _marqueeBox!.left,
        top: _marqueeBox!.top,
        right: _marqueeBox!.right,
        bottom: _marqueeBox!.bottom,
      )) {
        matching.add(node.nodeId);
      }
    }

    selectionModel.selectMultiple(matching, additive: isShiftPressed);
    _updateSelectionBoundingBox();
    notifyListeners();
  }

  Future<void> _updateMove(Offset currentCanvasPt) async {
    if (_initialSelectionBox == null) return;

    final Offset rawDelta = currentCanvasPt - _startCanvasPoint;

    // Smart snapping against non-selected nodes and canvas edges
    final Rect candidateBox = _initialSelectionBox!.shift(rawDelta);
    final Size canvasSize =
        viewportController.canvasSize ??
        Size(renderSession.width.toDouble(), renderSession.height.toDouble());

    final List<EngineNodeBounds> otherNodes = _sceneNodeBounds
        .where((EngineNodeBounds n) => !selectionModel.isSelected(n.nodeId))
        .toList();

    final SnapResult snapResult = snappingComputer.computeSnap(
      candidateBox: candidateBox,
      scale: viewportController.scale,
      canvasSize: canvasSize,
      otherNodes: otherNodes,
      enabled: !isAltPressed,
    );

    final Offset effectiveDelta = rawDelta + snapResult.snappedDelta;
    _activeSnapGuides = snapResult.activeGuides;

    // Apply incremental transform updates ONLY to unlocked selected nodes
    for (final MapEntry<String, _InitialNodeTransform> entry
        in _initialTransforms.entries) {
      final String nodeId = entry.key;
      final _InitialNodeTransform init = entry.value;

      final double newX = init.x + effectiveDelta.dx;
      final double newY = init.y + effectiveDelta.dy;

      final DocumentOp op = DocumentOp.updateTransform(
        sceneId: sceneId ?? 'scene-page-1',
        nodeId: nodeId,
        newTransform: _buildTransformMap(
          x: newX,
          y: newY,
          width: init.width,
          height: init.height,
          scaleX: init.scaleX,
          scaleY: init.scaleY,
          rotationDeg: init.rotationDeg,
          anchorX: init.anchorX,
          anchorY: init.anchorY,
        ),
        oldTransform: init.toMap(),
      );

      await documentSession.updateGestureOp(op);
    }

    _selectionBoundingBox = _initialSelectionBox!.shift(effectiveDelta);
    _scheduleRender();
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> _updateResize(Offset currentCanvasPt) async {
    if (_initialSelectionBox == null || _activeHandle == null) return;

    final Rect initBox = _initialSelectionBox!;
    final Offset delta = currentCanvasPt - _startCanvasPoint;

    double newLeft = initBox.left;
    double newTop = initBox.top;
    double newRight = initBox.right;
    double newBottom = initBox.bottom;

    switch (_activeHandle!) {
      case TransformHandle.topLeft:
        newLeft += delta.dx;
        newTop += delta.dy;
      case TransformHandle.topCenter:
        newTop += delta.dy;
      case TransformHandle.topRight:
        newRight += delta.dx;
        newTop += delta.dy;
      case TransformHandle.centerRight:
        newRight += delta.dx;
      case TransformHandle.bottomRight:
        newRight += delta.dx;
        newBottom += delta.dy;
      case TransformHandle.bottomCenter:
        newBottom += delta.dy;
      case TransformHandle.bottomLeft:
        newLeft += delta.dx;
        newBottom += delta.dy;
      case TransformHandle.centerLeft:
        newLeft += delta.dx;
      case TransformHandle.rotate:
        return;
    }

    // Enforce minimum dimension
    if (newRight - newLeft < 10.0) {
      if (_activeHandle!.isCorner ||
          _activeHandle == TransformHandle.centerLeft ||
          _activeHandle == TransformHandle.topLeft ||
          _activeHandle == TransformHandle.bottomLeft) {
        newLeft = newRight - 10.0;
      } else {
        newRight = newLeft + 10.0;
      }
    }
    if (newBottom - newTop < 10.0) {
      if (_activeHandle!.isCorner ||
          _activeHandle == TransformHandle.topCenter ||
          _activeHandle == TransformHandle.topLeft ||
          _activeHandle == TransformHandle.topRight) {
        newTop = newBottom - 10.0;
      } else {
        newBottom = newTop + 10.0;
      }
    }

    double newWidth = newRight - newLeft;
    double newHeight = newBottom - newTop;

    if (isShiftPressed && initBox.width > 0 && initBox.height > 0) {
      final double aspect = initBox.width / initBox.height;
      if (newWidth / newHeight > aspect) {
        newWidth = newHeight * aspect;
      } else {
        newHeight = newWidth / aspect;
      }
    }

    final double scaleX = newWidth / math.max(1.0, initBox.width);
    final double scaleY = newHeight / math.max(1.0, initBox.height);

    for (final MapEntry<String, _InitialNodeTransform> entry
        in _initialTransforms.entries) {
      final String nodeId = entry.key;
      final _InitialNodeTransform init = entry.value;

      final double relX = (init.x - initBox.left) * scaleX;
      final double relY = (init.y - initBox.top) * scaleY;

      final double nodeWidth = math.max(10.0, init.width * scaleX);
      final double nodeHeight = math.max(10.0, init.height * scaleY);

      final DocumentOp op = DocumentOp.updateTransform(
        sceneId: sceneId ?? 'scene-page-1',
        nodeId: nodeId,
        newTransform: _buildTransformMap(
          x: newLeft + relX,
          y: newTop + relY,
          width: nodeWidth,
          height: nodeHeight,
          scaleX: init.scaleX,
          scaleY: init.scaleY,
          rotationDeg: init.rotationDeg,
          anchorX: init.anchorX,
          anchorY: init.anchorY,
        ),
        oldTransform: init.toMap(),
      );

      await documentSession.updateGestureOp(op);
    }

    _selectionBoundingBox = Rect.fromLTWH(newLeft, newTop, newWidth, newHeight);
    _scheduleRender();
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> _updateRotate(Offset currentCanvasPt) async {
    if (_initialSelectionBox == null) return;

    final Offset center = _initialSelectionBox!.center;
    final Offset startVec = _startCanvasPoint - center;
    final Offset currentVec = currentCanvasPt - center;

    final double startAngle = math.atan2(startVec.dy, startVec.dx);
    final double currentAngle = math.atan2(currentVec.dy, currentVec.dx);
    double deltaAngleDeg = (currentAngle - startAngle) * 180.0 / math.pi;

    if (isShiftPressed) {
      deltaAngleDeg = (deltaAngleDeg / 15.0).round() * 15.0;
    }

    for (final MapEntry<String, _InitialNodeTransform> entry
        in _initialTransforms.entries) {
      final String nodeId = entry.key;
      final _InitialNodeTransform init = entry.value;

      double newRot = (init.rotationDeg + deltaAngleDeg) % 360.0;
      if (newRot > 180.0) newRot -= 360.0;
      if (newRot < -180.0) newRot += 360.0;

      final DocumentOp op = DocumentOp.updateTransform(
        sceneId: sceneId ?? 'scene-page-1',
        nodeId: nodeId,
        newTransform: _buildTransformMap(
          x: init.x,
          y: init.y,
          width: init.width,
          height: init.height,
          scaleX: init.scaleX,
          scaleY: init.scaleY,
          rotationDeg: newRot,
          anchorX: init.anchorX,
          anchorY: init.anchorY,
        ),
        oldTransform: init.toMap(),
      );

      await documentSession.updateGestureOp(op);
    }

    _scheduleRender();
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Handles pointer up event committing the active gesture into a single undo step.
  Future<void> onPointerUp(Offset screenPosition) async {
    if (_dragMode == _DragMode.none) return;

    final _DragMode mode = _dragMode;
    final int gen = _gestureGeneration;
    _dragMode = _DragMode.none;
    _activeHandle = null;
    _marqueeBox = null;
    _activeSnapGuides = const <SnapGuideLine>[];

    if (mode == _DragMode.move ||
        mode == _DragMode.resize ||
        mode == _DragMode.rotate) {
      await _enqueue(() async {
        if (gen != _gestureGeneration ||
            _disposed ||
            documentSession.isClosed) {
          return;
        }
        try {
          // Ensure final coalesced pointer position is applied before commit
          final Offset? pendingPt = _pendingMoveCanvasPt;
          _pendingMoveCanvasPt = null;
          _moveFlushScheduled = false;
          if (pendingPt != null && _rustGestureOpen) {
            await _applyTransformUpdate(mode, pendingPt);
          }

          if (_rustGestureOpen) {
            await documentSession.commitGesture();
            _rustGestureOpen = false;
          }
          await refreshBounds();
          _scheduleRender();
          onDocumentMutated?.call();
        } catch (_) {
          await _recoverFromFfiError();
        }
      });
    }

    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Cancels active continuous gesture restoring initial entity states (e.g. on Escape
  /// or when a selected node becomes locked).
  Future<void> cancelActiveGesture() async {
    final bool wasTransform = isTransformGestureActive || _rustGestureOpen;
    _dragMode = _DragMode.none;
    _activeHandle = null;
    _marqueeBox = null;
    _activeSnapGuides = const <SnapGuideLine>[];
    _pendingMoveCanvasPt = null;
    _moveFlushScheduled = false;
    // Invalidate all in-flight updates for the cancelled gesture synchronously
    _gestureGeneration++;

    if (!wasTransform) {
      if (!_disposed) notifyListeners();
      return;
    }

    await _enqueue(() async {
      if (_disposed || documentSession.isClosed) return;
      try {
        if (_rustGestureOpen || await documentSession.isGestureActive()) {
          await documentSession.cancelGesture();
        }
      } catch (_) {
      } finally {
        _rustGestureOpen = false;
      }
      await refreshBounds();
      _scheduleRender();
      onDocumentMutated?.call();
    });

    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> _recoverFromFfiError() async {
    _dragMode = _DragMode.none;
    _activeHandle = null;
    _pendingMoveCanvasPt = null;
    _moveFlushScheduled = false;
    _gestureGeneration++;
    try {
      if (!documentSession.isClosed &&
          (_rustGestureOpen || await documentSession.isGestureActive())) {
        await documentSession.cancelGesture();
      }
    } catch (_) {
    } finally {
      _rustGestureOpen = false;
    }
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _captureInitialTransforms() {
    _initialTransforms.clear();
    for (final EngineNodeBounds b in _sceneNodeBounds) {
      if (selectionModel.isSelected(b.nodeId) && !b.effectiveLocked) {
        _initialTransforms[b.nodeId] = _InitialNodeTransform(
          x: b.aabbX,
          y: b.aabbY,
          width: b.aabbWidth,
          height: b.aabbHeight,
          scaleX: 1.0,
          scaleY: 1.0,
          rotationDeg: b.rotationDeg,
          anchorX: 0.5,
          anchorY: 0.5,
        );
      }
    }
  }

  void _scheduleRender() {
    if (_disposed || documentSession.isClosed || renderSession.isClosed) {
      return;
    }
    if (_isRendering) {
      _renderPending = true;
      return;
    }
    _isRendering = true;
    _doRender();
  }

  Future<void> _doRender() async {
    final int seq = ++_renderSeq;
    try {
      if (_disposed || documentSession.isClosed || renderSession.isClosed) {
        return;
      }
      final String json = await documentSession.getJson();
      if (_disposed || seq != _renderSeq || renderSession.isClosed) {
        return;
      }
      await renderSession.updateDocument(json);
      if (_disposed || seq != _renderSeq) {
        return;
      }
      onFrameRequested?.call();
    } catch (_) {
    } finally {
      _isRendering = false;
      if (_renderPending && !_disposed) {
        _renderPending = false;
        _scheduleRender();
      }
    }
  }

  Map<String, dynamic> _buildTransformMap({
    required double x,
    required double y,
    required double width,
    required double height,
    required double scaleX,
    required double scaleY,
    required double rotationDeg,
    required double anchorX,
    required double anchorY,
  }) {
    return <String, dynamic>{
      'position': <String, dynamic>{
        'type': 'static',
        'value': <String, dynamic>{'x': x, 'y': y},
      },
      'size': <String, dynamic>{'width': width, 'height': height},
      'scale': <String, dynamic>{
        'type': 'static',
        'value': <String, dynamic>{'x': scaleX, 'y': scaleY},
      },
      'rotation_deg': <String, dynamic>{'type': 'static', 'value': rotationDeg},
      'anchor': <String, dynamic>{'x': anchorX, 'y': anchorY},
    };
  }

  @override
  void dispose() {
    _disposed = true;
    _gestureGeneration++;
    _pendingMoveCanvasPt = null;
    if (_rustGestureOpen && !documentSession.isClosed) {
      _rustGestureOpen = false;
      unawaited(documentSession.cancelGesture().catchError((Object _) {}));
    }
    selectionModel.removeListener(_onSelectionChanged);
    super.dispose();
  }
}

class _InitialNodeTransform {
  const _InitialNodeTransform({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.scaleX,
    required this.scaleY,
    required this.rotationDeg,
    required this.anchorX,
    required this.anchorY,
  });

  final double x;
  final double y;
  final double width;
  final double height;
  final double scaleX;
  final double scaleY;
  final double rotationDeg;
  final double anchorX;
  final double anchorY;

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'position': <String, dynamic>{
        'type': 'static',
        'value': <String, dynamic>{'x': x, 'y': y},
      },
      'size': <String, dynamic>{'width': width, 'height': height},
      'scale': <String, dynamic>{
        'type': 'static',
        'value': <String, dynamic>{'x': scaleX, 'y': scaleY},
      },
      'rotation_deg': <String, dynamic>{'type': 'static', 'value': rotationDeg},
      'anchor': <String, dynamic>{'x': anchorX, 'y': anchorY},
    };
  }
}
