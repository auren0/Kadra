import 'dart:typed_data';

import 'package:meta/meta.dart';

import 'engine_loaded_font.dart';
import 'engine_node_bounds.dart';

/// Raw 32-bit RGBA pixel frame output from the 2D scene renderer.
@immutable
final class RenderFrame {
  const RenderFrame({
    required this.width,
    required this.height,
    required this.rgbaBytes,
    required this.timestampUs,
    required this.renderedNodesCount,
  });

  /// Width of the frame in pixels.
  final int width;

  /// Height of the frame in pixels.
  final int height;

  /// Raw 8-bit RGBA pixel buffer (4 bytes per pixel: [R, G, B, A]).
  final Uint8List rgbaBytes;

  /// Presentation timestamp of the frame in microseconds.
  final int timestampUs;

  /// Total count of visual nodes rendered into this frame.
  final int renderedNodesCount;

  /// Total byte size of the pixel buffer.
  int get byteLength => rgbaBytes.length;

  @override
  String toString() =>
      'RenderFrame(${width}x$height, ${rgbaBytes.length} bytes, @${timestampUs}us, nodes: $renderedNodesCount)';
}

/// Base exception thrown during rendering operations.
class RenderException implements Exception {
  const RenderException(this.message);

  final String message;

  @override
  String toString() => 'RenderException: $message';
}

/// Thrown when attempting to perform operations on a closed render session.
class RenderSessionClosedException extends RenderException {
  const RenderSessionClosedException([
    super.message = 'Render session is closed',
  ]);
}

/// Thrown when the active platform or engine backend does not support rendering.
class RenderUnsupportedException extends RenderException {
  const RenderUnsupportedException(super.message);
}

/// An active, stateful render session managing a document, scene graph,
/// and backend rasterization target.
abstract interface class EngineRenderSession {
  /// Unique session identifier.
  String get sessionId;

  /// Returns true if this session has been closed.
  bool get isClosed;

  /// Current target canvas width in pixels.
  int get width;

  /// Current target canvas height in pixels.
  int get height;

  /// Renders a frame at the specified [timestampUs] (defaults to 0).
  ///
  /// If [sceneId] is omitted, the primary scene of the project is rendered.
  Future<RenderFrame> renderFrame({String? sceneId, int timestampUs = 0});

  /// Hit-tests a 2D point against the active scene, returning the top-most struck node ID.
  Future<String?> hitTest({
    String? sceneId,
    required double x,
    required double y,
    int timestampUs = 0,
  });

  /// Computes world bounds and geometry metadata for all active visual scene nodes.
  Future<List<EngineNodeBounds>> getNodeBounds({
    String? sceneId,
    int timestampUs = 0,
  });

  /// Updates the underlying project document JSON model within this session.
  Future<void> updateDocument(String projectJson);

  /// Resizes the output render canvas viewport.
  Future<void> resize({required int width, required int height});

  /// Returns metadata for all typography font faces currently loaded in the render session.
  Future<List<EngineLoadedFont>> listFonts();

  /// Loads custom font bytes into the render session font cache.
  Future<List<EngineLoadedFont>> loadFont({
    required Uint8List bytes,
    String? preferredId,
  });

  /// Synchronizes project font assets stored in [assetStoreRoot] into the render session.
  Future<int> syncProjectFonts({required String assetStoreRoot});

  /// Synchronizes project image assets stored in [assetStoreRoot] into the render session cache.
  Future<int> syncProjectImages({required String assetStoreRoot});

  /// Loads and caches a single image asset from [assetStoreRoot], returning its pixel dimensions.
  Future<({int width, int height})?> loadImageFromStore({
    required String assetStoreRoot,
    required String assetId,
    required String hash,
    required String fileExtension,
  });

  /// Closes the session and releases native rasterization and memory resources.
  Future<void> close();
}

/// Contract for creating and managing Kadra 2D scene rendering sessions.
abstract interface class RenderGateway {
  /// Opens a render session from serialized project JSON.
  ///
  /// If [width] or [height] are 0, dimensions are taken from the document canvas spec.
  Future<EngineRenderSession> openSessionFromJson({
    required String projectJson,
    int width = 0,
    int height = 0,
  });

  /// Opens an empty design render session with specified dimensions.
  Future<EngineRenderSession> openEmptySession({
    required String title,
    int width = 1080,
    int height = 1080,
  });

  /// Releases resources associated with this render gateway.
  Future<void> dispose();
}
