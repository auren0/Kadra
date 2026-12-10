import 'frb_generated/api.dart' as frb_api;
import 'project_storage_gateway.dart';

/// Native FFI implementation of [ProjectStorageGateway] backed by `kadra_storage` (SQLite WAL).
final class NativeProjectStorageGateway implements ProjectStorageGateway {
  NativeProjectStorageGateway._(this._session);

  final frb_api.ProjectStorageSession _session;
  bool _disposed = false;

  /// Opens a persistent SQLite WAL project store at [storageDir].
  static Future<NativeProjectStorageGateway> open({
    String storageDir = '',
  }) async {
    final frb_api.ProjectStorageSession session = await frb_api
        .openProjectStorageSession(storageDir: storageDir);
    return NativeProjectStorageGateway._(session);
  }

  /// Opens an in-memory SQLite project store for isolated tests.
  static Future<NativeProjectStorageGateway> openInMemory() async {
    final frb_api.ProjectStorageSession session = await frb_api
        .openInMemoryProjectStorageSession();
    return NativeProjectStorageGateway._(session);
  }

  @override
  Future<List<StoredProjectMeta>> listStoredProjects() async {
    _checkNotDisposed();
    final List<frb_api.FfiProjectMeta> raw = await _session.listProjects();
    return raw.map(_mapMeta).toList(growable: false);
  }

  @override
  Future<StoredProjectMeta> createStoredProject({
    required String id,
    required String title,
    required int width,
    required int height,
    required String mode,
  }) async {
    _checkNotDisposed();
    final frb_api.FfiProjectMeta raw = await _session.createProject(
      id: id,
      title: title,
      width: width,
      height: height,
      mode: mode,
    );
    return _mapMeta(raw);
  }

  @override
  Future<StoredProjectMeta?> getStoredProjectMeta(String id) async {
    _checkNotDisposed();
    final frb_api.FfiProjectMeta? raw = await _session.getProjectMeta(id: id);
    return raw == null ? null : _mapMeta(raw);
  }

  @override
  Future<String> loadProjectJson(String id) async {
    _checkNotDisposed();
    return _session.loadProjectJson(id: id);
  }

  @override
  Future<StoredProjectMeta> saveProjectJson(String projectJson) async {
    _checkNotDisposed();
    final frb_api.FfiProjectMeta raw = await _session.saveProjectJson(
      projectJson: projectJson,
    );
    return _mapMeta(raw);
  }

  @override
  Future<bool> deleteStoredProject(String id) async {
    _checkNotDisposed();
    return _session.deleteProject(id: id);
  }

  /// Releases SQLite resources held by this session.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _session.close();
  }

  void _checkNotDisposed() {
    if (_disposed) {
      throw StateError('NativeProjectStorageGateway used after dispose()');
    }
  }

  static StoredProjectMeta _mapMeta(frb_api.FfiProjectMeta raw) =>
      StoredProjectMeta(
        id: raw.id,
        title: raw.title,
        width: raw.width,
        height: raw.height,
        mode: raw.mode,
        createdAtMs: raw.createdAtMs.toInt(),
        updatedAtMs: raw.updatedAtMs.toInt(),
        snapshotCount: raw.snapshotCount.toInt(),
      );
}
