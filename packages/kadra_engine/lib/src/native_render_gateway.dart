import 'dart:async';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';

import 'engine_loaded_font.dart';
import 'engine_node_bounds.dart';
import 'frb_generated/api.dart' as frb_api;
import 'frb_generated/frb_generated.dart';
import 'native_library_loader_io.dart'
    if (dart.library.js_interop) 'native_library_loader_web.dart';
import 'render_gateway.dart';

/// Native (FFI) implementation of [EngineRenderSession] backed by `kadra_render`
/// via flutter_rust_bridge.
final class NativeRenderSession implements EngineRenderSession {
  NativeRenderSession({
    required this.sessionId,
    required this.raw,
    required int initialWidth,
    required int initialHeight,
  }) : _width = initialWidth,
       _height = initialHeight;

  @override
  final String sessionId;

  final frb_api.RenderSession raw;
  int _width;
  int _height;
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
    try {
      final PlatformInt64 timeMicros = PlatformInt64Util.from(timestampUs);
      final frb_api.FfiRenderFrame frame = sceneId != null
          ? await raw.renderScene(sceneId: sceneId, timeMicros: timeMicros)
          : await raw.renderFrame(timeMicros: timeMicros);

      return RenderFrame(
        width: frame.width,
        height: frame.height,
        rgbaBytes: frame.rgbaData,
        timestampUs: frame.timestampUs.toInt(),
        renderedNodesCount: frame.renderedNodesCount.toInt(),
      );
    } on Object catch (e) {
      if (e is RenderException) rethrow;
      final String msg = e.toString();
      if (msg.contains('closed') || _closed) {
        throw const RenderSessionClosedException();
      }
      throw RenderException(msg);
    }
  }

  @override
  Future<String?> hitTest({
    String? sceneId,
    required double x,
    required double y,
    int timestampUs = 0,
  }) async {
    _checkNotClosed();
    try {
      final PlatformInt64 timeMicros = PlatformInt64Util.from(timestampUs);
      return await raw.hitTest(
        sceneId: sceneId,
        x: x,
        y: y,
        timeMicros: timeMicros,
      );
    } on Object catch (e) {
      if (e is RenderException) rethrow;
      final String msg = e.toString();
      if (msg.contains('closed') || _closed) {
        throw const RenderSessionClosedException();
      }
      throw RenderException(msg);
    }
  }

  @override
  Future<List<EngineNodeBounds>> getNodeBounds({
    String? sceneId,
    int timestampUs = 0,
  }) async {
    _checkNotClosed();
    try {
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
    } on Object catch (e) {
      if (e is RenderException) rethrow;
      final String msg = e.toString();
      if (msg.contains('closed') || _closed) {
        throw const RenderSessionClosedException();
      }
      throw RenderException(msg);
    }
  }

  @override
  Future<void> updateDocument(String projectJson) async {
    _checkNotClosed();
    try {
      await raw.updateDocument(projectJson: projectJson);
    } on Object catch (e) {
      if (e is RenderException) rethrow;
      final String msg = e.toString();
      if (msg.contains('closed') || _closed) {
        throw const RenderSessionClosedException();
      }
      throw RenderException(msg);
    }
  }

  @override
  Future<void> resize({required int width, required int height}) async {
    _checkNotClosed();
    try {
      await raw.resize(width: width, height: height);
      _width = width;
      _height = height;
    } on Object catch (e) {
      if (e is RenderException) rethrow;
      final String msg = e.toString();
      if (msg.contains('closed') || _closed) {
        throw const RenderSessionClosedException();
      }
      throw RenderException(msg);
    }
  }

  @override
  Future<List<EngineLoadedFont>> listFonts() async {
    _checkNotClosed();
    try {
      final List<frb_api.FfiLoadedFont> nativeFonts = await raw.listFonts();
      return nativeFonts
          .map(
            (f) => EngineLoadedFont(
              id: f.id,
              family: f.family,
              weight: f.weight,
              style: f.style,
              sha256Hash: f.sha256Hash,
              byteSize: f.byteSize.toInt(),
              isFallback: f.isFallback,
            ),
          )
          .toList();
    } on Object catch (e) {
      if (e is RenderException) rethrow;
      final String msg = e.toString();
      if (msg.contains('closed') || _closed) {
        throw const RenderSessionClosedException();
      }
      throw RenderException(msg);
    }
  }

  @override
  Future<List<EngineLoadedFont>> loadFont({
    required Uint8List bytes,
    String? preferredId,
  }) async {
    _checkNotClosed();
    try {
      final List<frb_api.FfiLoadedFont> nativeFonts = await raw.loadFont(
        fontBytes: bytes,
        preferredId: preferredId,
      );
      return nativeFonts
          .map(
            (f) => EngineLoadedFont(
              id: f.id,
              family: f.family,
              weight: f.weight,
              style: f.style,
              sha256Hash: f.sha256Hash,
              byteSize: f.byteSize.toInt(),
              isFallback: f.isFallback,
            ),
          )
          .toList();
    } on Object catch (e) {
      if (e is RenderException) rethrow;
      final String msg = e.toString();
      if (msg.contains('closed') || _closed) {
        throw const RenderSessionClosedException();
      }
      throw RenderException(msg);
    }
  }

  @override
  Future<int> syncProjectFonts({required String assetStoreRoot}) async {
    _checkNotClosed();
    try {
      return await raw.syncProjectFonts(storePath: assetStoreRoot);
    } on Object catch (e) {
      if (e is RenderException) rethrow;
      final String msg = e.toString();
      if (msg.contains('closed') || _closed) {
        throw const RenderSessionClosedException();
      }
      throw RenderException(msg);
    }
  }

  @override
  Future<int> syncProjectImages({required String assetStoreRoot}) async {
    _checkNotClosed();
    try {
      return await raw.syncProjectImages(storePath: assetStoreRoot);
    } on Object catch (e) {
      if (e is RenderException) rethrow;
      final String msg = e.toString();
      if (msg.contains('closed') || _closed) {
        throw const RenderSessionClosedException();
      }
      throw RenderException(msg);
    }
  }

  @override
  Future<({int width, int height})?> loadImageFromStore({
    required String assetStoreRoot,
    required String assetId,
    required String hash,
    required String fileExtension,
  }) async {
    _checkNotClosed();
    try {
      final (int, int) dims = await raw.loadImageFromStore(
        storePath: assetStoreRoot,
        assetId: assetId,
        hash: hash,
        fileExtension: fileExtension,
      );
      return (width: dims.$1, height: dims.$2);
    } on Object catch (e) {
      if (e is RenderException) rethrow;
      final String msg = e.toString();
      if (msg.contains('closed') || _closed) {
        throw const RenderSessionClosedException();
      }
      throw RenderException(msg);
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      await raw.close();
    } catch (_) {
      // Best-effort cleanup
    }
  }
}

/// Native (FFI) implementation of [RenderGateway] communicating with Rust `kadra_render`.
final class NativeRenderGateway implements RenderGateway {
  NativeRenderGateway();

  static final NativeRenderGateway instance = NativeRenderGateway();
  static bool _initialized = false;
  static int _sessionCounter = 0;
  bool _disposed = false;

  static Future<void> _ensureInit({ExternalLibrary? externalLibrary}) async {
    if (_initialized || RustLib.instance.initialized) {
      _initialized = true;
      return;
    }
    final ExternalLibrary? resolved =
        externalLibrary ?? findDefaultKadraCoreLibrary();
    if (resolved != null) {
      await RustLib.init(externalLibrary: resolved);
    } else {
      await RustLib.init();
    }
    _initialized = true;
  }

  /// Creates and initializes a [NativeRenderGateway].
  static Future<NativeRenderGateway> create({
    ExternalLibrary? externalLibrary,
  }) async {
    await _ensureInit(externalLibrary: externalLibrary);
    return NativeRenderGateway();
  }

  void _checkNotDisposed() {
    if (_disposed) {
      throw StateError('NativeRenderGateway is disposed');
    }
  }

  @override
  Future<EngineRenderSession> openSessionFromJson({
    required String projectJson,
    int width = 0,
    int height = 0,
  }) async {
    _checkNotDisposed();
    await _ensureInit();
    try {
      final frb_api.RenderSession ffiSession =
          await frb_api.RenderSession.openFromJson(
            projectJson: projectJson,
            width: width,
            height: height,
          );
      final (int actualWidth, int actualHeight) = await ffiSession
          .getDimensions();
      final String id = 'render_session_${++_sessionCounter}';
      return NativeRenderSession(
        sessionId: id,
        raw: ffiSession,
        initialWidth: actualWidth,
        initialHeight: actualHeight,
      );
    } on Object catch (e) {
      if (e is RenderException) rethrow;
      throw RenderException(e.toString());
    }
  }

  @override
  Future<EngineRenderSession> openEmptySession({
    required String title,
    int width = 1080,
    int height = 1080,
  }) async {
    _checkNotDisposed();
    await _ensureInit();
    try {
      final frb_api.RenderSession ffiSession = await frb_api
          .RenderSession.openEmpty(title: title, width: width, height: height);
      final (int actualWidth, int actualHeight) = await ffiSession
          .getDimensions();
      final String id = 'render_session_${++_sessionCounter}';
      return NativeRenderSession(
        sessionId: id,
        raw: ffiSession,
        initialWidth: actualWidth,
        initialHeight: actualHeight,
      );
    } on Object catch (e) {
      if (e is RenderException) rethrow;
      throw RenderException(e.toString());
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
  }
}
