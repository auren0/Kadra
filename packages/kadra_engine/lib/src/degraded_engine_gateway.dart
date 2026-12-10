import 'dart:async';

import 'asset_gateway.dart';
import 'asset_record.dart';
import 'document_gateway.dart';
import 'document_op.dart';
import 'document_session.dart';
import 'engine_gateway.dart';
import 'jobs.dart';
import 'render_gateway.dart';

/// Engine gateway active when the native Rust core cannot be loaded
/// (e.g. missing dynamic library or platform initialization error).
///
/// Accurately reports `backend: 'degraded'` with no capabilities, allowing
/// the UI to remain fully responsive while signaling that high-performance
/// native operations are unavailable.
final class DegradedEngineGateway
    implements EngineGateway, DocumentGateway, AssetGateway, RenderGateway {
  DegradedEngineGateway({
    this.reason = 'Native engine library unavailable',
    this.version = '0.0.0-degraded',
  });

  final String reason;
  final String version;
  bool _disposed = false;

  @override
  Future<EngineInfo> info() async {
    _checkNotDisposed();
    return EngineInfo(
      backend: 'degraded',
      version: version,
      capabilities: const <EngineCapability>{},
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
    throw StateError(
      'Cannot create document: engine is in degraded mode ($reason)',
    );
  }

  @override
  Future<EngineDocumentSession> openDocument({required String json}) async {
    _checkNotDisposed();
    throw StateError(
      'Cannot open document: engine is in degraded mode ($reason)',
    );
  }

  @override
  Future<EngineDocumentSession> createSampleDocument({
    required String id,
    required String title,
  }) async {
    _checkNotDisposed();
    throw StateError(
      'Cannot create sample document: engine is in degraded mode ($reason)',
    );
  }

  /// Rejects synthetic jobs because native engine features are unavailable.
  CancellableJob<int> runSyntheticJob({
    int steps = 10,
    Duration stepDuration = const Duration(milliseconds: 50),
    int? failAtStep,
  }) {
    _checkNotDisposed();
    throw StateError(
      'Cannot run engine job: engine is in degraded mode ($reason)',
    );
  }

  /// Alias for [runSyntheticJob].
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
    throw StateError(
      'Cannot import asset: engine is in degraded mode ($reason)',
    );
  }

  @override
  Future<List<AssetRecord>> listAssets() async {
    _checkNotDisposed();
    throw StateError(
      'Cannot list assets: engine is in degraded mode ($reason)',
    );
  }

  @override
  Future<AssetRecord?> getAsset(String assetId) async {
    _checkNotDisposed();
    throw StateError('Cannot get asset: engine is in degraded mode ($reason)');
  }

  @override
  Future<AssetIntegrityStatus> verifyAssetIntegrity(String assetId) async {
    _checkNotDisposed();
    throw StateError(
      'Cannot verify asset integrity: engine is in degraded mode ($reason)',
    );
  }

  @override
  Future<void> removeAsset(String assetId) async {
    _checkNotDisposed();
    throw StateError(
      'Cannot remove asset: engine is in degraded mode ($reason)',
    );
  }

  @override
  Future<EngineRenderSession> openSessionFromJson({
    required String projectJson,
    int width = 0,
    int height = 0,
  }) async {
    _checkNotDisposed();
    throw StateError(
      'Cannot open render session: engine is in degraded mode ($reason)',
    );
  }

  @override
  Future<EngineRenderSession> openEmptySession({
    required String title,
    int width = 1080,
    int height = 1080,
  }) async {
    _checkNotDisposed();
    throw StateError(
      'Cannot open render session: engine is in degraded mode ($reason)',
    );
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
  }

  void _checkNotDisposed() {
    if (_disposed) {
      throw StateError('DegradedEngineGateway used after dispose()');
    }
  }
}
