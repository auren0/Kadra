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
class CanvasInteractionController extends ChangeNotifier {
  CanvasInteractionController({
    required this.documentSession,
    required this.renderSession,
    required this.viewportController,
    required this.selectionModel,
    this.sceneId,
    this.onFrameRequested,
  }) {
    selectionModel.addListener(_onSelectionChanged);
    refreshBounds();
  }

  final EngineDocumentSession documentSession;
  final EngineRenderSession renderSession;
  final CanvasViewportController viewportController;
  final CanvasSelectionModel selectionModel;
  final String? sceneId;
  final VoidCallback? onFrameRequested;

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
  bool _disposed = false;

  MouseCursor get currentCursor {
    if (_hoveredHandle != null) {
      return _hoveredHandle!.cursor;
    }
    if (_dragMode == _DragMode.move) {
      return SystemMouseCursors.move;
    }
    return SystemMouseCursors.basic;
  }

  void _onSelectionChanged() {
    _updateSelectionBoundingBox();
    notifyListeners();
  }

  /// Refreshes node bounds from the active document session.
  Future<void> refreshBounds() async {
    if (_disposed) return;
    try {
      _sceneNodeBounds = await documentSession.getNodeBounds(sceneId: sceneId);
      _updateSelectionBoundingBox();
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
        .where((n) => selectionModel.isSelected(n.nodeId))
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
  TransformHandle? hitTestHandle(
    Offset screenPoint, {
    double hitRadius = 12.0,
    double rotateDistance = 24.0,
  }) {
    if (_selectionBoundingBox == null || _selectionBoundingBox!.isEmpty) {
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
    final Offset canvasPt = viewportController.screenToCanvas(screenPosition);
    _startCanvasPoint = canvasPt;

    // 1. Check if a transform handle was struck
    final TransformHandle? handle = hitTestHandle(screenPosition);
    if (handle != null) {
      _activeHandle = handle;
      _initialSelectionBox = _selectionBoundingBox;
      await _captureInitialTransforms();

      if (handle == TransformHandle.rotate) {
        _dragMode = _DragMode.rotate;
        await documentSession.beginGesture('Rotate Node(s)');
      } else {
        _dragMode = _DragMode.resize;
        await documentSession.beginGesture('Resize Node(s)');
      }
      notifyListeners();
      return;
    }

    // 2. Check if pointer struck inside existing selection box
    if (_selectionBoundingBox != null &&
        _selectionBoundingBox!.contains(canvasPt)) {
      _dragMode = _DragMode.move;
      _initialSelectionBox = _selectionBoundingBox;
      await _captureInitialTransforms();
      await documentSession.beginGesture('Move Node(s)');
      notifyListeners();
      return;
    }

    // 3. Hit-test canvas scene nodes
    final String? hitNodeId = await documentSession.hitTest(
      sceneId: sceneId,
      x: canvasPt.dx,
      y: canvasPt.dy,
    );

    if (hitNodeId != null) {
      if (isShiftPressed) {
        selectionModel.toggleSelection(hitNodeId);
      } else {
        if (!selectionModel.isSelected(hitNodeId)) {
          selectionModel.selectSingle(hitNodeId);
        }
      }
      _updateSelectionBoundingBox();
      _initialSelectionBox = _selectionBoundingBox;
      await _captureInitialTransforms();

      _dragMode = _DragMode.move;
      await documentSession.beginGesture('Move Node(s)');
      notifyListeners();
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

  /// Handles continuous pointer move updates.
  Future<void> onPointerMove(Offset screenPosition) async {
    if (_dragMode == _DragMode.none) {
      onPointerHover(screenPosition);
      return;
    }

    final Offset currentCanvasPt = viewportController.screenToCanvas(
      screenPosition,
    );

    switch (_dragMode) {
      case _DragMode.marquee:
        _updateMarquee(currentCanvasPt);
        break;

      case _DragMode.move:
        await _updateMove(currentCanvasPt);
        break;

      case _DragMode.resize:
        await _updateResize(currentCanvasPt);
        break;

      case _DragMode.rotate:
        await _updateRotate(currentCanvasPt);
        break;

      case _DragMode.none:
        break;
    }
  }

  void _updateMarquee(Offset currentCanvasPt) {
    _marqueeBox = Rect.fromPoints(_startCanvasPoint, currentCanvasPt);

    final Set<String> matching = <String>{};
    for (final EngineNodeBounds node in _sceneNodeBounds) {
      if (!node.isVisible || node.isLocked) continue;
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
        .where((n) => !selectionModel.isSelected(n.nodeId))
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

    // Apply incremental transform updates to all selected nodes
    for (final String nodeId in selectionModel.selectedNodeIds) {
      final _InitialNodeTransform? init = _initialTransforms[nodeId];
      if (init == null) continue;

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
    notifyListeners();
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
        break;
      case TransformHandle.topCenter:
        newTop += delta.dy;
        break;
      case TransformHandle.topRight:
        newRight += delta.dx;
        newTop += delta.dy;
        break;
      case TransformHandle.centerRight:
        newRight += delta.dx;
        break;
      case TransformHandle.bottomRight:
        newRight += delta.dx;
        newBottom += delta.dy;
        break;
      case TransformHandle.bottomCenter:
        newBottom += delta.dy;
        break;
      case TransformHandle.bottomLeft:
        newLeft += delta.dx;
        newBottom += delta.dy;
        break;
      case TransformHandle.centerLeft:
        newLeft += delta.dx;
        break;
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

    for (final String nodeId in selectionModel.selectedNodeIds) {
      final _InitialNodeTransform? init = _initialTransforms[nodeId];
      if (init == null) continue;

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
    notifyListeners();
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
      // Snap rotation to 15-degree increments when Shift is held
      deltaAngleDeg = (deltaAngleDeg / 15.0).round() * 15.0;
    }

    for (final String nodeId in selectionModel.selectedNodeIds) {
      final _InitialNodeTransform? init = _initialTransforms[nodeId];
      if (init == null) continue;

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
    notifyListeners();
  }

  /// Handles pointer up event committing the active gesture into a single undo step.
  Future<void> onPointerUp(Offset screenPosition) async {
    if (_dragMode == _DragMode.none) return;

    final _DragMode mode = _dragMode;
    _dragMode = _DragMode.none;
    _activeHandle = null;
    _marqueeBox = null;
    _activeSnapGuides = const <SnapGuideLine>[];

    if (mode == _DragMode.move ||
        mode == _DragMode.resize ||
        mode == _DragMode.rotate) {
      await documentSession.commitGesture();
      await refreshBounds();
      _scheduleRender();
    }

    notifyListeners();
  }

  /// Cancels active continuous gesture restoring initial entity states (e.g. on Escape).
  Future<void> cancelActiveGesture() async {
    if (_dragMode == _DragMode.move ||
        _dragMode == _DragMode.resize ||
        _dragMode == _DragMode.rotate) {
      _dragMode = _DragMode.none;
      _activeHandle = null;
      _marqueeBox = null;
      _activeSnapGuides = const <SnapGuideLine>[];

      await documentSession.cancelGesture();
      await refreshBounds();
      _scheduleRender();
      notifyListeners();
    }
  }

  Future<void> _captureInitialTransforms() async {
    _initialTransforms.clear();
    for (final EngineNodeBounds b in _sceneNodeBounds) {
      if (selectionModel.isSelected(b.nodeId)) {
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
    if (_isRendering) {
      _renderPending = true;
      return;
    }
    _isRendering = true;
    _doRender();
  }

  Future<void> _doRender() async {
    try {
      final String json = await documentSession.getJson();
      await renderSession.updateDocument(json);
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
