import 'models/project_summary.dart';

/// Abstract repository interface for project metadata and storage operations.
///
/// Decouples UI from the underlying storage technology.
/// Current implementation: [InMemoryProjectRepository] for tests and development.
/// Future implementation: `NativeStorageProjectRepository` backed by SQLite WAL (`kadra_storage`).
abstract interface class ProjectRepository {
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

  /// Returns an unsaved recoverable project snapshot if present, or null.
  Future<ProjectSummary?> getRecoverableProject();

  /// Dismisses the pending crash recovery state without restoring.
  Future<void> dismissRecovery();

  /// Restores the recoverable project into an active project.
  Future<ProjectSummary?> recoverProject();
}
