import 'dart:async';

import 'asset_gateway.dart';
import 'asset_record.dart';
import 'document_gateway.dart';
import 'document_op.dart';
import 'document_session.dart';
import 'engine_gateway.dart';
import 'render_gateway.dart';

/// Transient gateway used while the platform engine is initializing in the background.
///
/// Prevents blocking the Flutter composition root and first frame paint.
/// Calls to [info] await the completion of the background bootstrap process.
final class InitializingEngineGateway
    implements EngineGateway, DocumentGateway, AssetGateway, RenderGateway {
  final Completer<EngineGateway> _completer = Completer<EngineGateway>();
  bool _disposed = false;

  /// Fulfills the initialization with the resolved [gateway].
  void complete(EngineGateway gateway) {
    if (!_completer.isCompleted) {
      _completer.complete(gateway);
    }
  }

  /// Fails the initialization with [error].
  void completeError(Object error, [StackTrace? stackTrace]) {
    if (!_completer.isCompleted) {
      _completer.completeError(error, stackTrace);
    }
  }

  @override
  Future<EngineInfo> info() async {
    _checkNotDisposed();
    final EngineGateway resolved = await _completer.future;
    _checkNotDisposed();
    return resolved.info();
  }

  @override
  Future<EngineDocumentSession> createDocument({
    required String id,
    required String title,
    int width = 1080,
    int height = 1080,
  }) async {
    _checkNotDisposed();
    final EngineGateway resolved = await _completer.future;
    _checkNotDisposed();
    if (resolved is DocumentGateway) {
      return (resolved as DocumentGateway).createDocument(
        id: id,
        title: title,
        width: width,
        height: height,
      );
    }
    throw UnsupportedError(
      'Resolved gateway (${resolved.runtimeType}) does not implement DocumentGateway',
    );
  }

  @override
  Future<EngineDocumentSession> openDocument({required String json}) async {
    _checkNotDisposed();
    final EngineGateway resolved = await _completer.future;
    _checkNotDisposed();
    if (resolved is DocumentGateway) {
      return (resolved as DocumentGateway).openDocument(json: json);
    }
    throw UnsupportedError(
      'Resolved gateway (${resolved.runtimeType}) does not implement DocumentGateway',
    );
  }

  @override
  Future<EngineDocumentSession> createSampleDocument({
    required String id,
    required String title,
  }) async {
    _checkNotDisposed();
    final EngineGateway resolved = await _completer.future;
    _checkNotDisposed();
    if (resolved is DocumentGateway) {
      return (resolved as DocumentGateway).createSampleDocument(
        id: id,
        title: title,
      );
    }
    throw UnsupportedError(
      'Resolved gateway (${resolved.runtimeType}) does not implement DocumentGateway',
    );
  }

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

  Future<AssetGateway> _resolvedAssetGateway() async {
    _checkNotDisposed();
    final EngineGateway resolved = await _completer.future;
    _checkNotDisposed();
    if (resolved is AssetGateway) {
      return resolved as AssetGateway;
    }
    throw UnsupportedError(
      'Resolved gateway (${resolved.runtimeType}) does not implement AssetGateway',
    );
  }

  @override
  Future<AssetImportResult> importAsset({
    required String filePath,
    String? preferredName,
  }) async {
    final AssetGateway gateway = await _resolvedAssetGateway();
    return gateway.importAsset(
      filePath: filePath,
      preferredName: preferredName,
    );
  }

  @override
  Future<List<AssetRecord>> listAssets() async {
    final AssetGateway gateway = await _resolvedAssetGateway();
    return gateway.listAssets();
  }

  @override
  Future<AssetRecord?> getAsset(String assetId) async {
    final AssetGateway gateway = await _resolvedAssetGateway();
    return gateway.getAsset(assetId);
  }

  @override
  Future<AssetIntegrityStatus> verifyAssetIntegrity(String assetId) async {
    final AssetGateway gateway = await _resolvedAssetGateway();
    return gateway.verifyAssetIntegrity(assetId);
  }

  @override
  Future<void> removeAsset(String assetId) async {
    final AssetGateway gateway = await _resolvedAssetGateway();
    return gateway.removeAsset(assetId);
  }

  Future<RenderGateway> _resolvedRenderGateway() async {
    _checkNotDisposed();
    final EngineGateway resolved = await _completer.future;
    _checkNotDisposed();
    if (resolved is RenderGateway) {
      return resolved as RenderGateway;
    }
    throw UnsupportedError(
      'Resolved gateway (${resolved.runtimeType}) does not implement RenderGateway',
    );
  }

  @override
  Future<EngineRenderSession> openSessionFromJson({
    required String projectJson,
    int width = 0,
    int height = 0,
  }) async {
    final RenderGateway gateway = await _resolvedRenderGateway();
    return gateway.openSessionFromJson(
      projectJson: projectJson,
      width: width,
      height: height,
    );
  }

  @override
  Future<EngineRenderSession> openEmptySession({
    required String title,
    int width = 1080,
    int height = 1080,
  }) async {
    final RenderGateway gateway = await _resolvedRenderGateway();
    return gateway.openEmptySession(title: title, width: width, height: height);
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
  }

  void _checkNotDisposed() {
    if (_disposed) {
      throw StateError('InitializingEngineGateway used after dispose()');
    }
  }
}
