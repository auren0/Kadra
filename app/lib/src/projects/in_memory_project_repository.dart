import 'models/project_summary.dart';
import 'project_repository.dart';

/// In-memory project repository.
///
/// NOTE: Projects created in this repository reside in memory and DO NOT persist
/// to disk across application restarts until the native SQLite FFI gateway (`kadra_storage`)
/// is integrated into the app runtime.
class InMemoryProjectRepository implements ProjectRepository {
  InMemoryProjectRepository({
    List<ProjectSummary>? initialProjects,
    ProjectSummary? initialRecoverableProject,
  }) : _projects = List<ProjectSummary>.of(
         initialProjects ?? _defaultProjects(),
       ),
       _recoverableProject = initialRecoverableProject;

  final List<ProjectSummary> _projects;
  final Map<String, String> _projectJsonById = <String, String>{};
  ProjectSummary? _recoverableProject;

  @override
  bool get isPersistent => false;

  static List<ProjectSummary> _defaultProjects() {
    final DateTime now = DateTime.now();
    return <ProjectSummary>[
      ProjectSummary(
        id: 'proj-instagram-promo',
        title: 'Summer Sale Promo',
        width: 1080,
        height: 1080,
        mode: 'design',
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now.subtract(const Duration(hours: 1)),
      ),
      ProjectSummary(
        id: 'proj-youtube-intro',
        title: 'Product Launch Intro',
        width: 1920,
        height: 1080,
        mode: 'video',
        createdAt: now.subtract(const Duration(days: 5)),
        updatedAt: now.subtract(const Duration(hours: 4)),
      ),
      ProjectSummary(
        id: 'proj-story-showcase',
        title: 'Feature Showcase Reel',
        width: 1080,
        height: 1920,
        mode: 'video',
        createdAt: now.subtract(const Duration(days: 1)),
        updatedAt: now.subtract(const Duration(minutes: 30)),
      ),
    ];
  }

  @override
  Future<List<ProjectSummary>> listProjects({String? query}) async {
    // Return a shallow copy sorted by updatedAt descending
    final List<ProjectSummary> sorted = List<ProjectSummary>.of(_projects)
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

    if (query != null && query.trim().isNotEmpty) {
      final String q = query.trim().toLowerCase();
      return sorted.where((p) => p.title.toLowerCase().contains(q)).toList();
    }
    return sorted;
  }

  @override
  Future<ProjectSummary> createProject({
    required String title,
    required int width,
    required int height,
    required String mode,
  }) async {
    final DateTime now = DateTime.now();
    final String id = 'proj-${now.millisecondsSinceEpoch}';
    final ProjectSummary newProject = ProjectSummary(
      id: id,
      title: title.trim().isEmpty ? 'Untitled Project' : title.trim(),
      width: width,
      height: height,
      mode: mode,
      createdAt: now,
      updatedAt: now,
    );
    _projects.add(newProject);
    return newProject;
  }

  @override
  Future<void> deleteProject(String id) async {
    _projects.removeWhere((p) => p.id == id);
    _projectJsonById.remove(id);
  }

  @override
  Future<ProjectSummary?> getProject(String id) async {
    try {
      return _projects.firstWhere((p) => p.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> loadProjectJson(String id) async {
    return _projectJsonById[id];
  }

  @override
  Future<ProjectSummary> saveProjectJson(String id, String projectJson) async {
    _projectJsonById[id] = projectJson;
    final int idx = _projects.indexWhere((ProjectSummary p) => p.id == id);
    if (idx >= 0) {
      final ProjectSummary updated = _projects[idx].copyWith(
        updatedAt: DateTime.now(),
      );
      _projects[idx] = updated;
      return updated;
    }
    throw StateError('Project "$id" not found in memory repository');
  }

  @override
  Future<ProjectSummary?> getRecoverableProject() async {
    return _recoverableProject;
  }

  @override
  Future<void> dismissRecovery() async {
    _recoverableProject = null;
  }

  @override
  Future<ProjectSummary?> recoverProject() async {
    final ProjectSummary? project = _recoverableProject;
    if (project != null) {
      _projects.add(project.copyWith(hasCrashRecovery: false));
      _recoverableProject = null;
      return project;
    }
    return null;
  }
}
