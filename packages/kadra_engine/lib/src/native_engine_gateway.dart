import 'dart:async';
import 'dart:convert';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';

import 'asset_gateway.dart';
import 'asset_record.dart';
import 'document_gateway.dart';
import 'document_op.dart';
import 'document_session.dart';
import 'engine_gateway.dart';
import 'frb_generated/api.dart' as frb_api;
import 'frb_generated/frb_generated.dart';
import 'frb_generated/lib.dart' as frb_lib;
import 'jobs.dart';
import 'native_asset_gateway.dart';
import 'native_document_session.dart';
import 'native_library_loader_io.dart'
    if (dart.library.js_interop) 'native_library_loader_web.dart';
import 'native_project_storage_gateway.dart';
import 'native_render_gateway.dart';
import 'project_storage_gateway.dart';
import 'render_gateway.dart';

/// Alias for [NativeEngineGateway] matching the nomenclature in ROADMAP.md.
typedef RustEngineGateway = NativeEngineGateway;

/// Native (FFI) implementation of [EngineGateway] powered by flutter_rust_bridge.
final class NativeEngineGateway
    implements
        EngineGateway,
        DocumentGateway,
        AssetGateway,
        RenderGateway,
        ProjectStorageGateway {
  NativeEngineGateway._([this._storageDir = '']);

  static bool _initialized = false;
  final String _storageDir;

  /// Root directory for SQLite project storage (`<storageDir>/kadra.db`) and
  /// content-addressed assets (`<storageDir>/assets/`).
  String get storageDir => _storageDir;
  NativeAssetGateway? _assetGateway;
  NativeProjectStorageGateway? _projectStorageGateway;
  final NativeRenderGateway _renderGateway = NativeRenderGateway();
  int _jobCounter = 0;
  bool _disposed = false;

  /// Creates and initializes the native engine gateway.
  ///
  /// Optionally accepts an [externalLibrary] handle. If omitted, attempts to
  /// resolve `libkadra_core` from local build outputs or default system paths.
  static Future<NativeEngineGateway> create({
    ExternalLibrary? externalLibrary,
    String storageDir = '',
  }) async {
    if (!_initialized && !RustLib.instance.initialized) {
      final ExternalLibrary? resolved =
          externalLibrary ?? findDefaultKadraCoreLibrary();
      if (resolved != null) {
        await RustLib.init(externalLibrary: resolved);
      } else {
        await RustLib.init();
      }
    }
    _initialized = true;
    return NativeEngineGateway._(storageDir);
  }

  /// Pings the Rust core to verify FFI connectivity.
  Future<String> ping() async {
    _checkNotDisposed();
    return frb_api.ping();
  }

  @override
  Future<EngineInfo> info() async {
    _checkNotDisposed();
    final frb_lib.EngineInfo raw = await frb_api.engineInfo();
    return EngineInfo(
      backend: raw.backend,
      version: raw.version,
      capabilities: raw.capabilities
          .map((c) => EngineCapability.values.byName(c.name))
          .toSet(),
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
    final frb_api.DocumentSession raw = await frb_api.createDocumentSession(
      id: id,
      title: title,
      width: width,
      height: height,
    );
    return NativeDocumentSession(id: id, raw: raw);
  }

  @override
  Future<EngineDocumentSession> openDocument({required String json}) async {
    _checkNotDisposed();
    final frb_api.DocumentSession raw = await frb_api.openDocumentSession(
      json: json,
    );
    String id = 'unknown';
    try {
      final dynamic decoded = jsonDecode(json);
      if (decoded is Map<String, dynamic> && decoded['id'] is String) {
        id = decoded['id'] as String;
      }
    } catch (_) {}
    return NativeDocumentSession(id: id, raw: raw);
  }

  @override
  Future<EngineDocumentSession> createSampleDocument({
    required String id,
    required String title,
  }) async {
    _checkNotDisposed();
    final frb_api.DocumentSession raw = await frb_api
        .createSampleDocumentSession(id: id, title: title);
    return NativeDocumentSession(id: id, raw: raw);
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

  /// Runs a synthetic background job in Rust with streaming progress and
  /// cooperative cancellation support.
  CancellableJob<int> runSyntheticJob({
    int steps = 10,
    Duration stepDuration = const Duration(milliseconds: 50),
    int? failAtStep,
  }) {
    _checkNotDisposed();
    final int jobId = _jobCounter++;

    return CancellableJob<int>.run('native-$jobId', (
      CancellationToken token,
      void Function(JobProgress) report,
    ) async {
      _checkNotDisposed();
      token.throwIfCancelled();

      final frb_lib.CancellationToken rustToken = await frb_api
          .createCancellationToken();

      void cancelRustToken() {
        unawaited(frb_api.cancelToken(token: rustToken).catchError((_) {}));
      }

      if (token.isCancelled) {
        cancelRustToken();
        throw const JobCancelledException();
      }

      // Forward cancellation from Dart CancellationToken to Rust CancellationToken
      unawaited(token.whenCancelled.then((_) => cancelRustToken()));

      final Stream<frb_api.TaskProgress> stream = frb_api.runSyntheticTask(
        token: rustToken,
        steps: steps,
        stepDurationMs: BigInt.from(stepDuration.inMilliseconds),
        failAtStep: failAtStep,
      );

      int completedSteps = 0;
      await for (final frb_api.TaskProgress progress in stream) {
        if (token.isCancelled) {
          break;
        }
        if (progress.error != null) {
          throw StateError(progress.error!);
        }
        report(JobProgress(progress.fraction, message: progress.message));
        completedSteps++;
      }

      token.throwIfCancelled();
      return completedSteps;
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

  Future<NativeAssetGateway> _ensureAssetGateway() async {
    _checkNotDisposed();
    return _assetGateway ??= await NativeAssetGateway.open(
      storageDir: _storageDir,
    );
  }

  @override
  Future<AssetImportResult> importAsset({
    required String filePath,
    String? preferredName,
  }) async {
    final NativeAssetGateway gateway = await _ensureAssetGateway();
    return gateway.importAsset(
      filePath: filePath,
      preferredName: preferredName,
    );
  }

  @override
  Future<List<AssetRecord>> listAssets() async {
    final NativeAssetGateway gateway = await _ensureAssetGateway();
    return gateway.listAssets();
  }

  @override
  Future<AssetRecord?> getAsset(String assetId) async {
    final NativeAssetGateway gateway = await _ensureAssetGateway();
    return gateway.getAsset(assetId);
  }

  @override
  Future<AssetIntegrityStatus> verifyAssetIntegrity(String assetId) async {
    final NativeAssetGateway gateway = await _ensureAssetGateway();
    return gateway.verifyAssetIntegrity(assetId);
  }

  @override
  Future<void> removeAsset(String assetId) async {
    final NativeAssetGateway gateway = await _ensureAssetGateway();
    return gateway.removeAsset(assetId);
  }

  @override
  Future<EngineRenderSession> openSessionFromJson({
    required String projectJson,
    int width = 0,
    int height = 0,
  }) {
    _checkNotDisposed();
    return _renderGateway.openSessionFromJson(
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
  }) {
    _checkNotDisposed();
    return _renderGateway.openEmptySession(
      title: title,
      width: width,
      height: height,
    );
  }

  Future<NativeProjectStorageGateway> _ensureProjectStorageGateway() async {
    _checkNotDisposed();
    return _projectStorageGateway ??= await NativeProjectStorageGateway.open(
      storageDir: _storageDir,
    );
  }

  @override
  Future<List<StoredProjectMeta>> listStoredProjects() async {
    final NativeProjectStorageGateway gateway =
        await _ensureProjectStorageGateway();
    return gateway.listStoredProjects();
  }

  @override
  Future<StoredProjectMeta> createStoredProject({
    required String id,
    required String title,
    required int width,
    required int height,
    required String mode,
  }) async {
    final NativeProjectStorageGateway gateway =
        await _ensureProjectStorageGateway();
    return gateway.createStoredProject(
      id: id,
      title: title,
      width: width,
      height: height,
      mode: mode,
    );
  }

  @override
  Future<StoredProjectMeta?> getStoredProjectMeta(String id) async {
    final NativeProjectStorageGateway gateway =
        await _ensureProjectStorageGateway();
    return gateway.getStoredProjectMeta(id);
  }

  @override
  Future<String> loadProjectJson(String id) async {
    final NativeProjectStorageGateway gateway =
        await _ensureProjectStorageGateway();
    return gateway.loadProjectJson(id);
  }

  @override
  Future<StoredProjectMeta> saveProjectJson(String projectJson) async {
    final NativeProjectStorageGateway gateway =
        await _ensureProjectStorageGateway();
    return gateway.saveProjectJson(projectJson);
  }

  @override
  Future<bool> deleteStoredProject(String id) async {
    final NativeProjectStorageGateway gateway =
        await _ensureProjectStorageGateway();
    return gateway.deleteStoredProject(id);
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _projectStorageGateway?.dispose();
    await _assetGateway?.dispose();
    await _renderGateway.dispose();
  }

  void _checkNotDisposed() {
    if (_disposed) {
      throw StateError('NativeEngineGateway used after dispose()');
    }
  }
}
