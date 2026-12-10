import 'dart:async';

import 'asset_gateway.dart';
import 'asset_record.dart';
import 'document_gateway.dart';
import 'document_op.dart';
import 'document_session.dart';
import 'engine_gateway.dart';
import 'jobs.dart';
import 'render_gateway.dart';

/// Web-specific implementation of [EngineGateway].
///
/// Designed with strict Web limits in mind (ARCHITECTURE.md §9, §10).
/// Does not use native FFI and accurately reports only capabilities supported
/// in browser environments (e.g. WebCodecs when available, never native FFmpeg).
final class WebEngineGateway
    implements EngineGateway, DocumentGateway, AssetGateway, RenderGateway {
  WebEngineGateway({
    this.version = '0.1.0-web',
    Set<EngineCapability>? capabilities,
  }) : _capabilities =
           capabilities ??
           const <EngineCapability>{EngineCapability.webCodecsMedia};

  final String version;
  final Set<EngineCapability> _capabilities;
  int _jobCounter = 0;
  bool _disposed = false;

  /// Web-side health ping.
  Future<String> ping() async {
    _checkNotDisposed();
    return 'pong-web';
  }

  @override
  Future<EngineInfo> info() async {
    _checkNotDisposed();
    return EngineInfo(
      backend: 'web-adapter',
      version: version,
      capabilities: _capabilities,
    );
  }

  @override
  Future<EngineDocumentSession> createDocument({
    required String id,
    required String title,
    int width = 1080,
    int height = 1080,
  }) async {
    _checkNotDisposed();
    throw UnsupportedError(
      'Document sessions in Web environment require WebAssembly compilation '
      '(scheduled for Phase P8-01 in ROADMAP.md)',
    );
  }

  @override
  Future<EngineDocumentSession> openDocument({required String json}) async {
    _checkNotDisposed();
    throw UnsupportedError(
      'Document sessions in Web environment require WebAssembly compilation '
      '(scheduled for Phase P8-01 in ROADMAP.md)',
    );
  }

  @override
  Future<EngineDocumentSession> createSampleDocument({
    required String id,
    required String title,
  }) async {
    _checkNotDisposed();
    throw UnsupportedError(
      'Document sessions in Web environment require WebAssembly compilation '
      '(scheduled for Phase P8-01 in ROADMAP.md)',
    );
  }

  /// Runs a synthetic background job in the browser environment.
  CancellableJob<int> runSyntheticJob({
    int steps = 10,
    Duration stepDuration = const Duration(milliseconds: 50),
    int? failAtStep,
  }) {
    _checkNotDisposed();
    return CancellableJob<int>.run('web-${_jobCounter++}', (
      CancellationToken token,
      void Function(JobProgress) report,
    ) async {
      for (int i = 0; i < steps; i++) {
        token.throwIfCancelled();
        if (failAtStep == i) throw StateError('Simulated failure at step $i');
        await Future<void>.delayed(stepDuration);
        token.throwIfCancelled();
        report(JobProgress((i + 1) / steps, message: 'Step ${i + 1}/$steps'));
      }
      token.throwIfCancelled();
      return steps;
    });
  }

  /// Simulates background work (alias for [runSyntheticJob]).
  CancellableJob<int> simulateWork({
    int steps = 10,
    Duration stepDuration = const Duration(milliseconds: 50),
    int? failAtStep,
  }) => runSyntheticJob(
    steps: steps,
    stepDuration: stepDuration,
    failAtStep: failAtStep,
  );

  @override
  Future<void> applyDocumentOp(EngineDocumentSession session, DocumentOp op) =>
      session.applyDocumentOp(op);

  @override
  Future<void> undo(EngineDocumentSession session) => session.undo();

  @override
  Future<void> redo(EngineDocumentSession session) => session.redo();

  @override
  Future<bool> canUndo(EngineDocumentSession session) => session.canUndo();

  @override
  Future<bool> canRedo(EngineDocumentSession session) => session.canRedo();

  @override
  Future<void> closeDocument(EngineDocumentSession session) => session.close();

  @override
  Future<AssetImportResult> importAsset({
    required String filePath,
    String? preferredName,
  }) async {
    _checkNotDisposed();
    throw UnsupportedError(
      'Asset storage in Web environment requires WebAssembly compilation '
      'and OPFS storage (Phase P8-02 in ROADMAP.md)',
    );
  }

  @override
  Future<List<AssetRecord>> listAssets() async {
    _checkNotDisposed();
    throw UnsupportedError(
      'Asset storage in Web environment requires WebAssembly compilation '
      'and OPFS storage (Phase P8-02 in ROADMAP.md)',
    );
  }

  @override
  Future<AssetRecord?> getAsset(String assetId) async {
    _checkNotDisposed();
    throw UnsupportedError(
      'Asset storage in Web environment requires WebAssembly compilation '
      'and OPFS storage (Phase P8-02 in ROADMAP.md)',
    );
  }

  @override
  Future<AssetIntegrityStatus> verifyAssetIntegrity(String assetId) async {
    _checkNotDisposed();
    throw UnsupportedError(
      'Asset storage in Web environment requires WebAssembly compilation '
      'and OPFS storage (Phase P8-02 in ROADMAP.md)',
    );
  }

  @override
  Future<void> removeAsset(String assetId) async {
    _checkNotDisposed();
    throw UnsupportedError(
      'Asset storage in Web environment requires WebAssembly compilation '
      'and OPFS storage (Phase P8-02 in ROADMAP.md)',
    );
  }

  @override
  Future<EngineRenderSession> openSessionFromJson({
    required String projectJson,
    int width = 0,
    int height = 0,
  }) async {
    _checkNotDisposed();
    throw const RenderUnsupportedException(
      'Rendering on Web requires WebAssembly compilation (Phase P8 in ROADMAP.md)',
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
      'Rendering on Web requires WebAssembly compilation (Phase P8 in ROADMAP.md)',
    );
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
  }

  void _checkNotDisposed() {
    if (_disposed) {
      throw StateError('WebEngineGateway used after dispose()');
    }
  }
}
