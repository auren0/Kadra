import 'package:meta/meta.dart';

/// Immutable metadata of a persisted project returned by [ProjectStorageGateway].
@immutable
final class StoredProjectMeta {
  const StoredProjectMeta({
    required this.id,
    required this.title,
    required this.width,
    required this.height,
    required this.mode,
    required this.createdAtMs,
    required this.updatedAtMs,
    required this.snapshotCount,
  });

  final String id;
  final String title;
  final int width;
  final int height;
  final String mode;
  final int createdAtMs;
  final int updatedAtMs;
  final int snapshotCount;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StoredProjectMeta &&
          other.id == id &&
          other.title == title &&
          other.width == width &&
          other.height == height &&
          other.mode == mode &&
          other.createdAtMs == createdAtMs &&
          other.updatedAtMs == updatedAtMs &&
          other.snapshotCount == snapshotCount;

  @override
  int get hashCode => Object.hash(
    id,
    title,
    width,
    height,
    mode,
    createdAtMs,
    updatedAtMs,
    snapshotCount,
  );
}

/// Pure Dart contract for persistent project storage (SQLite WAL via `kadra_storage`).
abstract interface class ProjectStorageGateway {
  /// Lists all persisted projects sorted by `updatedAtMs` descending.
  Future<List<StoredProjectMeta>> listStoredProjects();

  /// Creates and persists a new project with initial snapshot 0.
  Future<StoredProjectMeta> createStoredProject({
    required String id,
    required String title,
    required int width,
    required int height,
    required String mode,
  });

  /// Returns metadata for a single project, or `null` if not found.
  Future<StoredProjectMeta?> getStoredProjectMeta(String id);

  /// Loads the latest persisted JSON snapshot of a project.
  Future<String> loadProjectJson(String id);

  /// Saves a new transactional JSON snapshot of a project.
  ///
  /// Throws on validation or I/O error without corrupting prior snapshots.
  Future<StoredProjectMeta> saveProjectJson(String projectJson);

  /// Deletes a project and all its snapshots. Returns `true` if deleted.
  Future<bool> deleteStoredProject(String id);
}
