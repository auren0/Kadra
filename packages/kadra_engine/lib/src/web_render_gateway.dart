import 'render_gateway.dart';

/// Web implementation of [RenderGateway].
///
/// In Phase P4, native rasterization through `tiny-skia` / `kadra_render` runs on
/// desktop platforms via Rust FFI. Full Web compilation (WASM + WebCodecs/Canvas)
/// is scheduled for Phase P8.
///
/// This gateway explicitly throws [RenderUnsupportedException] instead of faking
/// render results.
final class WebRenderGateway implements RenderGateway {
  WebRenderGateway();

  bool _disposed = false;

  void _checkNotDisposed() {
    if (_disposed) {
      throw StateError('WebRenderGateway is disposed');
    }
  }

  @override
  Future<EngineRenderSession> openSessionFromJson({
    required String projectJson,
    int width = 0,
    int height = 0,
  }) async {
    _checkNotDisposed();
    throw const RenderUnsupportedException(
      'Rendering on Web is not supported in Phase P4. Scheduled for Phase P8 (WASM/WebGPU).',
    );
  }

  @override
  Future<EngineRenderSession> openEmptySession({
    required String title,
    int width = 1080,
    int height = 1080,
  }) async {
    _checkNotDisposed();
    throw const RenderUnsupportedException(
      'Rendering on Web is not supported in Phase P4. Scheduled for Phase P8 (WASM/WebGPU).',
    );
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
  }
}
