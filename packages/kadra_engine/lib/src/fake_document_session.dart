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
  bool _gestureHadCustomOp = false;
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

    // Perform mutation simulation on a copy first so failed or no-op ops leave history clean
    final Map<String, dynamic> doc =
        jsonDecode(_currentJson) as Map<String, dynamic>;
    final bool mutated = _mutateDocument(doc, decoded);
    final String nextJson = jsonEncode(doc);

    if (!mutated ||
        ((decoded['type'] == 'reorder_node' ||
                decoded['type'] == 'reorder_scene') &&
            nextJson == _currentJson)) {
      return;
    }

    // Save previous state to undo stack
    _undoStack.add(_currentJson);
    _redoStack.clear();
    _currentJson = nextJson;
  }

  bool _mutateDocument(Map<String, dynamic> doc, Map<String, dynamic> op) {
    final String? type = op['type'] as String?;
    if (type == 'batch') {
      final List<dynamic>? ops = op['operations'] as List<dynamic>?;
      bool anyMutated = false;
      if (ops != null) {
        for (final dynamic subOp in ops) {
          if (subOp is Map<String, dynamic>) {
            if (_mutateDocument(doc, subOp)) {
              anyMutated = true;
            }
          }
        }
      }
      return anyMutated;
    }

    if (type == 'register_asset') {
      final dynamic asset = op['asset'];
      if (asset is! Map<String, dynamic>) return false;
      final List<dynamic> assets =
          (doc['assets'] as List<dynamic>?) ?? (doc['assets'] = <dynamic>[]);
      final Object? assetId = asset['id'];
      final bool exists = assets.any(
        (dynamic a) => a is Map<String, dynamic> && a['id'] == assetId,
      );
      if (!exists) {
        assets.add(asset);
        return true;
      }
      return false;
    }

    final List<dynamic>? scenes = doc['scenes'] as List<dynamic>?;
    if (scenes == null) return false;

    if (type == 'add_scene') {
      final dynamic rawScene = op['scene'];
      if (rawScene is! Map<String, dynamic>) {
        throw const FormatException('Missing scene payload');
      }
      final Object? newId = rawScene['id'];
      if (scenes.any(
        (dynamic s) => s is Map<String, dynamic> && s['id'] == newId,
      )) {
        throw StateError('Scene "$newId" already exists');
      }
      final int? idx = op['index'] as int?;
      final int insertIdx = idx == null
          ? scenes.length
          : idx.clamp(0, scenes.length);
      scenes.insert(insertIdx, jsonDecode(jsonEncode(rawScene)));
      return true;
    }

    if (type == 'duplicate_scene') {
      final String? sourceId = op['source_scene_id'] as String?;
      final String? newId = op['new_scene_id'] as String?;
      if (sourceId == null || newId == null) {
        throw const FormatException('Missing source_scene_id or new_scene_id');
      }
      final int srcIdx = scenes.indexWhere(
        (dynamic s) => s is Map<String, dynamic> && s['id'] == sourceId,
      );
      if (srcIdx < 0) {
        throw StateError('Scene "$sourceId" not found');
      }
      if (scenes.any(
        (dynamic s) => s is Map<String, dynamic> && s['id'] == newId,
      )) {
        throw StateError('Scene "$newId" already exists');
      }
      final Map<String, dynamic> cloned =
          jsonDecode(jsonEncode(scenes[srcIdx])) as Map<String, dynamic>;
      final String? requestedName = op['new_name'] as String?;
      cloned['id'] = newId;
      cloned['name'] =
          (requestedName != null && requestedName.trim().isNotEmpty)
          ? requestedName
          : '${cloned['name']} Copy';

      final List<dynamic> tracks =
          (cloned['tracks'] as List<dynamic>?) ?? <dynamic>[];
      final Map<String, String> trackMap = <String, String>{};
      for (int i = 0; i < tracks.length; i++) {
        final Map<String, dynamic> t = tracks[i] as Map<String, dynamic>;
        final String oldTid = t['id'] as String;
        final String newTid = '$newId-$oldTid-copy-$i';
        trackMap[oldTid] = newTid;
        t['id'] = newTid;
      }

      final List<dynamic> srcNodes =
          (cloned['nodes'] as List<dynamic>?) ?? <dynamic>[];
      final Map<String, String> nodeMap = <String, String>{};
      for (int i = 0; i < srcNodes.length; i++) {
        final Map<String, dynamic> n = srcNodes[i] as Map<String, dynamic>;
        final String oldNid = n['id'] as String;
        nodeMap[oldNid] = '$newId-$oldNid-copy-$i';
      }
      for (final dynamic rawN in srcNodes) {
        final Map<String, dynamic> n = rawN as Map<String, dynamic>;
        n['id'] = nodeMap[n['id']] ?? n['id'];
        if (n['parent_id'] is String) {
          n['parent_id'] = nodeMap[n['parent_id']] ?? n['parent_id'];
        }
        if (n['track_id'] is String) {
          n['track_id'] = trackMap[n['track_id']] ?? n['track_id'];
        }
        final dynamic kind = n['kind'];
        if (kind is Map<String, dynamic> && kind['kind'] == 'group') {
          final dynamic data = kind['data'];
          if (data is Map<String, dynamic> && data['children_ids'] is List) {
            data['children_ids'] = (data['children_ids'] as List<dynamic>)
                .map((dynamic cid) => nodeMap[cid] ?? cid)
                .toList();
          }
        }
      }

      final int? idx = op['index'] as int?;
      final int insertIdx = idx == null
          ? (srcIdx + 1).clamp(0, scenes.length)
          : idx.clamp(0, scenes.length);
      scenes.insert(insertIdx, cloned);
      return true;
    }

    if (type == 'remove_scene') {
      final String? targetId = op['scene_id'] as String?;
      final int idx = scenes.indexWhere(
        (dynamic s) => s is Map<String, dynamic> && s['id'] == targetId,
      );
      if (idx < 0) {
        throw StateError('Scene "$targetId" not found');
      }
      if (scenes.length <= 1) {
        throw StateError('Cannot remove the last remaining scene');
      }
      scenes.removeAt(idx);
      return true;
    }

    if (type == 'reorder_scene') {
      final String? targetId = op['scene_id'] as String?;
      final int? toIndex = op['to_index'] as int?;
      final int idx = scenes.indexWhere(
        (dynamic s) => s is Map<String, dynamic> && s['id'] == targetId,
      );
      if (idx < 0) {
        throw StateError('Scene "$targetId" not found');
      }
      if (toIndex == null || toIndex < 0 || toIndex >= scenes.length) {
        throw RangeError.index(toIndex ?? -1, scenes, 'to_index');
      }
      if (idx == toIndex) return false;
      final dynamic moved = scenes.removeAt(idx);
      scenes.insert(toIndex, moved);
      return true;
    }

    if (scenes.isEmpty) return false;

    if (type == 'rename_scene') {
      final String? targetSceneId = op['scene_id'] as String?;
      final String? newName = op['new_name'] as String?;
      for (final dynamic s in scenes) {
        if (s is Map<String, dynamic> && s['id'] == targetSceneId) {
          s['name'] = newName;
          return true;
        }
      }
      return false;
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
      return true;
    }

    final String? targetNodeId = op['node_id'] as String?;
    if (type == 'remove_node') {
      final bool hasChild = nodes.any(
        (dynamic n) =>
            n is Map<String, dynamic> && n['parent_id'] == targetNodeId,
      );
      if (hasChild) {
        throw StateError(
          'Cannot remove node "$targetNodeId": other nodes reference it as parent',
        );
      }
      final int beforeLen = nodes.length;
      nodes.removeWhere(
        (dynamic n) => n is Map<String, dynamic> && n['id'] == targetNodeId,
      );
      return nodes.length != beforeLen;
    }

    if (type == 'reorder_node') {
      return _applyReorderNode(scene, nodes, op);
    }

    // Locate target node
    Map<String, dynamic>? targetNode;
    for (final dynamic n in nodes) {
      if (n is Map<String, dynamic> && n['id'] == targetNodeId) {
        targetNode = n;
        break;
      }
    }
    if (targetNode == null) return false;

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
    return true;
  }

  List<int> _orderedChildrenIndices(List<dynamic> nodes, String parentId) {
    final Map<String, int> childPos = <String, int>{};
    for (final dynamic item in nodes) {
      if (item is Map<String, dynamic> && item['id'] == parentId) {
        final dynamic kind = item['kind'];
        if (kind is Map<String, dynamic> &&
            kind['kind'] == 'group' &&
            kind['data'] is Map<String, dynamic>) {
          final dynamic rawChildren =
              (kind['data'] as Map<String, dynamic>)['children_ids'];
          if (rawChildren is List<dynamic>) {
            for (int i = 0; i < rawChildren.length; i++) {
              final String cid = rawChildren[i].toString();
              childPos.putIfAbsent(cid, () => i);
            }
          }
        }
        break;
      }
    }

    final List<int> children = <int>[];
    for (int i = 0; i < nodes.length; i++) {
      final dynamic n = nodes[i];
      if (n is Map<String, dynamic> && n['parent_id'] == parentId) {
        children.add(i);
      }
    }
    children.sort((int a, int b) {
      final Map<String, dynamic> na = nodes[a] as Map<String, dynamic>;
      final Map<String, dynamic> nb = nodes[b] as Map<String, dynamic>;
      final int za = (na['z_index'] as num?)?.toInt() ?? 0;
      final int zb = (nb['z_index'] as num?)?.toInt() ?? 0;
      if (za != zb) return za.compareTo(zb);
      final int pa = childPos[na['id']?.toString() ?? ''] ?? 0x7fffffff;
      final int pb = childPos[nb['id']?.toString() ?? ''] ?? 0x7fffffff;
      if (pa != pb) return pa.compareTo(pb);
      return a.compareTo(b);
    });
    return children;
  }

  List<int> _orderedRootIndicesForTrack(List<dynamic> nodes, String? trackId) {
    final Set<String> existing = <String>{
      for (final dynamic n in nodes)
        if (n is Map<String, dynamic> && n['id'] is String) n['id'] as String,
    };
    final List<int> roots = <int>[];
    for (int i = 0; i < nodes.length; i++) {
      final dynamic n = nodes[i];
      if (n is! Map<String, dynamic>) continue;
      final String? pid = n['parent_id'] as String?;
      final bool isRoot = pid == null || !existing.contains(pid);
      if (isRoot && n['track_id'] == trackId) {
        roots.add(i);
      }
    }
    roots.sort((int a, int b) {
      final Map<String, dynamic> na = nodes[a] as Map<String, dynamic>;
      final Map<String, dynamic> nb = nodes[b] as Map<String, dynamic>;
      final int za = (na['z_index'] as num?)?.toInt() ?? 0;
      final int zb = (nb['z_index'] as num?)?.toInt() ?? 0;
      if (za != zb) return za.compareTo(zb);
      return a.compareTo(b);
    });
    return roots;
  }

  List<int> _compositionOrderIndices(Map<String, dynamic> scene) {
    final List<dynamic> nodes =
        (scene['nodes'] as List<dynamic>?) ?? <dynamic>[];
    final List<dynamic> tracks =
        (scene['tracks'] as List<dynamic>?) ?? <dynamic>[];

    (int, int) trackSortKey(String? tid) {
      if (tid != null) {
        for (int i = 0; i < tracks.length; i++) {
          final dynamic t = tracks[i];
          if (t is Map<String, dynamic> && t['id'] == tid) {
            return ((t['z_index'] as num?)?.toInt() ?? 0, i);
          }
        }
      }
      return (0, 0x7fffffff);
    }

    final Set<String> existing = <String>{
      for (final dynamic n in nodes)
        if (n is Map<String, dynamic> && n['id'] is String) n['id'] as String,
    };
    final List<int> roots = <int>[];
    for (int i = 0; i < nodes.length; i++) {
      final dynamic n = nodes[i];
      if (n is! Map<String, dynamic>) continue;
      final String? pid = n['parent_id'] as String?;
      if (pid == null || !existing.contains(pid)) {
        roots.add(i);
      }
    }
    roots.sort((int a, int b) {
      final Map<String, dynamic> na = nodes[a] as Map<String, dynamic>;
      final Map<String, dynamic> nb = nodes[b] as Map<String, dynamic>;
      final (int tza, int tia) = trackSortKey(na['track_id'] as String?);
      final (int tzb, int tib) = trackSortKey(nb['track_id'] as String?);
      if (tza != tzb) return tza.compareTo(tzb);
      if (tia != tib) return tia.compareTo(tib);
      final int za = (na['z_index'] as num?)?.toInt() ?? 0;
      final int zb = (nb['z_index'] as num?)?.toInt() ?? 0;
      if (za != zb) return za.compareTo(zb);
      return a.compareTo(b);
    });

    final List<int> result = <int>[];
    final Set<String> visited = <String>{};
    void visit(int idx) {
      final Map<String, dynamic> node = nodes[idx] as Map<String, dynamic>;
      final String id = node['id']?.toString() ?? '$idx';
      if (!visited.add(id)) return;
      result.add(idx);
      for (final int childIdx in _orderedChildrenIndices(nodes, id)) {
        visit(childIdx);
      }
    }

    for (final int r in roots) {
      visit(r);
    }
    for (int i = 0; i < nodes.length; i++) {
      final dynamic n = nodes[i];
      if (n is Map<String, dynamic>) {
        final String id = n['id']?.toString() ?? '$i';
        if (visited.add(id)) result.add(i);
      }
    }
    return result;
  }

  bool _applyReorderNode(
    Map<String, dynamic> scene,
    List<dynamic> nodes,
    Map<String, dynamic> op,
  ) {
    final String? nodeId = op['node_id'] as String?;
    if (nodeId == null) throw StateError('Missing node_id in reorder_node');

    final int actualFrom = nodes.indexWhere(
      (dynamic n) => n is Map<String, dynamic> && n['id'] == nodeId,
    );
    if (actualFrom < 0) {
      throw StateError('Node "$nodeId" not found');
    }

    final Map<String, dynamic> movedNode =
        nodes[actualFrom] as Map<String, dynamic>;
    final String? nodeParentId = movedNode['parent_id'] as String?;
    final String? nodeTrackId = movedNode['track_id'] as String?;
    final int prevZ = (movedNode['z_index'] as num?)?.toInt() ?? 0;

    final bool validateParent = op['validate_parent'] as bool? ?? false;
    final String? targetParentId = op['target_parent_id'] as String?;
    if (validateParent && nodeParentId != targetParentId) {
      throw StateError('Cannot reorder node across different parent groups');
    }

    final bool validateTrack = op['validate_track'] as bool? ?? false;
    final String? targetTrackId = op['target_track_id'] as String?;
    if (validateTrack && nodeTrackId != targetTrackId) {
      throw StateError('Cannot reorder node across different tracks');
    }

    final List<int> siblings = nodeParentId != null
        ? _orderedChildrenIndices(nodes, nodeParentId)
        : _orderedRootIndicesForTrack(nodes, nodeTrackId);

    final int fromSibPos = siblings.indexOf(actualFrom);
    if (fromSibPos < 0) {
      throw StateError('Node "$nodeId" not found in sibling scope');
    }

    final int? toSiblingIndex = (op['to_sibling_index'] as num?)?.toInt();
    int toSibPos;
    if (toSiblingIndex != null) {
      if (toSiblingIndex < 0 || toSiblingIndex >= siblings.length) {
        throw RangeError.range(toSiblingIndex, 0, siblings.length - 1);
      }
      toSibPos = toSiblingIndex;
    } else {
      final int toIndex = (op['to_index'] as num?)?.toInt() ?? 0;
      if (toIndex < 0 || toIndex >= nodes.length) {
        throw RangeError.range(toIndex, 0, nodes.length - 1);
      }
      final Map<String, dynamic> targetNode =
          nodes[toIndex] as Map<String, dynamic>;
      if (targetNode['parent_id'] != nodeParentId) {
        throw StateError('Cannot reorder node across different parent groups');
      }
      if (nodeParentId == null && targetNode['track_id'] != nodeTrackId) {
        throw StateError('Cannot reorder node across different tracks');
      }
      final String targetId = targetNode['id'].toString();
      toSibPos = siblings.indexWhere(
        (int idx) => (nodes[idx] as Map<String, dynamic>)['id'] == targetId,
      );
      if (toSibPos < 0) {
        throw StateError('Target node not in sibling scope');
      }
    }

    if (fromSibPos == toSibPos) {
      return false;
    }

    final List<String> siblingIds = <String>[
      for (final int idx in siblings)
        (nodes[idx] as Map<String, dynamic>)['id'].toString(),
    ];
    final String movedId = siblingIds.removeAt(fromSibPos);
    siblingIds.insert(toSibPos, movedId);

    final String? prevSibId = toSibPos > 0 ? siblingIds[toSibPos - 1] : null;
    final String? nextSibId = toSibPos + 1 < siblingIds.length
        ? siblingIds[toSibPos + 1]
        : null;

    int? findZ(String? id) {
      if (id == null) return null;
      for (final dynamic n in nodes) {
        if (n is Map<String, dynamic> && n['id'] == id) {
          return (n['z_index'] as num?)?.toInt() ?? 0;
        }
      }
      return null;
    }

    final int? pz = findZ(prevSibId);
    final int? nz = findZ(nextSibId);

    int computedZ;
    if (pz != null && nz != null) {
      if (pz == nz) {
        computedZ = pz;
      } else if (prevZ > pz && prevZ < nz) {
        computedZ = prevZ;
      } else if (nz - pz >= 2) {
        computedZ = pz + (nz - pz) ~/ 2;
      } else {
        computedZ = pz;
      }
    } else if (pz == null && nz != null) {
      computedZ = prevZ < nz ? prevZ : nz;
    } else if (pz != null && nz == null) {
      computedZ = prevZ > pz ? prevZ : pz;
    } else {
      computedZ = prevZ;
    }

    final dynamic removed = nodes.removeAt(actualFrom);
    (removed as Map<String, dynamic>)['z_index'] = computedZ;

    int finalToIndex;
    if (prevSibId != null) {
      final int prevIdx = nodes.indexWhere(
        (dynamic n) => n is Map<String, dynamic> && n['id'] == prevSibId,
      );
      finalToIndex = prevIdx >= 0 ? prevIdx + 1 : 0;
    } else if (nextSibId != null) {
      final int nextIdx = nodes.indexWhere(
        (dynamic n) => n is Map<String, dynamic> && n['id'] == nextSibId,
      );
      finalToIndex = nextIdx >= 0 ? nextIdx : 0;
    } else {
      finalToIndex = actualFrom.clamp(0, nodes.length);
    }
    nodes.insert(finalToIndex, removed);

    if (nodeParentId != null) {
      for (final dynamic n in nodes) {
        if (n is Map<String, dynamic> && n['id'] == nodeParentId) {
          final dynamic kind = n['kind'];
          if (kind is Map<String, dynamic> &&
              kind['kind'] == 'group' &&
              kind['data'] is Map<String, dynamic>) {
            (kind['data'] as Map<String, dynamic>)['children_ids'] = siblingIds;
          }
          break;
        }
      }
    }

    return true;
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
    _gestureHadCustomOp = false;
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
    final bool knownMutated = _mutateDocument(doc, decoded);
    if (!knownMutated && decoded['type'] == null && decoded.isNotEmpty) {
      _gestureHadCustomOp = true;
    }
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
    final bool hadCustom = _gestureHadCustomOp;
    _gestureHadCustomOp = false;
    if (_preGestureJson != null &&
        (_preGestureJson != _currentJson || hadCustom)) {
      _undoStack.add(_preGestureJson!);
      _redoStack.clear();
      _preGestureJson = null;
      return true;
    }
    _preGestureJson = null;
    return false;
  }

  @override
  Future<void> cancelGesture() async {
    _checkNotClosed();
    if (!_gestureActive) {
      throw StateError('No active gesture in progress');
    }
    _gestureActive = false;
    _gestureHadCustomOp = false;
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
      if (!b.isVisible || b.effectiveLocked) continue;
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
          final List<dynamic> rawNodes = targetScene['nodes'] as List<dynamic>;
          final Map<String, Map<String, dynamic>> nodeById =
              <String, Map<String, dynamic>>{};
          for (final dynamic item in rawNodes) {
            if (item is Map<String, dynamic> && item['id'] is String) {
              nodeById[item['id'] as String] = item;
            }
          }

          bool computeEffectiveLocked(Map<String, dynamic> node) {
            if (node['is_locked'] as bool? ?? false) return true;
            final Set<String> visited = <String>{};
            final String? selfId = node['id'] as String?;
            if (selfId != null) visited.add(selfId);
            String? currParent = node['parent_id'] as String?;
            while (currParent != null) {
              if (!visited.add(currParent)) break;
              final Map<String, dynamic>? parent = nodeById[currParent];
              if (parent == null) break;
              if (parent['is_locked'] as bool? ?? false) return true;
              currParent = parent['parent_id'] as String?;
            }
            return false;
          }

          bool computeEffectiveVisible(Map<String, dynamic> node) {
            if (!(node['is_visible'] as bool? ?? true)) return false;
            final Set<String> visited = <String>{};
            final String? selfId = node['id'] as String?;
            if (selfId != null) visited.add(selfId);
            String? currParent = node['parent_id'] as String?;
            while (currParent != null) {
              if (!visited.add(currParent)) break;
              final Map<String, dynamic>? parent = nodeById[currParent];
              if (parent == null) break;
              if (!(parent['is_visible'] as bool? ?? true)) return false;
              currParent = parent['parent_id'] as String?;
            }
            return true;
          }

          for (final int idx in _compositionOrderIndices(targetScene)) {
            final dynamic n = rawNodes[idx];
            if (n is! Map<String, dynamic>) continue;
            final dynamic rawKind = n['kind'];
            if (rawKind is Map<String, dynamic>) {
              final String? kindName = rawKind['kind'] as String?;
              if (kindName == 'group' || kindName == 'audio') continue;
            }
            final String nodeId = n['id'] as String? ?? 'node';
            final String? parentId = n['parent_id'] as String?;
            final bool isVisible = computeEffectiveVisible(n);
            final bool isLocked = n['is_locked'] as bool? ?? false;
            final bool effectiveLocked = computeEffectiveLocked(n);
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
                effectiveLocked: effectiveLocked,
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
