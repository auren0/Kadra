import 'dart:convert';
import 'dart:typed_data';

import 'engine_loaded_font.dart';
import 'engine_node_bounds.dart';
import 'render_gateway.dart';

/// In-memory stand-in implementation of [EngineRenderSession] for testing
/// and headless environments without a compiled Rust shared library.
final class FakeRenderSession implements EngineRenderSession {
  FakeRenderSession({
    required this.sessionId,
    required int initialWidth,
    required int initialHeight,
    int initialNodesCount = 1,
    String? initialProjectJson,
    List<EngineLoadedFont>? initialFonts,
  }) : _width = initialWidth,
       _height = initialHeight,
       _nodesCount = initialNodesCount,
       _lastProjectJson = initialProjectJson {
    if (initialFonts != null) {
      _fonts
        ..clear()
        ..addAll(initialFonts);
    }
  }

  @override
  final String sessionId;

  int _width;
  int _height;
  int _nodesCount;
  String? _lastProjectJson;
  bool _closed = false;

  @override
  bool get isClosed => _closed;

  @override
  int get width => _width;

  @override
  int get height => _height;

  void _checkNotClosed() {
    if (_closed) {
      throw const RenderSessionClosedException();
    }
  }

  @override
  Future<RenderFrame> renderFrame({
    String? sceneId,
    int timestampUs = 0,
  }) async {
    _checkNotClosed();
    final int totalBytes = _width * _height * 4;
    final Uint8List bytes = Uint8List(totalBytes);

    // Generate a deterministic checkered or solid pattern
    for (int i = 0; i < totalBytes; i += 4) {
      final int pixelIndex = i ~/ 4;
      final int x = pixelIndex % _width;
      final int y = pixelIndex ~/ _width;
      final bool checker = ((x ~/ 16) + (y ~/ 16)) % 2 == 0;

      bytes[i] = checker ? 240 : 255; // R
      bytes[i + 1] = checker ? 240 : 255; // G
      bytes[i + 2] = checker ? 240 : 255; // B
      bytes[i + 3] = 255; // A
    }

    return RenderFrame(
      width: _width,
      height: _height,
      rgbaBytes: bytes,
      timestampUs: timestampUs,
      renderedNodesCount: _nodesCount,
    );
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
    if (_lastProjectJson != null) {
      try {
        final dynamic decoded = jsonDecode(_lastProjectJson!);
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
            final List<dynamic> rawNodes =
                targetScene['nodes'] as List<dynamic>;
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

            final List<dynamic> rawTracks =
                (targetScene['tracks'] as List<dynamic>?) ?? <dynamic>[];

            (int, int) trackSortKey(String? tid) {
              if (tid != null) {
                for (int i = 0; i < rawTracks.length; i++) {
                  final dynamic t = rawTracks[i];
                  if (t is Map<String, dynamic> && t['id'] == tid) {
                    return ((t['z_index'] as num?)?.toInt() ?? 0, i);
                  }
                }
              }
              return (0, 0x7fffffff);
            }

            List<int> orderedChildren(String parentId) {
              final Map<String, int> childPos = <String, int>{};
              final Map<String, dynamic>? parent = nodeById[parentId];
              if (parent != null) {
                final dynamic kind = parent['kind'];
                if (kind is Map<String, dynamic> &&
                    kind['kind'] == 'group' &&
                    kind['data'] is Map<String, dynamic>) {
                  final dynamic rawIds =
                      (kind['data'] as Map<String, dynamic>)['children_ids'];
                  if (rawIds is List<dynamic>) {
                    for (int i = 0; i < rawIds.length; i++) {
                      childPos.putIfAbsent(rawIds[i].toString(), () => i);
                    }
                  }
                }
              }
              final List<int> list = <int>[];
              for (int i = 0; i < rawNodes.length; i++) {
                final dynamic item = rawNodes[i];
                if (item is Map<String, dynamic> &&
                    item['parent_id'] == parentId) {
                  list.add(i);
                }
              }
              list.sort((int a, int b) {
                final Map<String, dynamic> na =
                    rawNodes[a] as Map<String, dynamic>;
                final Map<String, dynamic> nb =
                    rawNodes[b] as Map<String, dynamic>;
                final int za = (na['z_index'] as num?)?.toInt() ?? 0;
                final int zb = (nb['z_index'] as num?)?.toInt() ?? 0;
                if (za != zb) return za.compareTo(zb);
                final int pa =
                    childPos[na['id']?.toString() ?? ''] ?? 0x7fffffff;
                final int pb =
                    childPos[nb['id']?.toString() ?? ''] ?? 0x7fffffff;
                if (pa != pb) return pa.compareTo(pb);
                return a.compareTo(b);
              });
              return list;
            }

            final List<int> roots = <int>[];
            for (int i = 0; i < rawNodes.length; i++) {
              final dynamic item = rawNodes[i];
              if (item is! Map<String, dynamic>) continue;
              final String? pid = item['parent_id'] as String?;
              if (pid == null || !nodeById.containsKey(pid)) {
                roots.add(i);
              }
            }
            roots.sort((int a, int b) {
              final Map<String, dynamic> na =
                  rawNodes[a] as Map<String, dynamic>;
              final Map<String, dynamic> nb =
                  rawNodes[b] as Map<String, dynamic>;
              final (int tza, int tia) = trackSortKey(
                na['track_id'] as String?,
              );
              final (int tzb, int tib) = trackSortKey(
                nb['track_id'] as String?,
              );
              if (tza != tzb) return tza.compareTo(tzb);
              if (tia != tib) return tia.compareTo(tib);
              final int za = (na['z_index'] as num?)?.toInt() ?? 0;
              final int zb = (nb['z_index'] as num?)?.toInt() ?? 0;
              if (za != zb) return za.compareTo(zb);
              return a.compareTo(b);
            });

            final List<int> orderedIndices = <int>[];
            final Set<String> visitedOrder = <String>{};
            void visitOrder(int idx) {
              final Map<String, dynamic> item =
                  rawNodes[idx] as Map<String, dynamic>;
              final String id = item['id']?.toString() ?? '$idx';
              if (!visitedOrder.add(id)) return;
              orderedIndices.add(idx);
              for (final int childIdx in orderedChildren(id)) {
                visitOrder(childIdx);
              }
            }

            for (final int r in roots) {
              visitOrder(r);
            }
            for (int i = 0; i < rawNodes.length; i++) {
              final dynamic item = rawNodes[i];
              if (item is Map<String, dynamic>) {
                final String id = item['id']?.toString() ?? '$i';
                if (visitedOrder.add(id)) orderedIndices.add(i);
              }
            }

            for (final int idx in orderedIndices) {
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
    }
    return result;
  }

  @override
  Future<void> updateDocument(String projectJson) async {
    _checkNotClosed();
    if (projectJson.trim().isEmpty) {
      throw const RenderException('Empty project JSON');
    }
    _lastProjectJson = projectJson;
    try {
      final dynamic decoded = jsonDecode(projectJson);
      if (decoded is! Map<String, dynamic>) {
        throw const RenderException('Project JSON must be an object');
      }
      final dynamic scenes = decoded['scenes'];
      if (scenes is List && scenes.isNotEmpty) {
        final dynamic firstScene = scenes.first;
        if (firstScene is Map<String, dynamic> && firstScene['nodes'] is List) {
          _nodesCount = (firstScene['nodes'] as List).length;
        } else {
          _nodesCount = scenes.length;
        }
      }
    } catch (e) {
      if (e is RenderException) rethrow;
      throw RenderException('Invalid JSON: $e');
    }
  }

  @override
  Future<void> resize({required int width, required int height}) async {
    _checkNotClosed();
    if (width <= 0 || height <= 0 || width > 16384 || height > 16384) {
      throw const RenderException(
        'Dimensions must be strictly positive and <= 16384',
      );
    }
    _width = width;
    _height = height;
  }

  final List<EngineLoadedFont> _fonts = <EngineLoadedFont>[
    const EngineLoadedFont(
      id: 'builtin-noto-sans',
      family: 'Noto Sans',
      weight: 400,
      style: 'normal',
      sha256Hash:
          'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      byteSize: 696000,
      isFallback: true,
    ),
  ];

  @override
  Future<List<EngineLoadedFont>> listFonts() async {
    _checkNotClosed();
    return List<EngineLoadedFont>.unmodifiable(_fonts);
  }

  @override
  Future<List<EngineLoadedFont>> loadFont({
    required Uint8List bytes,
    String? preferredId,
  }) async {
    _checkNotClosed();
    final String id = preferredId ?? 'font-${_fonts.length + 1}';
    final EngineLoadedFont font = EngineLoadedFont(
      id: id,
      family: 'Custom Font',
      weight: 400,
      style: 'normal',
      sha256Hash: 'hash-$id',
      byteSize: bytes.length,
      isFallback: false,
    );
    _fonts.add(font);
    return <EngineLoadedFont>[font];
  }

  @override
  Future<int> syncProjectFonts({required String assetStoreRoot}) async {
    _checkNotClosed();
    return 1;
  }

  @override
  Future<int> syncProjectImages({required String assetStoreRoot}) async {
    _checkNotClosed();
    return 0;
  }

  @override
  Future<({int width, int height})?> loadImageFromStore({
    required String assetStoreRoot,
    required String assetId,
    required String hash,
    required String fileExtension,
  }) async {
    _checkNotClosed();
    return (width: 800, height: 600);
  }

  @override
  Future<void> close() async {
    _closed = true;
  }
}

/// Fake implementation of [RenderGateway] for unit tests and UI previews.
final class FakeRenderGateway implements RenderGateway {
  FakeRenderGateway();

  int _sessionCounter = 0;
  bool _disposed = false;

  void _checkNotDisposed() {
    if (_disposed) {
      throw StateError('FakeRenderGateway is disposed');
    }
  }

  @override
  Future<EngineRenderSession> openSessionFromJson({
    required String projectJson,
    int width = 0,
    int height = 0,
  }) async {
    _checkNotDisposed();
    if (projectJson.trim().isEmpty) {
      throw const RenderException('Empty project JSON');
    }

    int effectiveWidth = width;
    int effectiveHeight = height;
    int nodesCount = 1;

    try {
      final dynamic decoded = jsonDecode(projectJson);
      if (decoded is Map<String, dynamic>) {
        final dynamic settings = decoded['settings'];
        if (settings is Map<String, dynamic>) {
          if (effectiveWidth == 0) {
            effectiveWidth = settings['width'] as int? ?? 1080;
          }
          if (effectiveHeight == 0) {
            effectiveHeight = settings['height'] as int? ?? 1080;
          }
        }
        final dynamic scenes = decoded['scenes'];
        if (scenes is List && scenes.isNotEmpty) {
          final dynamic firstScene = scenes.first;
          if (firstScene is Map<String, dynamic> &&
              firstScene['nodes'] is List) {
            nodesCount = (firstScene['nodes'] as List).length;
          }
        }
      }
    } catch (e) {
      throw RenderException('Invalid project JSON: $e');
    }

    if (effectiveWidth <= 0) effectiveWidth = 1080;
    if (effectiveHeight <= 0) effectiveHeight = 1080;

    return FakeRenderSession(
      sessionId: 'fake_render_session_${++_sessionCounter}',
      initialWidth: effectiveWidth,
      initialHeight: effectiveHeight,
      initialNodesCount: nodesCount,
      initialProjectJson: projectJson,
    );
  }

  @override
  Future<EngineRenderSession> openEmptySession({
    required String title,
    int width = 1080,
    int height = 1080,
  }) async {
    _checkNotDisposed();
    if (width <= 0 || height <= 0 || width > 16384 || height > 16384) {
      throw const RenderException(
        'Dimensions must be strictly positive and <= 16384',
      );
    }
    return FakeRenderSession(
      sessionId: 'fake_render_session_${++_sessionCounter}',
      initialWidth: width,
      initialHeight: height,
      initialNodesCount: 0,
    );
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
  }
}
