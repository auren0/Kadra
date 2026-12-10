import 'dart:async';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';

import 'asset_gateway.dart';
import 'asset_record.dart';
import 'frb_generated/api.dart' as frb_api;
import 'frb_generated/frb_generated.dart';
import 'native_library_loader_io.dart'
    if (dart.library.js_interop) 'native_library_loader_web.dart';

/// Native (FFI) implementation of [AssetGateway] powered by flutter_rust_bridge
/// and SQLite WAL + Content-Addressed `AssetStore` in `kadra_storage`.
final class NativeAssetGateway implements AssetGateway {
  NativeAssetGateway(this._session);

  final frb_api.AssetSession _session;
  static bool _initialized = false;
  bool _disposed = false;

  static Future<void> _ensureInit({ExternalLibrary? externalLibrary}) async {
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
  }

  /// Creates and opens a native asset gateway backed by `storageDir`.
  ///
  /// If `storageDir` is empty or omitted, defaults to `<temp_dir>/kadra_storage`.
  static Future<NativeAssetGateway> open({
    String storageDir = '',
    ExternalLibrary? externalLibrary,
  }) async {
    await _ensureInit(externalLibrary: externalLibrary);
    final frb_api.AssetSession session = await frb_api.openAssetSession(
      storageDir: storageDir,
    );
    return NativeAssetGateway(session);
  }

  /// Creates and opens an in-memory native asset gateway for ephemeral tests.
  static Future<NativeAssetGateway> openInMemory({
    ExternalLibrary? externalLibrary,
  }) async {
    await _ensureInit(externalLibrary: externalLibrary);
    final frb_api.AssetSession session = await frb_api
        .openInMemoryAssetSession();
    return NativeAssetGateway(session);
  }

  void _checkNotDisposed() {
    if (_disposed) {
      throw StateError('NativeAssetGateway is disposed');
    }
  }

  static AssetKind _mapKind(frb_api.FfiAssetKind k) {
    return switch (k) {
      frb_api.FfiAssetKind.image => AssetKind.image,
      frb_api.FfiAssetKind.video => AssetKind.video,
      frb_api.FfiAssetKind.audio => AssetKind.audio,
      frb_api.FfiAssetKind.svg => AssetKind.svg,
      frb_api.FfiAssetKind.font => AssetKind.font,
      frb_api.FfiAssetKind.other => AssetKind.other,
    };
  }

  static AssetIntegrityStatus _mapIntegrity(frb_api.FfiAssetIntegrity i) {
    return switch (i) {
      frb_api.FfiAssetIntegrity.valid => AssetIntegrityStatus.valid,
      frb_api.FfiAssetIntegrity.missing => AssetIntegrityStatus.missing,
      frb_api.FfiAssetIntegrity.corrupted => AssetIntegrityStatus.corrupted,
    };
  }

  static AssetRecord _mapRecord(frb_api.FfiAssetRecord r) {
    return AssetRecord(
      id: r.id,
      hash: r.hash,
      name: r.name,
      kind: _mapKind(r.kind),
      fileExtension: r.fileExtension,
      byteSize: r.byteSize.toInt(),
      relativePath: r.relPath,
      createdAtMs: r.createdAtMs.toInt(),
    );
  }

  @override
  Future<AssetImportResult> importAsset({
    required String filePath,
    String? preferredName,
  }) async {
    _checkNotDisposed();
    try {
      final frb_api.FfiImportResult res = await _session.importAsset(
        filePath: filePath,
        preferredName: preferredName,
      );
      return AssetImportResult(
        record: _mapRecord(res.record),
        isDeduplicated: res.isDeduplicated,
      );
    } on Object catch (e) {
      if (e is Exception) rethrow;
      throw AssetException(e.toString());
    }
  }

  @override
  Future<List<AssetRecord>> listAssets() async {
    _checkNotDisposed();
    try {
      final List<frb_api.FfiAssetRecord> rawList = await _session.listAssets();
      return rawList.map(_mapRecord).toList();
    } on Object catch (e) {
      if (e is Exception) rethrow;
      throw AssetException(e.toString());
    }
  }

  @override
  Future<AssetRecord?> getAsset(String assetId) async {
    _checkNotDisposed();
    try {
      final frb_api.FfiAssetRecord? raw = await _session.getAsset(
        assetId: assetId,
      );
      return raw != null ? _mapRecord(raw) : null;
    } on Object catch (e) {
      if (e is Exception) rethrow;
      throw AssetException(e.toString());
    }
  }

  @override
  Future<AssetIntegrityStatus> verifyAssetIntegrity(String assetId) async {
    _checkNotDisposed();
    try {
      final frb_api.FfiAssetIntegrity raw = await _session.verifyAssetIntegrity(
        assetId: assetId,
      );
      return _mapIntegrity(raw);
    } on Object catch (e) {
      if (e is Exception) rethrow;
      throw AssetException(e.toString());
    }
  }

  @override
  Future<void> removeAsset(String assetId) async {
    _checkNotDisposed();
    try {
      await _session.deleteAsset(assetId: assetId);
    } on Object catch (e) {
      if (e is Exception) rethrow;
      throw AssetException(e.toString());
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      await _session.close();
    } catch (_) {}
  }
}
