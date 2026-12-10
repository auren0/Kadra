import 'models/project_summary.dart';

/// Abstract repository interface for project metadata and storage operations.
///
/// Decouples UI from the underlying storage technology.
/// Implementations:
/// - [NativeStorageProjectRepository] backed by SQLite WAL (`kadra_storage`).
/// - [InMemoryProjectRepository] for Web, degraded mode, and isolated tests.
abstract interface class ProjectRepository {
  /// True when changes are persisted to durable local storage across restarts.
  bool get isPersistent;

  /// Returns a list of projects, optionally filtered by title [query].
  Future<List<ProjectSummary>> listProjects({String? query});

  /// Creates a new project with the specified properties.
  Future<ProjectSummary> createProject({
    required String title,
    required int width,
    required int height,
    required String mode,
  });

  /// Deletes a project by its [id].
  Future<void> deleteProject(String id);

  /// Retrieves project summary by its [id].
  Future<ProjectSummary?> getProject(String id);

  /// Loads the latest persisted document JSON for [id], or `null` if none exists.
  Future<String?> loadProjectJson(String id);

  /// Persists the serialized document JSON for [id] and returns updated metadata.
  Future<ProjectSummary> saveProjectJson(String id, String projectJson);

  /// Returns an unsaved recoverable project snapshot if present, or null.
  Future<ProjectSummary?> getRecoverableProject();

  /// Dismisses the pending crash recovery state without restoring.
  Future<void> dismissRecovery();

  /// Restores the recoverable project into an active project.
  Future<ProjectSummary?> recoverProject();
}
