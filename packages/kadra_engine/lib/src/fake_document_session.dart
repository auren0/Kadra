import 'dart:convert';

import 'document_op.dart';
import 'document_session.dart';
import 'engine_node_bounds.dart';

/// Pure-Dart implementation of [EngineDocumentSession] used for tests and mock environments.
final class FakeDocumentSession implements EngineDocumentSession {
  FakeDocumentSession({required this.id, required String initialJson})
    : _currentJson = initialJson;

  @override
  final String id;

  String _currentJson;
  final List<String> _undoStack = <String>[];
  final List<String> _redoStack = <String>[];
  bool _isClosed = false;
  bool _gestureActive = false;
  String? _preGestureJson;

  @override
  bool get isClosed => _isClosed;

  @override
  Future<String> getJson() async {
    _checkNotClosed();
    return _currentJson;
  }

  @override
  Future<void> applyOp(String opJson) async {
    _checkNotClosed();
    if (_gestureActive) {
      throw StateError('Cannot apply operation while a gesture is in progress');
    }

    final dynamic decoded = jsonDecode(opJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'Invalid operation payload: expected JSON map',
      );
    }

    // Save previous state to undo stack
    _undoStack.add(_currentJson);
    _redoStack.clear();

    // Perform mutation simulation
    final Map<String, dynamic> doc =
        jsonDecode(_currentJson) as Map<String, dynamic>;
    _mutateDocument(doc, decoded);
    _currentJson = jsonEncode(doc);
  }

  void _mutateDocument(Map<String, dynamic> doc, Map<String, dynamic> op) {
    final String? type = op['type'] as String?;
    if (type == 'batch') {
      final List<dynamic>? ops = op['operations'] as List<dynamic>?;
      if (ops != null) {
        for (final dynamic subOp in ops) {
          if (subOp is Map<String, dynamic>) {
            _mutateDocument(doc, subOp);
          }
        }
      }
      return;
    }

    final List<dynamic>? scenes = doc['scenes'] as List<dynamic>?;
    if (scenes == null || scenes.isEmpty) return;

    if (type == 'rename_scene') {
      final String? newName = op['new_name'] as String?;
      (scenes[0] as Map<String, dynamic>)['name'] = newName;
      return;
    }

    final String? targetSceneId = op['scene_id'] as String?;
    Map<String, dynamic>? scene;
    for (final dynamic s in scenes) {
      if (s is Map<String, dynamic> &&
          (targetSceneId == null || s['id'] == targetSceneId)) {
        scene = s;
        break;
      }
    }
    scene ??= scenes[0] as Map<String, dynamic>;
    final List<dynamic> nodes =
        (scene['nodes'] as List<dynamic>?) ?? <dynamic>[];

    if (type == 'add_node') {
      final dynamic node = op['node'];
      final int? index = op['index'] as int?;
      if (index != null && index >= 0 && index <= nodes.length) {
        nodes.insert(index, node);
      } else {
        nodes.add(node);
      }
      return;
    }

    final String? targetNodeId = op['node_id'] as String?;
    if (type == 'remove_node') {
      nodes.removeWhere(
        (dynamic n) => n is Map<String, dynamic> && n['id'] == targetNodeId,
      );
      return;
    }

    if (type == 'reorder_node') {
      final int from = op['from_index'] as int? ?? 0;
      final int to = op['to_index'] as int? ?? 0;
      if (from >= 0 && from < nodes.length && to >= 0 && to < nodes.length) {
        final dynamic item = nodes.removeAt(from);
        nodes.insert(to, item);
      }
      return;
    }

    // Locate target node
    Map<String, dynamic>? targetNode;
    for (final dynamic n in nodes) {
      if (n is Map<String, dynamic> && n['id'] == targetNodeId) {
        targetNode = n;
        break;
      }
    }
    if (targetNode == null) return;

    switch (type) {
      case 'update_visibility':
        targetNode['is_visible'] = op['is_visible'];
      case 'update_lock':
        targetNode['is_locked'] = op['is_locked'];
      case 'update_blend_mode':
        targetNode['blend_mode'] = op['blend_mode'];
      case 'update_node_name':
        targetNode['name'] = op['new_name'];
      case 'update_opacity':
        final dynamic newOp = op['new_opacity'];
        double val = 1.0;
        if (newOp is Map<String, dynamic>) {
          val = (newOp['value'] as num?)?.toDouble() ?? 1.0;
        } else if (newOp is num) {
          val = newOp.toDouble();
        }
        targetNode['opacity'] = <String, dynamic>{
          'type': 'static',
          'value': val,
        };
      case 'update_transform':
        targetNode['transform'] = op['new_transform'];
      case 'update_shape_style':
        final Map<String, dynamic>? kind =
            targetNode['kind'] as Map<String, dynamic>?;
        if (kind != null) {
          kind['data'] = op['new_shape'];
        }
      case 'update_text_style':
        final Map<String, dynamic>? kind =
            targetNode['kind'] as Map<String, dynamic>?;
        if (kind != null) {
          kind['data'] = op['new_style'];
        }
      case 'update_text':
        final Map<String, dynamic>? kind =
            targetNode['kind'] as Map<String, dynamic>?;
        if (kind != null && kind['data'] is Map<String, dynamic>) {
          (kind['data'] as Map<String, dynamic>)['text'] = op['new_text'];
        }
      case 'update_media_fit':
        final Map<String, dynamic>? kind =
            targetNode['kind'] as Map<String, dynamic>?;
        if (kind != null && kind['data'] is Map<String, dynamic>) {
          (kind['data'] as Map<String, dynamic>)['fit'] = op['new_fit'];
        }
    }
  }

  @override
  Future<void> applyDocumentOp(DocumentOp op) => applyOp(op.toJsonString());

  @override
  Future<void> undo() async {
    _checkNotClosed();
    if (_gestureActive) {
      throw StateError('Cannot undo while a gesture is in progress');
    }
    if (_undoStack.isEmpty) {
      throw StateError('Nothing to undo');
    }

    final String previous = _undoStack.removeLast();
    _redoStack.add(_currentJson);
    _currentJson = previous;
  }

  @override
  Future<void> redo() async {
    _checkNotClosed();
    if (_gestureActive) {
      throw StateError('Cannot redo while a gesture is in progress');
    }
    if (_redoStack.isEmpty) {
      throw StateError('Nothing to redo');
    }

    final String next = _redoStack.removeLast();
    _undoStack.add(_currentJson);
    _currentJson = next;
  }

  @override
  Future<bool> canUndo() async {
    _checkNotClosed();
    return _undoStack.isNotEmpty;
  }

  @override
  Future<bool> canRedo() async {
    _checkNotClosed();
    return _redoStack.isNotEmpty;
  }

  @override
  Future<int> undoCount() async {
    _checkNotClosed();
    return _undoStack.length;
  }

  @override
  Future<int> redoCount() async {
    _checkNotClosed();
    return _redoStack.length;
  }

  @override
  Future<void> clearHistory() async {
    _checkNotClosed();
    if (_gestureActive) {
      throw StateError('Cannot clear history during an active gesture');
    }
    _undoStack.clear();
    _redoStack.clear();
  }

  @override
  Future<void> beginGesture(String label) async {
    _checkNotClosed();
    if (_gestureActive) {
      throw StateError('A gesture is already in progress');
    }
    _gestureActive = true;
    _preGestureJson = _currentJson;
  }

  @override
  Future<void> updateGesture(String opJson) async {
    _checkNotClosed();
    if (!_gestureActive) {
      throw StateError('No active gesture in progress');
    }
    // Update preview state without adding to undo stack
    final dynamic decoded = jsonDecode(opJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid gesture op JSON');
    }
    final Map<String, dynamic> doc =
        jsonDecode(_currentJson) as Map<String, dynamic>;
    _mutateDocument(doc, decoded);
    _currentJson = jsonEncode(doc);
  }

  @override
  Future<void> updateGestureOp(DocumentOp op) =>
      updateGesture(op.toJsonString());

  @override
  Future<bool> commitGesture() async {
    _checkNotClosed();
    if (!_gestureActive) {
      throw StateError('No active gesture in progress');
    }
    _gestureActive = false;
    if (_preGestureJson != null) {
      _undoStack.add(_preGestureJson!);
      _redoStack.clear();
      _preGestureJson = null;
      return true;
    }
    return false;
  }

  @override
  Future<void> cancelGesture() async {
    _checkNotClosed();
    if (!_gestureActive) {
      throw StateError('No active gesture in progress');
    }
    _gestureActive = false;
    if (_preGestureJson != null) {
      _currentJson = _preGestureJson!;
      _preGestureJson = null;
    }
  }

  @override
  Future<bool> isGestureActive() async {
    _checkNotClosed();
    return _gestureActive;
  }

  @override
  Future<String?> hitTest({
    String? sceneId,
    required double x,
    required double y,
    int timestampUs = 0,
  }) async {
    _checkNotClosed();
    final List<EngineNodeBounds> bounds = await getNodeBounds(
      sceneId: sceneId,
      timestampUs: timestampUs,
    );
    for (final EngineNodeBounds b in bounds.reversed) {
      if (!b.isVisible || b.isLocked) continue;
      if (x >= b.aabbX &&
          x <= b.aabbRight &&
          y >= b.aabbY &&
          y <= b.aabbBottom) {
        return b.nodeId;
      }
    }
    return null;
  }

  @override
  Future<List<EngineNodeBounds>> getNodeBounds({
    String? sceneId,
    int timestampUs = 0,
  }) async {
    _checkNotClosed();
    final List<EngineNodeBounds> result = <EngineNodeBounds>[];
    try {
      final dynamic decoded = jsonDecode(_currentJson);
      if (decoded is Map<String, dynamic> && decoded['scenes'] is List) {
        final List<dynamic> scenes = decoded['scenes'] as List<dynamic>;
        Map<String, dynamic>? targetScene;
        if (sceneId != null) {
          for (final dynamic s in scenes) {
            if (s is Map<String, dynamic> && s['id'] == sceneId) {
              targetScene = s;
              break;
            }
          }
        } else if (scenes.isNotEmpty) {
          targetScene = scenes.first as Map<String, dynamic>?;
        }

        if (targetScene != null && targetScene['nodes'] is List) {
          for (final dynamic n in targetScene['nodes'] as List<dynamic>) {
            if (n is! Map<String, dynamic>) continue;
            final String nodeId = n['id'] as String? ?? 'node';
            final String? parentId = n['parent_id'] as String?;
            final bool isVisible = n['is_visible'] as bool? ?? true;
            final bool isLocked = n['is_locked'] as bool? ?? false;
            final int zIndex = n['z_index'] as int? ?? 0;
            final Map<String, dynamic>? transform =
                n['transform'] as Map<String, dynamic>?;

            double x = 0;
            double y = 0;
            double width = 100;
            double height = 100;

            if (transform != null) {
              final dynamic pos = transform['position'];
              if (pos is Map<String, dynamic>) {
                if (pos['type'] == 'static' && pos['value'] is Map) {
                  final Map<dynamic, dynamic> v =
                      pos['value'] as Map<dynamic, dynamic>;
                  x = (v['x'] as num?)?.toDouble() ?? 0;
                  y = (v['y'] as num?)?.toDouble() ?? 0;
                } else if (pos['x'] != null) {
                  x = (pos['x'] as num?)?.toDouble() ?? 0;
                  y = (pos['y'] as num?)?.toDouble() ?? 0;
                }
              }
              final dynamic sz = transform['size'];
              if (sz is Map<String, dynamic>) {
                width = (sz['width'] as num?)?.toDouble() ?? 100;
                height = (sz['height'] as num?)?.toDouble() ?? 100;
              }
            }

            result.add(
              EngineNodeBounds(
                nodeId: nodeId,
                parentId: parentId,
                isVisible: isVisible,
                isLocked: isLocked,
                zIndex: zIndex,
                aabbX: x,
                aabbY: y,
                aabbWidth: width,
                aabbHeight: height,
                cornerTlX: x,
                cornerTlY: y,
                cornerTrX: x + width,
                cornerTrY: y,
                cornerBrX: x + width,
                cornerBrY: y + height,
                cornerBlX: x,
                cornerBlY: y + height,
                centerX: x + width / 2,
                centerY: y + height / 2,
                rotationDeg: 0,
              ),
            );
          }
        }
      }
    } catch (_) {}
    return result;
  }

  @override
  Future<void> close() async {
    _isClosed = true;
    _undoStack.clear();
    _redoStack.clear();
    _preGestureJson = null;
  }

  void _checkNotClosed() {
    if (_isClosed) {
      throw StateError('DocumentSession ($id) has been closed');
    }
  }
}
