import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';

import 'document_op.dart';
import 'document_session.dart';
import 'engine_node_bounds.dart';
import 'frb_generated/api.dart' as frb_api;

/// Native FFI implementation of [EngineDocumentSession] backed by Rust.
final class NativeDocumentSession implements EngineDocumentSession {
  NativeDocumentSession({required this.id, required this.raw});

  @override
  final String id;

  /// Underlying flutter_rust_bridge native document session handle.
  final frb_api.DocumentSession raw;
  bool _isClosed = false;

  @override
  bool get isClosed => _isClosed;

  @override
  Future<String> getJson() async {
    _checkNotClosed();
    return raw.getJson();
  }

  @override
  Future<void> applyOp(String opJson) async {
    _checkNotClosed();
    await raw.applyOp(opJson: opJson);
  }

  @override
  Future<void> applyDocumentOp(DocumentOp op) => applyOp(op.toJsonString());

  @override
  Future<void> undo() async {
    _checkNotClosed();
    await raw.undo();
  }

  @override
  Future<void> redo() async {
    _checkNotClosed();
    await raw.redo();
  }

  @override
  Future<bool> canUndo() async {
    _checkNotClosed();
    return raw.canUndo();
  }

  @override
  Future<bool> canRedo() async {
    _checkNotClosed();
    return raw.canRedo();
  }

  @override
  Future<int> undoCount() async {
    _checkNotClosed();
    return raw.undoCount();
  }

  @override
  Future<int> redoCount() async {
    _checkNotClosed();
    return raw.redoCount();
  }

  @override
  Future<void> clearHistory() async {
    _checkNotClosed();
    await raw.clearHistory();
  }

  @override
  Future<void> beginGesture(String label) async {
    _checkNotClosed();
    await raw.beginGesture(label: label);
  }

  @override
  Future<void> updateGesture(String opJson) async {
    _checkNotClosed();
    await raw.updateGesture(opJson: opJson);
  }

  @override
  Future<void> updateGestureOp(DocumentOp op) =>
      updateGesture(op.toJsonString());

  @override
  Future<bool> commitGesture() async {
    _checkNotClosed();
    return raw.commitGesture();
  }

  @override
  Future<void> cancelGesture() async {
    _checkNotClosed();
    await raw.cancelGesture();
  }

  @override
  Future<bool> isGestureActive() async {
    _checkNotClosed();
    return raw.isGestureActive();
  }

  @override
  Future<String?> hitTest({
    String? sceneId,
    required double x,
    required double y,
    int timestampUs = 0,
  }) async {
    _checkNotClosed();
    final PlatformInt64 timeMicros = PlatformInt64Util.from(timestampUs);
    return raw.hitTest(sceneId: sceneId, x: x, y: y, timeMicros: timeMicros);
  }

  @override
  Future<List<EngineNodeBounds>> getNodeBounds({
    String? sceneId,
    int timestampUs = 0,
  }) async {
    _checkNotClosed();
    final PlatformInt64 timeMicros = PlatformInt64Util.from(timestampUs);
    final List<frb_api.SceneNodeBounds> nativeBounds = await raw
        .getSceneNodeBounds(sceneId: sceneId, timeMicros: timeMicros);

    return nativeBounds
        .map(
          (b) => EngineNodeBounds(
            nodeId: b.nodeId,
            parentId: b.parentId,
            isVisible: b.isVisible,
            isLocked: b.isLocked,
            effectiveLocked: b.effectiveLocked,
            zIndex: b.zIndex,
            aabbX: b.aabbX,
            aabbY: b.aabbY,
            aabbWidth: b.aabbWidth,
            aabbHeight: b.aabbHeight,
            cornerTlX: b.cornerTlX,
            cornerTlY: b.cornerTlY,
            cornerTrX: b.cornerTrX,
            cornerTrY: b.cornerTrY,
            cornerBrX: b.cornerBrX,
            cornerBrY: b.cornerBrY,
            cornerBlX: b.cornerBlX,
            cornerBlY: b.cornerBlY,
            centerX: b.centerX,
            centerY: b.centerY,
            rotationDeg: b.rotationDeg,
          ),
        )
        .toList();
  }

  @override
  Future<void> close() async {
    if (_isClosed) return;
    _isClosed = true;
    await raw.close();
  }

  void _checkNotClosed() {
    if (_isClosed) {
      throw StateError('DocumentSession ($id) has been closed');
    }
  }
}
